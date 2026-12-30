package body Layout
  with SPARK_Mode
is
   procedure Build (D : Document; L : in out Locations; Span : Wrap_Width) is
   begin
      L (1) := (1, 0);
      for I in 1 .. D.N loop
         L (I + 1) := Next (D, I, L (I), Span);
         pragma
           Loop_Invariant
             (Static =>
                (if Span > 0
                 then (for all J in 1 .. I + 1 => L (J).X < Span)));
         pragma Loop_Invariant (L (1) = (1, 0));
         pragma
           Loop_Invariant (L (I + 1).Line <= I + 1 and L (I + 1).X <= 4 * I);
         pragma
           Loop_Invariant
             (Static =>
                (for all J in 1 .. I =>
                   L (J).Line <= J
                   and then L (J).X <= 4 * (J - 1)
                   and then L (J + 1) = Next (D, J, L (J), Span)));
      end loop;
   end Build;

   procedure Arrange
     (D : Document; L : in out Maps; Cols : Extent; Settings : Options) is
   begin
      Build (D, L.Logical, 0);
      Build (D, L.Visual, Span_For (L.Logical (D.N + 1).Line, Cols, Settings));
   end Arrange;

   function Locate
     (L : Locations; N : Length; Line : Positive; X : Natural) return Position
   is
      Lo  : Position := 1;
      Hi  : Position := N + 1;
      Mid : Position;
   begin
      while Lo < Hi loop
         pragma
           Loop_Invariant
             (Lo <= Hi and Hi <= N + 1 and Before (L (Lo), Line, X));
         pragma
           Loop_Invariant (Hi > N or else not Before (L (Hi + 1), Line, X));
         pragma Loop_Variant (Decreases => Hi - Lo);
         Mid := (Lo + Hi + 1) / 2;
         if Before (L (Mid), Line, X) then
            Lo := Mid;
         else
            Hi := Mid - 1;
         end if;
      end loop;
      return Lo;
   end Locate;
end Layout;
