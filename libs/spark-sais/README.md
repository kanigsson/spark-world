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
The sorters use the primary stack, and GNAT can also allocate returned arrays
on its heap-backed secondary stack. Multi-megabyte inputs can need a larger
primary stack than the usual 8 MiB Linux default.

## Build, test and prove

With Alire and a configured Ada toolchain, run:

```sh
./scripts/build.sh
alr test
./scripts/prove.sh
```

The proof script obtains GNATprove FSF 16.2.0 from Alire through a separate
verification manifest and checks the library bodies, contracts, and generic
instances. FSF 16.2.0 discharged all 37,552 checks on x86-64 Linux with
zero unproved or justified checks. Set `JOBS` to control proof parallelism
(default 8).

## Maintenance

This library is provided as is. There is no commitment to ongoing support,
updates, or response times.

## License

spark-sais is distributed under the [MIT License](LICENSE). The induced BWT
encoder includes code adapted from Marcin Piątkowski’s `bbwt` implementation.
See its [copyright and permission notice](src/induced/LICENSE.bbwt).
