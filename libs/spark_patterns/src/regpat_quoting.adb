package body Regpat_Quoting
  with SPARK_Mode
is
   function Width (C : Character) return Positive
   is (if Quoted (C) then 2 else 1);

   function Length (S : String; N : Natural) return Wide
   is (if N = 0
       then 0
       else Length (S, N - 1) + Wide (Width (Byte (S, N - 1))));

   function Measure (S : String) return Wide is
      N : Wide := 0;
   begin
      for I in 1 .. S'Length loop
         pragma Loop_Invariant (Static => N = Length (S, I - 1));
         N := N + Wide (Width (Byte (S, I - 1)));
      end loop;
      return N;
   end Measure;

   function Matches (S, R : String; N : Positive) return Boolean
   is (declare
         Ch      : constant Character := Byte (S, N - 1);
         End_Pos : constant Wide := Length (S, N);
       begin
         R'First = 1
         and then End_Pos <= Wide (R'Last)
         and then R (Positive (End_Pos)) = Ch
         and then (if Quoted (Ch)
                   then
                     End_Pos >= 2 and then R (Positive (End_Pos - 1)) = '\'))
   with Ghost => Static, Pre => N <= S'Length;

   function Correct (Source, Result : String) return Boolean
   is (Result'First = 1
       and then Wide (Result'Length) = Length (Source, Source'Length)
       and then (for all I in 1 .. Source'Length =>
                   Matches (Source, Result, I)));

   procedure Bound (S : String; N : Natural)
   with
     Ghost => Static,
     Pre   => N <= S'Length,
     Post  => Length (S, N) <= Length (S, S'Length)
   is
   begin
      for I in N .. S'Length loop
         pragma Loop_Invariant (Length (S, N) <= Length (S, I));
      end loop;
   end Bound;

   procedure Unit (S, Q : String; I : Positive)
   with
     Ghost => Static,
     Pre   => I <= S'Length and then Correct (S, Q),
     Post  =>
       Length (S, I - 1) < Wide (Q'Length)
       and then (declare
                   J : constant Natural := Natural (Length (S, I - 1));
                   K : constant Natural := Last_Byte (Q, J);
                 begin
                   K < Q'Length
                   and then Wide (K + 1) = Length (S, I)
                   and then Byte (Q, K) = Byte (S, I - 1)
                   and then Quoted (Byte (Q, K)) = (J /= K)
                   and then Byte (Q, J) not in '*' | '+' | '?' | '{')
   is
   begin
      pragma Assert (Matches (S, Q, I));
      pragma
        Assert
          (Length (S, I) = Length (S, I - 1) + Wide (Width (Byte (S, I - 1))));
   end Unit;

   function Through (S, Q : String; N : Natural; C : Cursor) return Boolean
   is (if Footprint (S, N) > Max_Code
       then C.Error
       else
         not C.Error
         and then C.Depth = 0
         and then C.Peak = 0
         and then C.Count = 0
         and then not C.Alternation
         and then C.Steps = N
         and then Wide (C.Used) = Footprint (S, N)
         and then Wide (C.Offset) = Length (S, N)
         and then (for all I in 1 .. N => Spells (S, Q, I)))
   with Ghost => Static, Pre => N <= S'Length;

   procedure Read_One (S, Q : String; I : Positive)
   with
     Ghost => Static,
     Pre   =>
       I <= S'Length
       and then Correct (S, Q)
       and then (for all C of S => C /= ASCII.NUL)
       and then Through (S, Q, I - 1, Prefix (Q, False, I - 1)),
     Post  => Through (S, Q, I, Prefix (Q, False, I))
   is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Spells);
      C : constant Cursor := Prefix (Q, False, I - 1);
      H : constant Instruction := (Literal, Byte (S, I - 1), Once);
   begin
      pragma
        Assert (Footprint (S, I) = Footprint (S, I - 1) + Wide (Cost (H)));
      if C.Error then
         return;
      end if;
      Unit (S, Q, I);
      if I < S'Length then
         Unit (S, Q, I + 1);
      end if;
      pragma Assert (Is_Literal (Q, C.Offset));
      pragma Assert (Prefix (Q, False, I) = Scan (Q, False, C).Tail);
      if Footprint (S, I) <= Max_Code then
         pragma Assert (Spells (S, Q, I));
      end if;
   end Read_One;

   procedure Read_Literal (S, Q : String; I : Positive) is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Spells);
   begin
      null;
   end Read_Literal;

   procedure Lemma_Read (S, Q : String) is
   begin
      for I in 1 .. S'Length loop
         pragma
           Loop_Invariant (Through (S, Q, I - 1, Prefix (Q, False, I - 1)));
         Read_One (S, Q, I);
      end loop;
      declare
         C : constant Cursor := Prefix (Q, False, S'Length);
      begin
         pragma Assert (C.Error or else C.Offset = Q'Length);
         for I in S'Length .. Q'Length loop
            pragma Loop_Invariant (Prefix (Q, False, I) = C);
         end loop;
      end;
   end Lemma_Read;

   function Escape (S : String; Size : Natural) return String is
      K : Natural := 0;
   begin
      return R : String (1 .. Size) := [others => ' '] do
         for I in 1 .. S'Length loop
            pragma Loop_Invariant (Static => Wide (K) = Length (S, I - 1));
            pragma
              Loop_Invariant
                (Static =>
                   (for all J in 1 .. I - 1 =>
                      Length (S, J) <= Wide (K) and Matches (S, R, J)));
            Bound (S, I);
            if Quoted (Byte (S, I - 1)) then
               K := K + 1;
               R (K) := '\';
            end if;
            K := K + 1;
            R (K) := Byte (S, I - 1);
         end loop;
      end return;
   end Escape;
end Regpat_Quoting;
