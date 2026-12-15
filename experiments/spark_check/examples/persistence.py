"""Atomic word device. External calls have live and durable effects.
The cut counts completed events. Larger codes mean return, then restart.
"""

from copy import copy
from lower import key, location, require
from model import Scalar, literal


class Environment:
    def __init__(self, spec, c):
        self.image = spec["image"].lower()
        self.split = spec["split"]
        self.write, self.flush = spec["write"].lower(), spec["flush"].lower()
        self.policy = spec["policy"]
        if self.policy not in ("sync", "fifo", "reorder"):
            raise ValueError("unknown persistence policy")
        self.cut = c.source("cut", Scalar(0, 15))
        self.mask = c.source("survive", Scalar(0, 15)) if self.policy != "sync" else literal(0)

    def partitions(self, c, guard, state, valid):
        # Specialize reads until the invariant is constant. Coverage is
        # exhaustive over the selected components, including stale data.
        def split(selected, image, fields):
            if not fields:
                yield selected, image
                return
            i = fields[0]
            w = image[self.image][i]
            if w.hi - w.lo >= 256:
                raise ValueError("environment split exceeds 256 alternatives")
            for v in range(w.lo, w.hi + 1):
                part = {**image, self.image: {**image[self.image], i: literal(v)}}
                ok = valid(part)
                if ok:
                    enabled = c.both(selected, c.eq(w, literal(v)))
                    yield from split(enabled, part, fields[1:] if ok != 1 else [])

        yield from split(guard, state, self.split)

    def minimize(self, c, rows):
        candidates = []
        for i in range(16):
            row = list(rows[-1])
            for j, b in enumerate(self.cut.bits):
                row[b // 2 - 1] = str((i >> j) & 1)
            candidates.append("".join(row))
        for row, get in zip(candidates, c.interpret(candidates), strict=True):
            if get(2 * c.size):
                rows[-1] = row
                return
        raise ValueError("no replayable cut")

    def mark(self):
        return len(self.events)

    def leave(self, start, snapshot, policy, d):
        if len(self.events) > start:
            require(policy, d, "missing helper exit policy")
            self.helpers.append((start, len(self.events), snapshot, policy))

    def owns(self, name):
        return name == self.image.rsplit(".", 1)[0]

    def start(self, state):
        op = copy(self)
        op.initial = state[self.image]
        op.events = []
        op.helpers = []
        return op

    def handles(self, d):
        return key(d) in (self.write, self.flush)

    def event(self, e, d, args, site):
        require(e.guard == 1, site, "split state to resolve external control flow")
        if key(d) == self.write:
            addr, value = args
            i = addr.constant()
            require(i in self.initial, site, "external address")
            e.env[self.image] = {**e.env[self.image], i: value}
        else:
            i, value = 0, None
        self.events.append((i, value, location(site), len(e.checks)))
        require(len(self.events) < 15, site, "event limit")

    def finish(self, e, post, abnormal):
        c = e.c
        if not post or (self.events and not abnormal):
            raise ValueError("declare return and program-exit relations")
        pending = []
        durable = self.initial
        at = 0
        normal = c.lt(literal(len(self.events)), self.cut) if self.events else 1
        for j in range(self.events[-1][3] if self.events else 0, len(e.checks)):
            fail, kind, loc = e.checks[j]
            e.checks[j] = c.both(fail, normal), kind, loc

        def prefix(k, crashed):
            # Evaluate the contract before merging choices. In particular
            # a restart can restore the precise entry value on every path.
            def choose(i, image, selected):
                if i < len(pending):
                    if i >= len(self.mask.bits):
                        raise ValueError("pending write limit")
                    addr, value = pending[i]
                    bit = self.mask.bits[i]
                    kept = choose(i + 1, {**image, addr: value}, c.both(selected, bit))
                    lost = choose(
                        len(pending) if self.policy == "fifo" else i + 1,
                        image,
                        c.both(selected, bit ^ 1),
                    )
                    return c.select(bit, kept, lost)
                e.env[self.image] = image
                saved = e.guard
                e.guard = selected
                policy = abnormal if crashed else post
                if crashed:
                    outer = e.old
                    for first, last, snapshot, helper in self.helpers:
                        if first <= k <= last:
                            e.old = snapshot
                            e.check(e.expr(helper).bits[0], helper, "program_exit")
                    e.old = outer
                e.check(
                    e.expr(policy).bits[0],
                    policy,
                    "program_exit" if crashed else "postcondition after restart",
                )
                self.invariant(e)
                e.guard = saved
                return image

            return choose(0, durable, c.eq(self.cut, literal(k)) if crashed else normal)

        choices = []
        for k, (addr, value, _, stop) in enumerate(self.events):
            active = c.lt(literal(k), self.cut)
            for j in range(at, stop):
                fail, kind, loc = e.checks[j]
                e.checks[j] = c.both(fail, active), kind, loc
            at = stop
            choices.append(prefix(k, True))
            if addr == 0:
                durable = {**durable, **dict(pending)}
                pending.clear()
            elif self.policy == "sync":
                durable = {**durable, addr: value}
            else:
                pending.append((addr, value))
        if self.events:
            choices.append(prefix(len(self.events), True))
        result = prefix(len(self.events), False)
        for i, choice in enumerate(choices):
            result = c.select(c.eq(self.cut, literal(i)), choice, result)
        e.env[self.image] = result

    def fields(self):
        return [self.cut, self.mask, *[v for a, v, _, _ in self.events if a]]

    def decode(self, get):
        cut = self.cut.read(get)
        if not self.events or cut > len(self.events):
            cut = None
        return dict(
            cut=cut,
            mask=self.mask.read(get),
            policy=self.policy,
            events=[[a, v.read(get) if a else None, loc] for a, v, loc, _ in self.events[:cut]],
        )

    def support(self, folder):
        # The example's Ada adapter implements a second, concrete persistence
        # relation. It replaces only the declared external device.
        (folder / "schedule.ads").write_text(
            """with Device;
package Schedule is
   Power_Loss : exception;
   Cut, Event_Count, Mask, Pending : Natural := 0;
   Keep : Boolean := True;
   Durable : Device.Image;
end Schedule;
"""
        )
        predicate = {
            "sync": "True",
            "fifo": "Keep and Mask mod 2 = 1",
            "reorder": "Mask mod 2 = 1",
        }[self.policy]
        (folder / "device.adb").write_text(
            f"""with Schedule; use Schedule;
with Ada.Text_IO; use Ada.Text_IO;
package body Device is
   procedure Tick is
   begin
      Event_Count := Event_Count + 1;
      if Event_Count = Cut then raise Power_Loss; end if;
   end Tick;
   procedure Write (A : Address; V : Word) is
   begin
      if Cut = 0 then raise Power_Loss; end if;
      Put_Line ("write" & A'Image & V'Image);
      D (A) := V;
      Keep := {predicate};
      if Keep then Durable (A) := V; end if;
      Mask := Mask / 2;
      Tick;
   end Write;
   procedure Flush is
   begin
      if Cut = 0 then raise Power_Loss; end if;
      Put_Line ("flush");
      Durable := D;
      Keep := True;
      Mask := Pending;
      Tick;
   end Flush;
end Device;
"""
        )

        return ["Schedule"]

    def wrap(self, frame, call):
        x = frame["external"]
        lines = [
            f"Schedule.Cut := {15 if x['cut'] is None else x['cut']};",
            f"Schedule.Mask := {x['mask']};",
            "Schedule.Pending := Schedule.Mask;",
            "Schedule.Event_Count := 0;",
            "Schedule.Keep := True;",
            "Schedule.Durable := Device.D;",
            "begin",
            call,
            'Put_Line ("return");',
            'exception when Schedule.Power_Loss => Put_Line ("exit");',
            "end;",
            "Device.D := Schedule.Durable;",
        ]
        expected = [f"write {a} {v}" if a else "flush" for a, v, _ in x["events"]]
        expected.append("return" if x["cut"] is None else "exit")
        return lines, expected

    def assertion(self, frame):
        # Independent executable statement of the example's restart contract.
        old, _ = frame["observations"]
        args = list(frame["args"].values())
        wanted = old.copy()
        if len(args) == 2:
            wanted[args[0]] = args[1]
        elif args:
            wanted = args[0]

        def agrees(m):
            return " and ".join(f"Store.View ({k}) = {v}" for k, v in m.items())

        condition = agrees(wanted)
        if frame["external"]["cut"] is not None:
            condition = f"({condition}) or ({agrees(old)})"
        return f"pragma Assert (Store.Valid and then ({condition}));"
