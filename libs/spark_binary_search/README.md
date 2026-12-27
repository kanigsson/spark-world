# Binary search in SPARK

`Spark_Binary_Search` implements the three generics in
[GNAT.Binary_Search](https://raw.githubusercontent.com/gcc-mirror/gcc/master/gcc/ada/libgnat/g-binsea.ads).
It accepts discrete indices, indefinite element types, an arbitrary first
probe, and duplicate keys. The search uses a constant number of indices and
allocates no table. A caller's comparison or element accessor may itself
allocate.

## Use

With `spark_binary_search.gpr`, an Ada client can write

```ada
with Spark_Binary_Search;
procedure Example is
   type Slot is (A, B, C);
   function Read (I : Slot) return Natural is (Slot'Pos (I));
   function Find is new Spark_Binary_Search.Index (Slot, Natural, Read, "<");
begin
   pragma Assert (Find (First => A, Last => C, Start => B, Element => 1) = B);
end Example;
```

With `binary_search_compat.gpr` instead, use the same client source as for
`GNAT.Binary_Search`. The project supplies local generic renamings and a body
to shadow the installed unit. Rebuild all clients when switching. No runtime
installation is required.

`Leftmost` returns the first position whose key is at least the given key,
or the successor of the last position. `Rightmost` returns the last position
whose key is at most the given key, or the predecessor of the first position.
`Index` composes `Get` with the requested comparison. This also supports
custom orderings. Comparisons must be stable and partition the selected
range. For a nonempty range, `Start` must be in range and the requested
insertion point must fit in `Index_Type'Base`. These requirements also apply
to `Index`, whose GNAT specification leaves the unrepresentable case open.
On a null range, the lower search returns `First` and the upper search returns
`Last` without probing.

## Verification

* `make prove flow` checks functional postconditions, safety and termination
  of the generic bodies at the instantiations in
  [verify_search.adb](tests/verify_search.adb). They include a caller-supplied
  sorted table, signed and modular indices through 128 bits, a nonbinary
  modulus, a narrow subtype, a sparse enumeration representation, and
  indefinite strings. A new SPARK client also verifies its own instantiation.
* `make prove-lean` checks the width-independent proof in
  [Search.lean](lean/Search.lean) with Lean and its standard library.
  For a nonempty range of length at most 2^d it proves the partition, first
  probe, no repeated or out-of-range probes, and at most d + 1 probes. The
  bound counts the search body. With assertions enabled, the original GNAT
  preconditions on `Leftmost` and `Rightmost` can also inspect an endpoint.
  The added quantified contracts are static.
* `make test-bridge` compares each probe and result against Lean for all
  nonempty subranges of -5 .. 5, all starts, keys through both neighbouring
  insertion points, and both directions. The correspondence below is
  hand-written. Agreement on these traces supplies a regression check.

The mathematical indices are Ada positions, independent of the enumeration
representation. The predicate `p` in Lean is `Before (I, Element)` for the
lower bound and `not Before (Element, I)` for the upper bound, after applying
`Get` where needed. Lean's `cut` is the first excluded position. Subtract
one for the upper bound. The theorem `representable` accounts for the base
limits. The separate Ada return for an empty range has no probes.

The Lean interval [l, h) includes all unanswered positions. Normally
`L = l` and `R = h`. If `Last` is the subtype maximum, Ada reserves that
endpoint until needed. While it is pending, `R = h - 1`. A negative probe
sets `R` to the probe index and rules out any reserved tail. A positive
probe advances `L`. The singleton with a pending last position is the final
test outside the loop. The initial `Start = Last` branch follows the same
two rules. `midpoint` relates Ada's truncating division to the mathematical
floor, including opposite signs. Unsigned subtraction and addition stay
between zero and the largest position. GNATprove checks the actual machine
arithmetic in the clients.

## Comparison

* `make build test test-contracts test-compat` builds the library, checks
  against a linear oracle with and without assertions, and runs the proof
  client via the GNAT names.
* [The standalone GCC patch](patches/gnat-binary-search.patch) changes the
  runtime body and includes a `gnat.dg` test. It handles the upper endpoint,
  avoids overflow in the widest midpoints, and avoids recursion when the
  two formal types of `Index` coincide. `make patch-test` applies it to a
  temporary copy of the selected GNAT sources. It expects the unmodified
  control to fail the reproducer.
* `make bench BENCH_ARGS="--output /tmp/search-results"` runs matched
  workloads on the installed implementation, an unchanged rebuild, the
  patched rebuild, and SPARK. `make memory` measures both Ada stacks and
  wrapped allocation calls on x86-64 Linux. See the
  [shared comparison driver](../../tools/testing/compare_runtime.py).
