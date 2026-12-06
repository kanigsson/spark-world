# spark-sais

spark-sais is an Ada 2022/SPARK library for sorting suffixes of byte strings
and computing Burrows–Wheeler transforms. It has no external runtime dependencies.

AI tools were used to generate Ada code and SPARK proof annotations for this
library. GNATprove checks its functional contracts. Its suffix arrays and BWT
outputs have also been checked against independent implementations.

* `Suffixes.Arrays` builds ordinary and generalized suffix arrays, permuted
  longest-common-prefix arrays (PLCP), and longest-common-prefix arrays (LCP).
  A boundary mask marks document ends. Matches stop at those boundaries, and
  document order breaks ties between equal suffixes.
* `Suffixes.BWT` encodes and decodes the classical and bijective transforms.
  Classical encoding returns the last column and a primary index. Bijective
  decoding needs only the last column.

```ada
with Suffixes.Arrays;
procedure Example is
   use Suffixes.Arrays;
   use type Positions;
   SA : constant Positions := Suffix_Array ("banana");
begin
   pragma Assert (SA = [6, 4, 2, 1, 5, 3]);
end Example;
```

To use the development crate from an Alire client, run

```sh
alr with spark_sais --use /path/to/spark-world/libs/spark-sais
```

The GPR project is `spark_sais.gpr`. Select Ada 2022 in the client manifest.

```toml
[build-switches]
"*".ada_version = "Ada2022"
```

Inputs are one-based Ada strings and all
256 byte values are supported. Suffix arrays require fewer than 2²⁴ input
bytes (at most 2²⁴ − 257 with explicit boundaries). The transforms accept
up to 2²⁴ bytes.

On x86-64 Linux with GNAT 16.1 and runtime contracts disabled, sorting an
alternating-byte input at the ordinary suffix-array limit used 274 MiB peak
process memory. At the 16 MiB transform limit the same pattern used 354 MiB
for classical encoding and 363 MiB for bijective encoding. These measurements
include the input and output. Peak memory varies with the data and caller.
The function interfaces use the primary stack, and GNAT can also allocate
returned arrays on its heap-backed secondary stack. Multi-megabyte inputs
can need a larger primary stack than the usual 8 MiB Linux default.

## Caller-owned suffix-array workspace

For ordinary byte strings, the procedure overload writes into a supplied
result array. Instantiate `Workspace_For` with the largest input you plan to
sort. Its `Storage` subtype has a definite size, so you can put it in static
memory, embed it in a record, or allocate it in a storage pool. The same
workspace can sort successive inputs of any supported length up to its
capacity. Give concurrent sorts separate workspaces.

```ada
with Suffixes.Arrays; use Suffixes.Arrays;
procedure Example is
   use type Positions;
   package Buffers is new Workspace_For (1_024);
   Work : Buffers.Storage;
   S    : constant String := "banana";
   SA   : Positions (S'Range);
begin
   Suffix_Array (S, Work, SA);
   pragma Assert (SA = [6, 4, 2, 1, 5, 3]);
end Example;
```

`Workspace_Bytes (N)` gives the workspace size in storage elements,
including its header. Budget the input and `Positions (1 .. N)` separately.
On x86-64 GNAT, a 1 MiB input needs **18,874,388 bytes** of workspace and
4 MiB for the result. The procedure has the same `Is_Suffix_Array`
postcondition as the function. With runtime contracts disabled, the
input-sized sorting arrays live in the supplied workspace. The primary stack
holds fixed alphabet tables and bounded sorting frames. A Linux test with
a 128 KiB stack also built the index and round-tripped a VCDIFF patch at the
maximum ordinary input length of 16,777,215 bytes.

In five paired VCDIFF runs on this host, indexing 1 MiB of random bytes
took a median of 27.8 ms with caller storage and 26.4 ms with the function.
On 1 MiB drawn from four byte values, the medians were 42.5 ms and 29.9 ms.
The caller-storage times include allocating and initializing a fresh workspace.

## Build, test and prove

With Alire and a configured Ada toolchain, run:

```sh
./scripts/build.sh
alr test
./scripts/prove.sh
```

The proof script obtains GNATprove FSF 16.2.0 from Alire through a separate
verification manifest and checks the library bodies, contracts, and generic
instances. FSF 16.2.0 discharged all 38,552 checks on x86-64 Linux with
zero unproved or justified checks. Set `JOBS` to control proof parallelism
(default 8).

## Maintenance

This library is provided as is. There is no commitment to ongoing support,
updates, or response times.

## License

spark-sais is distributed under the [MIT License](LICENSE). The induced BWT
encoder includes code adapted from Marcin Piątkowski’s `bbwt` implementation.
See its [copyright and permission notice](src/induced/LICENSE.bbwt).
