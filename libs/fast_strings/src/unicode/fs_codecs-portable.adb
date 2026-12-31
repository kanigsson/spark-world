with Interfaces; use Interfaces;

package body FS_Codecs.Portable
  with SPARK_Mode
is
   Scan_Size : constant := 256;
   function ASCII_Chunk (S : String) return Boolean
   with
     Inline_Always,
     Pre  => S'Length = Scan_Size,
     Post => ASCII_Chunk'Result = (for all C of S => C <= ASCII.DEL)
   is
      Bits : Unsigned_8 := 0;
   begin
      for I in S'Range loop
         Bits := Bits or Character'Pos (S (I));
         pragma
           Loop_Invariant
             ((Bits < 128)
                = (for all J in S'First .. I => S (J) <= ASCII.DEL));
      end loop;
      return Bits < 128;
   end ASCII_Chunk;

   function ASCII_Prefix (S : String) return Natural is
      Start : Integer := S'First;
   begin
      if S'Length = 0 then
         return 0;
      end if;
      while Start <= S'Last - Scan_Size loop
         pragma Loop_Invariant (Start in S'Range);
         pragma
           Loop_Invariant
             (for all J in S'First .. Start - 1 => S (J) <= ASCII.DEL);
         pragma Loop_Variant (Increases => Start);
         exit when not ASCII_Chunk (S (Start .. Start + (Scan_Size - 1)));
         Start := Start + Scan_Size;
      end loop;
      for I in Start .. S'Last loop
         if S (I) > ASCII.DEL then
            return I - S'First;
         end if;
         pragma
           Loop_Invariant (for all J in S'First .. I => S (J) <= ASCII.DEL);
      end loop;
      return S'Length;
   end ASCII_Prefix;

   --  A lead byte requires a continuation at the next position, the next
   --  two positions for E0..EF and the next three for F0..F4.
   function Needs_Trail (A, B, C : Character) return Boolean
   is (Character'Pos (A) >= 16#F0#
       or Character'Pos (B) >= 16#E0#
       or Character'Pos (C) >= 16#C2#);

   --  Check D using just its three predecessors. The second-byte
   --  restrictions exclude overlong encodings, surrogates and values
   --  above U+10FFFF. Keep the tests independent for vectorization.
   function Allowed (A, B, C, D : Character) return Boolean
   is (Character'Pos (D) not in 16#C0# .. 16#C1#
       and Character'Pos (D) <= 16#F4#
       and ((Character'Pos (D) in 16#80# .. 16#BF#) = Needs_Trail (A, B, C))
       and (Character'Pos (C) /= 16#E0# or Character'Pos (D) >= 16#A0#)
       and (Character'Pos (C) /= 16#ED# or Character'Pos (D) < 16#A0#)
       and (Character'Pos (C) /= 16#F0# or Character'Pos (D) >= 16#90#)
       and (Character'Pos (C) /= 16#F4# or Character'Pos (D) < 16#90#))
   with Inline_Always;

   --  Missing predecessors at the left edge behave like ASCII.
   function Byte_At (S : String; I : Integer) return Character
   is (if I in S'Range then S (I) else ASCII.NUL);

   function Valid_At (S : String; I : Positive) return Boolean
   is (Allowed
         (Byte_At (S, I - 3), Byte_At (S, I - 2), Byte_At (S, I - 1), S (I)))
   with Pre => I in S'Range;

   function Complete (S : String) return Boolean
   is (S'Length = 0
       or else not Needs_Trail
                     (Byte_At (S, S'Last - 2),
                      Byte_At (S, S'Last - 1),
                      S (S'Last)));

   function Valid_UTF8 (S : String) return Boolean
   is (Complete (S) and then (for all I in S'Range => Valid_At (S, I)));

   --  The byte filter rejects a forbidden lead at its own position.
   --  The scalar model checks it with its successor, using a final NUL
   --  to test completeness. Relate the two sets of local checks.
   procedure Equivalent (S : String)
   with Ghost, Post => Valid_UTF8 (S) = UTF8_Model.Valid (S)
   is
      use type UTF8_Model.Position;
      subtype Pos is UTF8_Model.Position;
      N      : constant Pos := Pos (S'Length);
      Old_OK : constant Boolean := Valid_UTF8 (S);
      New_OK : constant Boolean := UTF8_Model.Checked (S, N + 1);
   begin
      for J in S'Range loop
         declare
            I : constant Pos := Pos (J - S'First);
         begin
            if Old_OK then
               pragma Assert (Valid_At (S, J));
               pragma Assert (if J > S'First then Valid_At (S, J - 1));
               pragma Assert (UTF8_Model.Valid_At (S, I));
            end if;
            if New_OK then
               pragma Assert (UTF8_Model.Valid_At (S, I));
               pragma Assert (UTF8_Model.Valid_At (S, I + 1));
               pragma Assert (Valid_At (S, J));
            end if;
         end;
         pragma
           Loop_Invariant
             (if Old_OK then UTF8_Model.Checked (S, Pos (J - S'First) + 1));
         pragma
           Loop_Invariant
             (if New_OK then (for all K in S'First .. J => Valid_At (S, K)));
      end loop;
      if Old_OK then
         pragma Assert (if S'Length > 0 then Valid_At (S, S'Last));
         pragma Assert (UTF8_Model.Valid_At (S, N));
         pragma Assert (UTF8_Model.Checked (S, N + 1));
      end if;
      if New_OK then
         pragma Assert (UTF8_Model.Valid_At (S, N));
         pragma Assert (Complete (S));
      end if;
   end Equivalent;

   function Valid_Block (Data : String) return Boolean
   with
     Inline_Always,
     Pre  => Data'Length > 3,
     Post =>
       Valid_Block'Result
       = (for all I in Data'First + 3 .. Data'Last => Valid_At (Data, I))
   is
      OK : Boolean := True;
   begin
      for I in Data'First + 3 .. Data'Last loop
         OK :=
           OK and Allowed (Data (I - 3), Data (I - 2), Data (I - 1), Data (I));
         pragma
           Loop_Invariant
             (OK = (for all J in Data'First + 3 .. I => Valid_At (Data, J)));
      end loop;
      return OK;
   end Valid_Block;

   function Is_UTF8 (S : String) return Boolean is
      Done : Natural := ASCII_Prefix (S);
   begin
      Equivalent (S);
      if not Complete (S) then
         return False;
      end if;
      while Done < S'Length loop
         pragma Loop_Invariant (Done <= S'Length);
         pragma
           Loop_Invariant
             (for all J in S'Range =>
                (if J - S'First < Done then Valid_At (S, J)));
         pragma Loop_Variant (Increases => Done);
         if Done >= 3 then
            declare
               Last : constant Positive :=
                 Done + Natural'Min (Scan_Size, S'Length - Done);
            begin
               if not Valid_Block
                        (S (S'First + Done - 3 .. S'First - 1 + Last))
               then
                  return False;
               end if;
               Done := Last;
            end;
         else
            if not Valid_At (S, S'First + Done) then
               return False;
            end if;
            Done := Done + 1;
         end if;
      end loop;
      return True;
   end Is_UTF8;

end FS_Codecs.Portable;
