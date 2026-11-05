# Crash consistency as an annotation experiment

The experiment asks where SPARK makes a small verified persistent key-value
store difficult, and what higher-level annotations could improve the experience.
Concurrency is intentionally excluded. The starting point is the `Program_Exit`
technique in `~/play/filesystems/spikes/power-crash-consistency/NOTES.md`.

The result is a three-key store with values 0..7 (zero denotes absence), a proved
ordinary volatile implementation, and two persistent implementations of exactly
the same public contract. This small bound isolates specification and composition
issues; it does not measure proof-search scaling or establish database readiness.
`Put(K, 0)` is deletion, including deletion of an absent key. `View` is the map
obtained by recovery, including a committed journal entry not yet checkpointed.

## Implementations and abstraction

`KV_Model.Updated` is the common functional specification. `Volatile_Store.Put`
proves it for an ordinary array. Both persistent implementations compile against
one generated `Store` specification; `BACKEND=shadow|journal` selects bodies and
recovery functions. Clients use `View`, `Put`, and `Recover` unchanged.

| Backend | Durable layout | Put protocol | Recovery |
| --- | --- | --- | --- |
| Shadow | root at 1, maps at 2..4 and 5..7 | write inactive map, publish root | select active map; no writes |
| Journal | valid bit at 1, key/value at 2..3, home map at 4..6 | checkpoint prior entry, prepare key/value, set valid bit | overlay valid entry; checkpoint it to home before clearing bit |

Normal return means the *durable recovered map* equals `Updated(old, K, V)`.
Program exit permits exactly the old or updated recovered map and requires a
valid representation. `Recover` preserves the recovered map on return and crash.
Repeated crashes during journal checkpoint are covered by that same invariant.
The public spec is shared, although this prototype exposes `Device.D` in `Global`
and its view function names the backend decoder; full state encapsulation is not
part of this experiment. Both implementations use the same word device, with
different layouts and persistence algorithms.

## Trust boundary and crash coverage

`Device.Write` is **trusted**, synchronous, durable on return, and atomic for one
word. On crash its entire image is either unchanged or updated at that word only.
There are no pending writes, tearing within a word, reordering, corruption,
concurrent writers, or filesystem durability claims. Only this primitive mutates
durable storage in the proved algorithms. A crash between calls sees the last
completed image, already one of the admitted outcomes. Initial images must be
well formed; all-zero is valid. Arbitrary-byte mounting is outside the theorem.

The executable device uses file I/O and `OS_Exit(77)` before or after each word
write. Closing a file is not a hardware flush proof. The file transports images
between child processes; it implements a test model of the trusted contract.
Recovery decoders are total, pure SPARK functions, and checkpoint itself is proved.
The simulator and command-line driver have `SPARK_Mode => Off` intentionally.

## Annotation prototype

The editable `.in` files express two policies:

```ada
Crash_Atomic => Updated (View'Old, K, V);
Crash_Preserves => View;
```

`scripts/expand.py` lowers these to ordinary SPARK:

```ada
Program_Exit =>
  Valid and (View = View'Old or View = Updated (View'Old, K, V));
Program_Exit => Valid and View = View'Old;
```

The generator checks freshness, rejects unknown Crash_* syntax, and introduces
no axioms. It supports only this experiment's literal forms and Store naming
conventions. It is **syntax sugar**, not automatic inference of helper contracts.
Three policy annotations remain: public Put, public Recover, private Checkpoint.
The low-level device retains its explicit physical `Program_Exit` relation.

A useful next language feature would declare a **crash domain** once, associating
its durable state, representation invariant and total recovery function. An
operation would declare an abstract crash effect, such as old-or-updated; a helper
could declare preservation. The tool would retain an operation-entry ghost
snapshot and carry its policy through a lexical transaction scope, generating
obligations at every persistence primitive, including inside helper calls.
This would remove repeated `Program_Exit` formulas at intermediate layers.

A sound lowering needs more than inserting aspects:

1. Check the initial recovered image is permitted, every primitive's possible
   crash images satisfy the enclosing policy, and normal return satisfies Post.
