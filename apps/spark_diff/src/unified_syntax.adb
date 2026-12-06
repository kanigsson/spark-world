package body Unified_Syntax
  with SPARK_Mode
is
   use Unified_Numbers;
   type Token is record
      Stop : Natural;
      N    : Decoded;
   end record;

   function Number (Line : String; Before : Natural) return Token
   with
     Pre  =>
       Line'Last <= Max_Input and then Before in Line'First - 1 .. Line'Last,
     Post =>
       Number'Result.Stop in Before .. Line'Last
       and then (for all I in Before + 1 .. Number'Result.Stop =>
                   Line (I) in '0' .. '9')
       and then (Number'Result.Stop = Line'Last
                 or else Line (Number'Result.Stop + 1) not in '0' .. '9')
       and then Number'Result.N
                = (if Number'Result.Stop = Before
                   then -1
                   else Value (Line (Before + 1 .. Number'Result.Stop)))
   is
      T : Token := (Before, 0);
   begin
      while T.Stop < Line'Last and then Line (T.Stop + 1) in '0' .. '9' loop
         pragma Loop_Invariant (T.Stop in Before .. Line'Last);
         pragma
           Loop_Invariant
             (for all I in Before + 1 .. T.Stop => Line (I) in '0' .. '9');
         pragma Loop_Invariant (T.N = Value (Line (Before + 1 .. T.Stop)));
         pragma Loop_Variant (Increases => T.Stop);
         T.Stop := T.Stop + 1;
         T.N := Append_Digit (T.N, Line (T.Stop));
      end loop;
      if T.Stop = Before then
         T.N := -1;
      end if;
      return T;
   end Number;

   type Field is record
      Valid : Boolean;
      Stop  : Natural;
      R     : Span;
   end record;
   function Read_Field (Line : String; Before : Natural) return Field
   is (declare
         A : constant Token := Number (Line, Before);
         B : constant Token :=
           (if A.Stop < Line'Last and then Line (A.Stop + 1) = ','
            then Number (Line, A.Stop + 1)
            else (A.Stop, 1));
       begin
         (if A.N < 0 or else B.N < 0 or else (A.N = 0 and B.N > 0)
          then (False, B.Stop, (0, 0))
          else (True, B.Stop, ((if B.N = 0 then A.N else A.N - 1), B.N))))
   with
     Pre      =>
       Line'Last <= Max_Input and then Before in Line'First - 1 .. Line'Last,
     Annotate => (GNATprove, Hide_Info, "Expression_Function_Body"),
     Post     => Read_Field'Result.Stop in Before .. Line'Last;

   function Hunk (Line : String) return Header
   is (if Line'Length < 4 or else Line (Line'First .. Line'First + 3) /= "@@ -"
       then Invalid
       else
         (declare
            A : constant Field := Read_Field (Line, Line'First + 3);
          begin
            (if not A.Valid
               or else A.Stop + 2 > Line'Last
               or else Line (A.Stop + 1 .. A.Stop + 2) /= " +"
             then Invalid
             else
               (declare
                  B : constant Field := Read_Field (Line, A.Stop + 2);
                begin
                  (if not B.Valid
                     or else B.Stop + 3 > Line'Last
                     or else Line (B.Stop + 1 .. B.Stop + 3) /= " @@"
                     or else (B.Stop + 3 < Line'Last
                              and then Line (B.Stop + 4) /= ' ')
                     or else (A.R.Count = 0 and B.R.Count = 0)
                   then Invalid
                   else (True, A.R, B.R))))));

   --  Equal digit strings may have different Ada lower bounds.
   procedure Equal_Values (A, B : String)
   with
     Ghost,
     Pre                => A = B,
     Post               => Value (A) = Value (B),
     Subprogram_Variant => (Decreases => A'Length)
   is
   begin
      if A'Length > 0 then
         Equal_Values (A (A'First .. A'Last - 1), B (B'First .. B'Last - 1));
      end if;
   end Equal_Values;

   procedure Read_Image (Line, Dig : String; Before : Natural; N : Offset)
   with
     Ghost,
     Pre  =>
       Line'Last in 0 .. Max_Input
       and then Before >= Line'First - 1
       and then Dig'Length in 1 .. Offset'Width
       and then Before <= Line'Last - Dig'Length
       and then Line (Before + 1 .. Before + Dig'Length) = Dig
       and then (for all C of Dig => C in '0' .. '9')
       and then Value (Dig) = N
       and then (Before + Dig'Length = Line'Last
                 or else Line (Before + Dig'Length + 1) not in '0' .. '9'),
     Post => Number (Line, Before) = (Before + Dig'Length, N)
   is
      T    : constant Token := Number (Line, Before);
      Last : constant Natural := Before + Dig'Length;
   begin
      if T.Stop < Last then
         pragma Assert (Dig (Dig'First + (T.Stop - Before)) in '0' .. '9');
      elsif T.Stop > Last then
         pragma Assert (Line (Last + 1) in '0' .. '9');
      end if;
      pragma Assert (T.Stop = Last);
      Equal_Values (Line (Before + 1 .. Last), Dig);
   end Read_Image;

   procedure Equal_Slice (X, Y : String; First, Last : Positive)
   with
     Ghost,
     Pre  =>
       X'First = 1
       and then Y'First = 1
       and then X = Y
       and then First <= Last
       and then Last <= X'Last,
     Post => X (First .. Last) = Y (First .. Last)
   is
   begin
      for I in First .. Last loop
         pragma Loop_Invariant (for all J in First .. I => X (J) = Y (J));
      end loop;
   end Equal_Slice;

   procedure Valid_Fields
     (Line : String; Old_File, New_File : Span; K, L : Natural)
   with
     Ghost,
     Pre  =>
       Line'First = 1
       and then Line'Last in 7 .. Max_Input
       and then K in 4 .. Line'Last - 2
       and then L in K + 2 .. Line'Last - 3
       and then (Old_File.Count > 0 or New_File.Count > 0)
       and then Line (1 .. 4) = "@@ -"
       and then Line (K + 1 .. K + 2) = " +"
       and then Line (L + 1 .. L + 3) = " @@"
       and then (L + 3 = Line'Last or else Line (L + 4) = ' ')
       and then Read_Field (Line, 4) = (True, K, Old_File)
       and then Read_Field (Line, K + 2) = (True, L, New_File),
     Post => Hunk (Line) = (True, Old_File, New_File)
   is
   begin
      null;
   end Valid_Fields;

   function Image (Old_File, New_File : Span) return String is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Read_Field);
      X    : constant Offset :=
        Old_File.Before + Boolean'Pos (Old_File.Count > 0);
      Y    : constant Offset :=
        New_File.Before + Boolean'Pos (New_File.Count > 0);
      A    : constant String := Decimal (X);
      B    : constant String := Decimal (Old_File.Count);
      C    : constant String := Decimal (Y);
      D    : constant String := Decimal (New_File.Count);
      K    : constant Natural := 5 + A'Length + B'Length;
      L    : constant Natural := K + 3 + C'Length + D'Length;
      Line : constant String :=
        "@@ -" & A & "," & B & " +" & C & "," & D & " @@";
      procedure Check_Characters
      with
        Ghost,
        Post =>
          (for all J in Line'Range => Line (J) not in ASCII.LF | ASCII.NUL)
      is
      begin
         for I in Line'Range loop
            if I in 5 .. 4 + A'Length then
               pragma Assert (Line (I) = A (I - 4));
            elsif I in 6 + A'Length .. K then
               pragma Assert (Line (I) = B (I - 5 - A'Length));
            elsif I in K + 3 .. K + 2 + C'Length then
               pragma Assert (Line (I) = C (I - K - 2));
            elsif I in K + 4 + C'Length .. L then
               pragma Assert (Line (I) = D (I - K - 3 - C'Length));
            else
               pragma Assert (Line (I) in '@' | ' ' | '-' | '+' | ',');
            end if;
            pragma
              Loop_Invariant
                (for all J in 1 .. I => Line (J) not in ASCII.LF | ASCII.NUL);
         end loop;
      end Check_Characters;
   begin
      Read_Image (Line, A, 4, X);
      Read_Image (Line, B, 5 + A'Length, Old_File.Count);
      pragma Assert (Read_Field (Line, 4) = (True, K, Old_File));
      Read_Image (Line, C, K + 2, Y);
      Read_Image (Line, D, K + 3 + C'Length, New_File.Count);
      pragma Assert (Read_Field (Line, K + 2) = (True, L, New_File));
      pragma Assert (Line (K + 1) = ' ' and then Line (K + 2) = '+');
      pragma Assert (Line (K + 1 .. K + 2) = " +");
      Valid_Fields (Line, Old_File, New_File, K, L);
      Check_Characters;
      return Line;
   end Image;
   procedure Equal_Number (X, Y : String; Before : Natural)
   with
     Ghost,
     Pre  =>
       X'First = 1
       and then Y'First = 1
       and then X = Y
       and then X'Last in 0 .. Max_Input
       and then Y'Last = X'Last
       and then Before <= X'Last,
     Post => Number (X, Before) = Number (Y, Before)
   is
      P : constant Token := Number (X, Before);
      Q : constant Token := Number (Y, Before);
   begin
      if P.Stop < Q.Stop then
         pragma Assert (Y (P.Stop + 1) in '0' .. '9');
      elsif P.Stop > Q.Stop then
         pragma Assert (X (Q.Stop + 1) in '0' .. '9');
      end if;
      pragma Assert (P.Stop = Q.Stop);
      if P.Stop > Before then
         Equal_Slice (X, Y, Before + 1, P.Stop);
         Equal_Values (X (Before + 1 .. P.Stop), Y (Before + 1 .. P.Stop));
      end if;
   end Equal_Number;

   procedure Equal_Field (X, Y : String; Before : Natural)
   with
     Ghost,
     Pre  =>
       X'First = 1
       and then Y'First = 1
       and then X = Y
       and then X'Last in 0 .. Max_Input
       and then Y'Last = X'Last
       and then Before <= X'Last,
     Post => Read_Field (X, Before) = Read_Field (Y, Before)
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Read_Field);
      P : constant Token := Number (X, Before);
   begin
      Equal_Number (X, Y, Before);
      if P.Stop < X'Length and then X (P.Stop + 1) = ',' then
         Equal_Number (X, Y, P.Stop + 1);
      end if;
   end Equal_Field;

   procedure Read_Header_Image (Line : String; A, B : Span) is
      Ref : constant String := Image (A, B);
   begin
      pragma Assert (Hunk (Ref) = (True, A, B));
      pragma Assert (Ref'Length >= 7 and then Ref (1 .. 4) = "@@ -");
      Equal_Slice (Line, Ref, 1, 4);
      Equal_Field (Line, Ref, 4);
      declare
         F : constant Field := Read_Field (Ref, 4);
      begin
         pragma Assert (F.Valid and then F.Stop + 2 <= Ref'Last);
         Equal_Slice (Line, Ref, F.Stop + 1, F.Stop + 2);
         Equal_Field (Line, Ref, F.Stop + 2);
         declare
            G : constant Field := Read_Field (Ref, F.Stop + 2);
         begin
            pragma Assert (G.Valid and then G.Stop + 3 <= Ref'Last);
            Equal_Slice (Line, Ref, G.Stop + 1, G.Stop + 3);
            Valid_Fields (Line, A, B, F.Stop, G.Stop);
         end;
      end;
   end Read_Header_Image;
end Unified_Syntax;
