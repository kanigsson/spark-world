package body Commands
  with SPARK_Mode
is
   function Indentation (B : Text; A, Limit : Position) return Length is
      Q : Position := A;
   begin
      while Q < Limit and then Element (B, Q) in ' ' | HT loop
         Q := Q + 1;
         pragma Loop_Invariant (Q in A .. Limit);
         pragma
           Loop_Invariant
             (Static =>
                (for all I in A .. Q - 1 => Element (B, I) in ' ' | HT));
         pragma Loop_Variant (Increases => Q);
      end loop;
      return Q - A;
   end Indentation;

   function After
     (Op : Action; From : Position; Size : Length; Add_Break : Boolean)
      return Selection is
   begin
      if Op in Paste_After | Paste_Before | Substitute and then Size > 0 then
         return (From + Boolean'Pos (Add_Break), From + Size - 1);
      elsif Op = Open_Above then
         return (others => From + Size - 1);
      else
         return (others => From + Size);
      end if;
   end After;

   function Nearest
     (B        : Text;
      N        : Length;
      Pattern  : Wide_Wide_String;
      Lo, Hi   : Natural;
      Backward : Boolean) return Length is
   begin
      if Backward then
         for I in reverse Lo .. Hi loop
            if Match (B, N, Pattern, I) then
               return I;
            end if;
            pragma
              Loop_Invariant
                (Static =>
                   (for all J in I .. Hi => not Match (B, N, Pattern, J)));
         end loop;
      else
         for I in Lo .. Hi loop
            if Match (B, N, Pattern, I) then
               return I;
            end if;
            pragma
              Loop_Invariant
                (Static =>
                   (for all J in Lo .. I => not Match (B, N, Pattern, J)));
         end loop;
      end if;
      return 0;
   end Nearest;

   function Find
     (B        : Text;
      N        : Length;
      From     : Position;
      Pattern  : Wide_Wide_String;
      Backward : Boolean) return Natural
   is
      Hit : Length;
   begin
      if Backward then
         Hit := Nearest (B, N, Pattern, 1, From - 1, True);
         if Hit = 0 then
            Hit := Nearest (B, N, Pattern, From, N, True);
         end if;
      else
         Hit := Nearest (B, N, Pattern, Integer'Min (N, From) + 1, N, False);
         if Hit = 0 then
            Hit := Nearest (B, N, Pattern, 1, Integer'Min (N, From), False);
         end if;
      end if;
      return Hit;
   end Find;
end Commands;
