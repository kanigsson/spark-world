package body Pattern_Bytes.Runs
  with SPARK_Mode
is
   --  Skip a group of eight only when every byte can be passed over.
   --  The scalar loop then recovers the exact stopping position.
   function Skip
     (S : String; I : Natural; C : Character; Equal : Boolean) return Boolean
   is (if Equal
       then
         Byte (S, I) /= C
         and then Byte (S, I + 1) /= C
         and then Byte (S, I + 2) /= C
         and then Byte (S, I + 3) /= C
         and then Byte (S, I + 4) /= C
         and then Byte (S, I + 5) /= C
         and then Byte (S, I + 6) /= C
         and then Byte (S, I + 7) /= C
       else S (S'First + I .. S'First + I + 7) = String'[1 .. 8 => C])
   with Inline, Pre => I <= S'Length - 8;
   pragma
     Postcondition
       (Static =>
          (if Skip'Result
           then (for all J in I .. I + 7 => (Byte (S, J) = C) /= Equal)));

   function First
     (S           : String;
      Base, Limit : Natural;
      Target      : Character;
      Equal       : Boolean := True) return Natural
   is
      I : Natural := Base;
   begin
      while I <= Limit - 8 and then Skip (S, I, Target, Equal) loop
         I := I + 8;
         pragma Loop_Variant (Increases => I);
         pragma Loop_Invariant (I in Base .. Limit);
         pragma
           Loop_Invariant
             (Static =>
                (for all J in Base .. I - 1 =>
                   (Byte (S, J) = Target) /= Equal));
      end loop;
      while I < Limit and then (Byte (S, I) = Target) /= Equal loop
         I := I + 1;
         pragma Loop_Variant (Increases => I);
         pragma Loop_Invariant (I in Base .. Limit);
         pragma
           Loop_Invariant
             (Static =>
                (for all J in Base .. I - 1 =>
                   (Byte (S, J) = Target) /= Equal));
      end loop;
      return I;
   end First;
end Pattern_Bytes.Runs;
