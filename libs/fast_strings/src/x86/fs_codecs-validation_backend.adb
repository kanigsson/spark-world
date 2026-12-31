with FS_Codecs.UTF8_Lookup.AVX2;
with FS_Codecs.UTF8_Model;  use FS_Codecs.UTF8_Model;
with FS_Codecs.UTF8_Blocks; use FS_Codecs.UTF8_Blocks;
with FS_Codecs.ASCII_Runs;
with Interfaces;            use Interfaces;
with FS_Codecs.Vectors;     use FS_Codecs.Vectors;

package body FS_Codecs.Validation_Backend
  with SPARK_Mode
is

   package Prefix is new ASCII_Runs (256);

   use type UTF8_Model.Position;

   --  Further zero padding after the first NUL cannot cause a new
   --  failure. An outstanding continuation there would also have been
   --  required at the first NUL.
   procedure Finish (S : String; Count : UTF8_Model.Offset)
   with
     Ghost,
     Pre  => Count > UTF8_Model.Position (S'Length),
     Post =>
       UTF8_Model.Checked (S, Count)
       = UTF8_Model.Checked (S, UTF8_Model.Position (S'Length) + 1)
   is
      use UTF8_Model;
      N : constant Offset := Position (S'Length);
   begin
      if Checked (S, N + 1) then
         pragma Assert (Valid_At (S, N));
         pragma
           Assert
             (At_Byte (S, N - 1) < 16#C0# and At_Byte (S, N - 2) < 16#E0#);
         pragma
           Assert
             (for all I in Offset range N + 1 .. Count - 1 => Valid_At (S, I));
      end if;
   end Finish;

   --  Prefix.Plain takes a one-based constrained slice. Transfer its
   --  result to the zero-based positions of the original string.
   procedure Prefix_Bytes (S : String; F : Natural)
   with
     Ghost,
     Pre  =>
       S'Length - F >= Prefix.Size
       and then (for all J in Prefix.Narrow'Range =>
                   S (S'First + F + (J - 1)) <= ASCII.DEL),
     Post =>
       (for all J in
          UTF8_Model.Offset
            range UTF8_Model.Position (F)
                  .. UTF8_Model.Position (F)
                     + UTF8_Model.Position (Prefix.Size)
                     - 1 =>
          UTF8_Model.At_Byte (S, J) = 0)
   is
      use UTF8_Model;
   begin
      for J in
        Offset range Position (F) .. Position (F) + Position (Prefix.Size) - 1
      loop
         pragma Assert (Natural (J) - F + 1 in Prefix.Narrow'Range);
         pragma Assert (S (S'First + Natural (J)) <= ASCII.DEL);
         pragma
           Loop_Invariant
             (for all K in Offset range Position (F) .. J =>
                At_Byte (S, K) = 0);
      end loop;
   end Prefix_Bytes;

   function Is_UTF8 (Source : String) return Boolean is
      use UTF8_Model;
      I         : Natural := 0;
      Last, Bad : Bytes := Zero;
      X         : Bytes;
      Tail      : Octets := (others => ASCII.NUL);
   begin
      while I <= Source'Length - Prefix.Size loop
         pragma Loop_Invariant (I <= Source'Length);
         pragma Loop_Invariant (State (Source, Position (I), Last, Bad));
         pragma Loop_Variant (Increases => I);
         declare
            J    : constant Positive := Source'First + I;
            Part : String renames Source (J .. J + (Prefix.Size - 1));
         begin
            exit when
              not (if Use_AVX2
                   then UTF8_Lookup.AVX2.Plain_Prefix (Part)
                   else Prefix.Plain (Part));
         end;
         pragma
           Assert
             (At_Byte (Source, Position (I) - 3) = 0
                and At_Byte (Source, Position (I) - 2) = 0
                and At_Byte (Source, Position (I) - 1) = 0);
         pragma
           Assert
             (for all J in Prefix.Narrow'Range =>
                Source (Source'First + I + (J - 1)) <= ASCII.DEL);
         Prefix_Bytes (Source, I);
         Skip_ASCII
           (Source, Position (I), Position (I) + Position (Prefix.Size));
         I := I + Prefix.Size;
      end loop;
      if Use_AVX2 then
         if Source'Length - I >= 64 then
            UTF8_Lookup.AVX2.Scan (Source, I, Last, Bad);
         end if;
      else
         declare
            Plain : Boolean;
         begin
            while Source'Length - I >= 64 loop
               pragma Loop_Invariant (I <= Source'Length);
               pragma Loop_Invariant (State (Source, Position (I), Last, Bad));
               pragma Loop_Variant (Increases => I);
               Inspect (Source, I, Last, Bad, Plain);
               I := I + 64;
            end loop;
         end;
      end if;
      while Source'Length - I >= 16 loop
         pragma Loop_Invariant (I <= Source'Length);
         pragma Loop_Invariant (State (Source, Position (I), Last, Bad));
         pragma Loop_Variant (Increases => I);
         X := Read (Source, I);
         Add (Source, I, Last, X, Bad);
         Last := X;
         I := I + 16;
      end loop;
      if I < Source'Length then
         Tail (1 .. Source'Length - I) :=
           Source (Source'First + I .. Source'Last);
      end if;
      --  Include one extra ASCII byte even at an exact register boundary.
      X := Load (Tail);
      Add (Source, I, Last, X, Bad);
      Finish (Source, Position (I) + 16);
      return All_Zero (Bad);
   end Is_UTF8;

end FS_Codecs.Validation_Backend;
