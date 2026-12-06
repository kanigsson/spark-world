# VCDIFF binary patches in SPARK

Make a patch from two byte strings and apply it to the original source to
reconstruct the target. Each Ada `Character` carries one octet, including NUL.
The output storage belongs to the caller.

```ada
with VCDIFF; use VCDIFF;
procedure Example is
   Source : constant String := "ABCDEFGHIJKLMNOP0123456789abcdef";
   Target : constant String := "0123456789abcdefABCDEFGHIJKLMNOP";
   Patch  : String (1 .. Size_Bound (Target'Length)) := [others => ' '];
   Output : String (1 .. Target'Length) := [others => ' '];
   First  : Positive;
   Used   : Natural;
   Result : Status;
begin
   Make_Patch (Source, Target, Patch, First);
   Apply (Source, Patch (First .. Patch'Last), Output, Used, Result);
   pragma Assert (Result = Success and Used = Target'Length and Output = Target);
end Example;
```

Use the suffix of `Patch` beginning at `First`. The encoder writes windows
backwards into the supplied buffer, so it can emit a variable number of
windows without moving the completed patch or saving a list of instructions.
`Make_Patch_Indexed` accepts a source suffix array from
`Suffixes.Arrays.Suffix_Array` for use across several target revisions.
The one-shot encoder skips sorting when either image is shorter than its
16-byte minimum match. An empty index selects literal encoding.

## Wire format

The decoder handles version 0 with the default instruction table, all 256
opcodes, SELF/HERE/NEAR/SAME address modes, previous-target dictionaries,
overlapping target copies, and multiple windows. Optional secondary
compression, custom code tables, and application-header/checksum extensions
are outside this profile. Integer fields use at most four base-128 digits.
Use `xdelta3 -e -S none -A -n -s old new patch` to produce compatible
patches. The encoder emits ordinary ADD and source COPY windows, including
an explicit zero-length window for an empty target. [RFC 3284](https://www.rfc-editor.org/rfc/rfc3284.html)

Supply a one-based source to the encoder. Both encoder images can contain
up to 2²⁴ − 1 bytes. The buffer bound covers every match plan. `Apply`
accepts input slices and a caller-chosen output capacity. `Used` counts
completed windows. On failure, the output beyond that prefix is scratch.

## Matching and proof

A binary search finds a 16-byte anchor ending at the current target position.
The encoder extends that occurrence to the left while bytes agree. On
repeated data, it queries longer anchors before settling for a short match.
Adjacent literal bytes share a window. Match selection affects patch size.
The indexed encoder's correctness contract only requires each candidate
position to lie within the source.

The [round-trip theorem](src/vcdiff-guarantees.adb) calls `Make_Patch` and
`Apply` and checks both the success status and every restored byte. Its
shared ghost model expands the actual wire bytes produced by the encoder.
The general decoder has separate runtime-safety checks and a functional
contract for overlapping copies. Interoperability tests exercise all default
opcodes against xdelta3, including encodings outside the encoder's image.
GNATprove FSF 16.1.0 discharged all 1,190 client checks, including 212
functional contract checks, with zero unproved or justified checks.

## Index cost

On x86-64 Linux, constructing the index for a 1 MiB random source took
37 ms. Moving a quarter of that source took another 0.85 ms to encode with
the index and produced a 43-byte patch. Encoding an unrelated 1 MiB target
took 501 ms and produced a 1,048,598-byte patch. These are medians of three
optimized runs with a 128 MiB primary stack. On the same machine, indexing
the 1 MiB source alone raised `Storage_Error` with an 8 MiB primary stack.
Applications with small stacks can allocate a spark-sais `Workspace_For`
and a `Positions` array outside the stack. Call
`Suffixes.Arrays.Suffix_Array (Source, Work, Index)`, then pass `Index` to
`Make_Patch_Indexed`. This path round-tripped the maximum 16,777,215-byte
source with a 128 KiB primary stack.

## Reproduction

Run `make build test test-contracts flow prove` with a matching GNAT toolchain.
`make interop` uses xdelta3 from PATH, or the executable named in `XDELTA3`.
`make bench` uses caller-owned workspace with an 8 MiB primary stack,
measures suffix construction and indexed encoding separately, and checks
every restored image. To reproduce the original function-based measurement,
run `python3 tests/bench.py --legacy-index --stack-mib 128` after `make test`.
The benchmark's RAM and primary-stack
measurements use Linux. See the [spark-sais library](../../libs/spark-sais/README.md)
for the sorter's own toolchain, resource limits and proof procedure.