2. Retain the *operation-entry* snapshot across helpers. A helper's own `'Old`
   is a different snapshot; rebasing the transaction policy at each call is wrong.
3. Establish write frames and prohibit untracked durable mutation. A domain
   declaration cannot grant atomicity, flush ordering, or absence of corruption.
4. Check recovery writes against preservation of the decoded abstract state,
   including repeated restart, rather than requiring byte-for-byte preservation.
5. Keep representation-specific normal postconditions on helpers. Crash policy
   propagation cannot infer that a log slot is reusable just from map equality.
6. Require an explicit policy for composition. Two individually atomic Puts
   allow an intermediate map after a crash; they do not form an atomic batch.

For separate compilation, domain policies could become ghost formal predicates
with proved helper summaries, or specialized helper VCs at call sites. Automatic
inlining alone would sacrifice modularity and potentially proof-search scale.
A useful diagnostic would show the operation snapshot, decoded candidate crash
image, and violated policy, separating a missing write frame from a hard VC.
These are proposed semantics; only the small sugar lowering is implemented here.

## Experimental findings

| Question | Observation | Tool-design implication |
| --- | --- | --- |
| Expressing the spec | Finite-map functional and old/new crash specs are short | Recovery-indexed effects can be first-class annotations |
| Modeling environment | One atomic-word axiom makes the protocols tractable | Expose atomicity and framing as explicit domain assumptions |
| Reusable abstractions | Journal Put initially failed both contracts after calling public Recover | Logical preservation does not imply physical readiness; keep both layers |
| Proof engineering | A private Checkpoint postcondition adding `D(1)=0` closed both failures | Better diagnostics should identify missing helper facts |
| Tool boundary | `Program_Exit => True` on Write is rejected as potentially leaving D inconsistent | A generic crash effect needs definite state/framing semantics |
| Maintenance | Replacing shadow with journal preserves the public spec and test driver | Abstract effects survive layout changes; internal lemmas/contracts need not |
| Proof search | Both final proofs close at level 2 without auxiliary lemmas | No claim about scalability follows from a three-key example |

The strongest observed friction is the boundary between abstract recovery and
physical protocol state, followed by repetitive crash-policy plumbing. Composite
state quantification from the earlier PoWER spike was unnecessary here because
a word write has two fully specified outcomes. This does not resolve that broader
limitation. No concurrency claims are made.

## Reproduction

Use matching GNAT, GPRbuild and GNATprove installations. Tool versions come from
`../../tools/toolchain.mk`; local binary selections belong in ignored `local.mk`.

```
make prove BACKEND=shadow
make prove BACKEND=journal
make flow BACKEND=shadow
make flow BACKEND=journal
make test
make negative
make format-check
../../tools/format-repo . -XBACKEND=journal --check
```

`make prove` also checks the ordinary volatile baseline. Generated contracts are
checked for freshness first. `--checks-as-errors=on` makes unproved checks fatal.
`make test` builds both implementations with runtime assertions. It enumerates
27 initial maps and nine operations per map per backend using values 0, 1, 7,
then cuts execution before/after every write. It restarts every image and tests
crashes during recovery plus repeat recovery. The proof covers all values 0..7;
these executable tests cover the stated subset, not every reachable image.

`make negative` copies sources into temporary directories and expects crash-VC
failure for early root publication, early journal clearing, loss of the device
write frame, and removal of Checkpoint's physical readiness postcondition.
A nonzero exit alone does not pass this test.

### Receipt, 2026-11-05

The repository-pinned prover passed at level 2:

| Backend (including volatile baseline) | Flow | Prover | Unproved | Justified |
| --- | ---: | ---: | ---: | ---: |
| Shadow | 7 | 6 | 0 | 0 |
| Journal | 8 | 10 | 0 | 0 |

The shared Recover contract produces one benign shadow-only warning: `D` is
not modified and could be Input. Journal recovery does modify it, so the common
interface keeps In_Out. No warning is suppressed.

Executable tests passed 486 operations, 4,374 Put crashes, 972 recovery crashes,
and 6,822 restart reads, with 450 distinct shadow and 486 distinct journal crash
images. All four mutation controls were rejected by a crash-contract VC. Both
format scenarios and generated-file freshness checks passed. Proof summaries
are generated under `obj/<backend>/gnatprove/gnatprove.out`; no generated proof
sessions or executable artifacts are committed.
