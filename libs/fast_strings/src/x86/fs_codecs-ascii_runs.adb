with Interfaces; use Interfaces;

package body FS_Codecs.ASCII_Runs
  with SPARK_Mode
is
   function Plain (S : Narrow) return Boolean is
      Bits : Unsigned_8 := 0;
   begin
      for I in S'Range loop
         Bits := Bits or Character'Pos (S (I));
         pragma
           Loop_Invariant
             ((Bits < 128) = (for all J in 1 .. I => S (J) <= ASCII.DEL));
      end loop;
      return Bits < 128;
   end Plain;
   function Plain (S : Wide) return Boolean is
      Bits : Unsigned_16 := 0;
   begin
      for I in S'Range loop
         Bits := Bits or Wide_Character'Pos (S (I));
         pragma
           Loop_Invariant
             ((Bits < 128)
                = (for all J in 1 .. I => Wide_Character'Pos (S (J)) < 128));
      end loop;
      return Bits < 128;
   end Plain;
   procedure Expand (S : Narrow; T : out Wide) is
   begin
      for I in T'Range loop
         T (I) := Wide_Character'Val (Character'Pos (S (I)));
         pragma Loop_Invariant (T (1 .. I)'Initialized);
         pragma
           Loop_Invariant
             (for all J in 1 .. I =>
                Wide_Character'Pos (T (J)) = Character'Pos (S (J)));
      end loop;
   end Expand;
   procedure Compress (S : Wide; T : out Narrow) is
   begin
      for I in T'Range loop
         T (I) := Character'Val (Wide_Character'Pos (S (I)) mod 256);
         pragma Loop_Invariant (T (1 .. I)'Initialized);
         pragma
           Loop_Invariant
             (for all J in 1 .. I =>
                Character'Pos (T (J)) = Wide_Character'Pos (S (J)));
      end loop;
   end Compress;
end FS_Codecs.ASCII_Runs;
