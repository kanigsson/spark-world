# spark-sais

spark-sais is an Ada 2022/SPARK library for sorting suffixes of byte strings
and computing Burrows–Wheeler transforms. It has no external runtime dependencies.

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
up to 2²⁴ bytes. Working arrays use stack storage, so multi-megabyte inputs
can require a larger stack than the system default.

## Build, test and prove

With Alire and a configured Ada toolchain, run:

```sh
./scripts/build.sh
alr test
./scripts/prove.sh
```

The proof script obtains GNATprove FSF 16.2.0 from Alire through a separate
verification manifest and checks the library bodies, contracts, and generic
instances. FSF 16.2.0 discharged all 37,306 checks on x86-64 Linux with
zero unproved or justified checks. Set `JOBS` to control proof parallelism
(default 8).

## License

spark-sais is distributed under the [MIT License](LICENSE). The induced BWT
encoder includes code adapted from Marcin Piątkowski’s `bbwt` implementation.
See its [copyright and permission notice](src/induced/LICENSE.bbwt).
