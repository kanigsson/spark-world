with FS_Codecs.UTF8_Groups;
with Interfaces;  use Interfaces;
with Test_Checks; use Test_Checks;

procedure Window_Checks is
   S    : String (1 .. 64) := (others => 'a');
   Bits : Unsigned_64;
begin
   --  Move a single continuation through all four 16-byte chunks.
   --  Consuming the last byte must shift in NUL padding, so all 15
   --  visible end bits are set once the window is empty.
   for J in S'Range loop
      S (J) := Character'Val (16#BF#);
      Bits := FS_Codecs.UTF8_Groups.Window_Mask (S, 0);
      Check (Bits = Shift_Left (1, J - 1), "window continuation");
      for N in 1 .. 4 loop
         Bits := FS_Codecs.UTF8_Groups.Drop (Bits, 16);
         Check
           (FS_Codecs.UTF8_Groups.End_Mask (Bits)
            = (if J - 16 * N in 2 .. 16
               then 16#7FFF# - Shift_Left (1, J - 16 * N - 2)
               else 16#7FFF#),
            "shifted group mask");
      end loop;
      S (J) := 'a';
   end loop;
end Window_Checks;
