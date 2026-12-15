with Interfaces; use Interfaces;

package body Fast_Strings
  with SPARK_Mode
is

   ----------
   -- Find --
   ----------

   function Find (S : String; Item : Character) return Natural is
   begin
      for I in S'Range loop
         if S (I) = Item then
            return I;
         end if;
         pragma Loop_Invariant (for all J in S'First .. I => S (J) /= Item);
      end loop;
      return 0;
   end Find;

   ------------------
   -- Reverse_Find --
   ------------------

   function Reverse_Find (S : String; Item : Character) return Natural is
   begin
      for I in reverse S'Range loop
         if S (I) = Item then
            return I;
         end if;
         pragma Loop_Invariant (for all J in I .. S'Last => S (J) /= Item);
      end loop;
      return 0;
   end Reverse_Find;

   -----------
   -- Count --
   -----------

   function Count (S : String; Item : Character) return Natural is
      --  A modular reduction lets the compiler vectorize the additions.
      --  The invariant bounds the exact sum by the number of bytes seen.
      Total : Unsigned_32 := 0;
   begin
      for I in S'Range loop
         Total := Total + Boolean'Pos (S (I) = Item);
         pragma
           Loop_Invariant
             (Total = Unsigned_32 (Prefix_Count (S, Item, I - S'First + 1)));
      end loop;
      return Natural (Total);
   end Count;

   -------------
   -- Replace --
   -------------

   procedure Replace (S : in out String; From, To : Character) is
   begin
      for I in S'Range loop
         S (I) := (if S (I) = From then To else S (I));
         pragma
           Loop_Invariant
             (for all J in S'First .. I =>
                S (J)
                = (if S'Loop_Entry (J) = From then To else S'Loop_Entry (J)));
      end loop;
   end Replace;

   --------------
   -- Is_ASCII --
   --------------

   function Is_ASCII (S : String) return Boolean is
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
   end Is_ASCII;

   --------------------
   -- To_Lower_ASCII --
   --------------------

   procedure To_Lower_ASCII (S : in out String) is
   begin
      for I in S'Range loop
         S (I) :=
           (if S (I) in 'A' .. 'Z'
            then Character'Val (Character'Pos (S (I)) + 32)
            else S (I));
         pragma
           Loop_Invariant
             (for all J in S'First .. I =>
                S (J)
                = (if S'Loop_Entry (J) in 'A' .. 'Z'
                   then Character'Val (Character'Pos (S'Loop_Entry (J)) + 32)
                   else S'Loop_Entry (J)));
      end loop;
   end To_Lower_ASCII;

   --------------------
   -- To_Upper_ASCII --
   --------------------

   procedure To_Upper_ASCII (S : in out String) is
   begin
      for I in S'Range loop
         S (I) :=
           (if S (I) in 'a' .. 'z'
            then Character'Val (Character'Pos (S (I)) - 32)
            else S (I));
         pragma
           Loop_Invariant
             (for all J in S'First .. I =>
                S (J)
                = (if S'Loop_Entry (J) in 'a' .. 'z'
                   then Character'Val (Character'Pos (S'Loop_Entry (J)) - 32)
                   else S'Loop_Entry (J)));
      end loop;
   end To_Upper_ASCII;

end Fast_Strings;
