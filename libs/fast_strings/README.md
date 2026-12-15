# Fast_Strings

`Fast_Strings` operates on ordinary Ada `String` values and slices. It treats
each `Character` as one byte, including embedded NUL. The normal and native
builds use constant extra space and require no padding or special alignment.

Add `with "../../libs/fast_strings/fast_strings.gpr";` to a spark-world
client project. For example, given `with Fast_Strings; use Fast_Strings;`

```ada
declare
   Line : String := "ID=Ab-C";
   Sep  : constant Natural := Find (Line, '=');
begin
   if Sep in Line'First .. Line'Last - 1 then
      To_Lower_ASCII (Line (Sep + 1 .. Line'Last));
      Replace (Line, '-', '_');
   end if;
   pragma Assert (Line = "ID=ab_c");
end;
```

| Operation | Result or effect |
| --- | --- |
| `Find (S, Item)`, `Reverse_Find (S, Item)` | First or last matching index in the original bounds of S, or zero if absent |
| `Count (S, Item)` | Number of occurrences |
| `Replace (S, From, To)` | Replace every occurrence in place |
| `Is_ASCII (S)` | True if every byte is in 0 .. 127, including for an empty S |
| `To_Lower_ASCII (S)`, `To_Upper_ASCII (S)` | Convert ASCII letters in place, preserving all other bytes |

The [specification](src/fast_strings.ads) gives the exact postconditions.
The entire library is SPARK, including the recursive ghost model for
counting. GNATprove checks functional correctness, absence of runtime errors
and termination. The test and benchmark drivers are outside the proof.

## Building and checking

Run these targets in `libs/fast_strings` with GNAT, GPRbuild and GNATprove.

- `make build` produces a static library at `-O3` with ordinary runtime checks.
- `make test` checks the optimized library against independent byte operations.
- `make test-contracts` also executes contracts and loop invariants. Use this
  mode on small inputs. Checking every prefix can take quadratic time and the
  ghost count uses stack space proportional to the prefix length.
- `make flow prove format-check` runs the repository's pinned tools.
- `make test-native` tests the host-specific `-O3 -march=native` build.

## Measuring performance

`make bench` requires a C compiler. It runs the same SPARK source twice,
first with GCC vectorization disabled, then with native optimization.
The C column uses a one-based wrapper around libc `memchr` for search and
optimized C loops for counting and replacement. Both C builds use
`-O3 -march=native`. No C code is linked into the library.

Each entry is the best of three batches in nanoseconds per call on a
reused, 64-byte-aligned buffer. Search covers misses and hits at both
ends. Counting and replacement match one byte in eight. Replacement
alternates directions to keep the match density constant. These are
warm-buffer microbenchmarks, sensitive to the CPU, compiler and input size.
Short searches and early hits can favor scalar code.

### Future benchmark targets

The experimental Ada runtime `std` at commit `35db832` bundles StringZilla
4.6.0 and simdutf 9.5.1. Its `Std.Byte_Ops` package uses both libraries.
These comparisons are planned and are outside the current `make bench` run.

| Operation | Comparison target |
| --- | --- |
| `Find` | simdutf `simdutf_find` |
| `Reverse_Find` | StringZilla `sz_rfind_byte` |
| `Count` | `Std.Byte_Ops.Count`, combining `simdutf_find` and `std_count_byte` |
| `Is_ASCII` | simdutf `simdutf_validate_ascii` |
| Future substring search | StringZilla `sz_find` and `sz_rfind` |
| Future UTF-8 validation | simdutf `simdutf_validate_utf8` |

For `Count`, measure both sparse and dense matches. The runtime's
`std/src/byte_ops/std-byte_ops.adb` uses repeated searches until it sees
two consecutive gaps of at most 256 bytes. It then counts up to 2,048
bytes in one batch. The helper in `std/src/byte_ops/std_count_byte.c`
accumulates matches in 16 byte-sized counters before widening the sum.
