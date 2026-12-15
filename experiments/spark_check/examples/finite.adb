package body Finite is
   procedure Change (I : Small; C : Color; N : Counter) is
   begin
      if C = Red then
         X := I;
      elsif C = Blue then
         X := -I;
      end if;
      M := N + 1;
      Ready := False;
   end Change;
   procedure Change (I : Small) is
   begin
      X := I;
   end Change;
   procedure Nested (I : Small) is
   begin
      Change (I);
   end Nested;
   procedure Narrow (I : Small) is
   begin
      X := I + 1;
   end Narrow;
   procedure Fetch (I : Small) is
   begin
      X := Data (I);
   end Fetch;
   procedure Overflow (I : Edge) is
      T : Integer := I + 1;
   begin
      pragma Assert (T = Integer'Last);
   end Overflow;
   procedure Broken (I : Small) is
   begin
      X := I;
   end Broken;
   procedure Disabled is
   begin
      X := 2;
   end Disabled;
   procedure Stop is
   begin
      Ready := False;
   end Stop;
   procedure Arithmetic (A : Small; B : Small; Kind : Small) is
   begin
      if Kind = -2 then
         X := A * B;
      elsif Kind = -1 then
         X := A / B;
      elsif Kind = 0 then
         X := A rem B;
      elsif Kind = 1 then
         X := A mod B;
      else
         X := A - B;
      end if;
   end Arithmetic;
   procedure Illegal is
   begin
      while Ready loop
         Ready := False;
      end loop;
   end Illegal;
end Finite;
