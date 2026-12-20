# Text_Templates

Format into a caller-owned String. Fields use positive decimal positions
starting at 1, independent of the argument array's lower bound. Double
either brace to emit it literally. Values are copied verbatim, including
braces. Escaping for a protocol such as JSON belongs in its encoder.

```ada
with Fast_Strings.Buffers;
with Text_Templates; use Text_Templates;

procedure Example is
   Output : String (1 .. 32) := [others => ' '];
   Stop   : Fast_Strings.Buffers.Cursor;
   Result : Status;
begin
   Format ("{{{1}}}={2}", [Arg ("count"), Pad (Arg (7), 3)],
           Output, Stop, Result);
   pragma Assert (Result = Ok and then Output (1 .. Stop.Written) = "{count}=  7");
end Example;
```

`Arg` accepts byte strings up to 1,024 bytes, signed 64-bit integers
and Booleans. `Pad` aligns an argument left or right in a minimum byte
width up to 1,024. It never truncates. Each argument array element
reserves space for the maximum width.

On `Bad_Syntax`, `Missing_Argument` or `No_Space`, `Stop.Consumed` is
the zero-based offset of the failing token. The complete tokens before
it occupy exactly `Stop.Written` bytes. The remaining buffer is unchanged.
A zero or overflowing index is malformed. Leading zeroes are allowed.

Run `make test prove` with the [pinned tools](../../tools/toolchain.mk).
The proof covers successful substitutions, literal bytes and precise
failure positions. Number conversion uses [Ore](../../libs/ore) and
writes use [Fast_Strings.Buffers](../../libs/fast_strings).
