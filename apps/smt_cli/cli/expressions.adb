with Ore.Integers;
with Ada.Containers.Vectors;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Strings.Fixed;
with Ada.Text_IO;           use Ada.Text_IO;
with Constraints;           use Constraints;
with Sexprs;                use Sexprs;
with SMT.Gates;             use SMT.Gates;

package body Expressions is
   subtype Sort is Positive;
   Bool : constant Sort := 1;
   Int  : constant Sort := 2;
   Mode : Logic;

   --  The sort selects the representation. Bit is a signed SAT literal,
   --  X - Y + Offset is an integer expression, X alone is a ground term.
   type Value is record
      Kind   : Sort;
      B      : Bit := 1;
      X, Y   : Positive := 1;
      Offset : Long_Long_Integer := 0;
   end record;
   type Values is array (Positive range <>) of Value;
   function Logical (B : Bit) return Value
   is ((Kind => Bool, B => B, others => <>));
   function Integer_Term
     (X, Y : Positive; Offset : Long_Long_Integer := 0) return Value
   is ((Kind => Int, X => X, Y => Y, Offset => Offset, others => <>));
   function Ground (Kind : Sort; X : Positive) return Value
   is ((Kind => Kind, X => X, others => <>));

   procedure Expect (V : Value; Kind : Sort) is
   begin
      if V.Kind /= Kind then
         raise Input_Error with "sort mismatch";
      end if;
   end Expect;

   function Boolean_Of (V : Value) return Bit is
   begin
      Expect (V, Bool);
      return V.B;
   end Boolean_Of;

   type Binding is record
      Name : Unbounded_String;
      V    : Value;
   end record;
   package Bindings is new Ada.Containers.Vectors (Positive, Binding);
   package Sort_Lists is new Ada.Containers.Vectors (Positive, Sort);
   package Names is new Ada.Containers.Vectors (Positive, Unbounded_String);

   type Declaration is record
      Name          : Unbounded_String;
      Params        : Sort_Lists.Vector;
      Result        : Sort;
      Constant_Term : Value := Logical (1);
   end record;
   package Symbols is new Ada.Containers.Vectors (Positive, Declaration);

   type Scope is record
      Sorts, Symbols : Natural;
      Levels         : Positive;
      Context        : Mark;
   end record;
   package Scopes is new Ada.Containers.Vectors (Positive, Scope);

   Local : Bindings.Vector;
   Sorts : Names.Vector;
   Table : Symbols.Vector;
   Stack : Scopes.Vector;

   procedure Initialize (Mode : Logic) is
   begin
      Expressions.Mode := Mode;
      Constraints.Initialize (Mode);
      Sorts.Append (To_Unbounded_String ("Bool"));
      Sorts.Append (To_Unbounded_String ("Int"));
   end Initialize;

   procedure Push (Count : Natural) is
   begin
      Invalidate;
      --  Pushing N empty contexts takes one mark, even for a large N.
      if Count /= 0 then
         Stack.Append
           (Scope'(Sorts.Last_Index, Table.Last_Index, Count, Save));
      end if;
   end Push;

   procedure Pop (Count : Natural) is
      Remaining : Natural := Count;
   begin
      Invalidate;
      while Remaining > 0 loop
         if Stack.Is_Empty then
            raise Input_Error with "pop exceeds scope depth";
         end if;
         declare
            S : constant Scope := Stack.Last_Element;
         begin
            Restore (S.Context);
            Sorts.Set_Length (Ada.Containers.Count_Type (S.Sorts));
            Table.Set_Length (Ada.Containers.Count_Type (S.Symbols));
            if S.Levels > Remaining then
               Stack (Stack.Last_Index).Levels := S.Levels - Remaining;
               exit;
            end if;
            Remaining := Remaining - S.Levels;
            Stack.Delete_Last;
         end;
      end loop;
   end Pop;

   function Simple (Name : String) return Boolean is
      Symbols : constant String := "~!@$%^&*_-+=<>.?/";
   begin
      return
        Name'Length /= 0
        and then Name (Name'First) not in '0' .. '9'
        and then (for all C of Name =>
                    C in 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9'
                    or else (for some Other of Symbols => Other = C));
   end Simple;

   --  A quoted and a bare spelling of a simple name denote one symbol.
   function Spelling (N : Node) return String is
      S : constant String := Token (N);
   begin
      if S (1) = '|' and then Simple (S (2 .. S'Last - 1)) then
         return S (2 .. S'Last - 1);
      end if;
      return S;
   end Spelling;

   function Name_Of (N : Node) return String is
      Name : constant String := Spelling (N);
   begin
      if Name (Name'First) = '|' then
         return Name;
      end if;
      if not Simple (Name)
        or else Name
                in "true"
                 | "false"
                 | "and"
                 | "or"
                 | "=>"
                 | "xor"
                 | "ite"
                 | "not"
                 | "="
                 | "distinct"
                 | "let"
                 | "forall"
                 | "exists"
                 | "as"
                 | "!"
                 | "_"
                 | "match"
                 | "<"
                 | ">"
                 | "<="
                 | ">="
                 | "+"
                 | "-"
                 | "*"
      then
         raise Input_Error with "invalid or reserved name " & Name;
      end if;
      return Name;
   end Name_Of;

   function Sort_Of (N : Node) return Sort is
      Name : constant String := Spelling (N);
   begin
      for I in 1 .. Sorts.Last_Index loop
         if Sorts (I) = Name and then (I /= Int or else Mode = QF_IDL) then
            return I;
         end if;
      end loop;
      raise Input_Error with "unknown sort " & Name;
   end Sort_Of;

   procedure Declare_Sort (Name : Node) is
      S : constant String := Name_Of (Name);
   begin
      if Mode /= QF_UF then
         raise Input_Error with "uninterpreted sorts require QF_UF";
      end if;
      if (for some Old of Sorts => Old = S) then
         raise Input_Error with "duplicate sort " & S;
      end if;
      Invalidate;
      Sorts.Append (To_Unbounded_String (S));
   end Declare_Sort;

   procedure Declare_Symbol (Name : Node; Parameters : Nodes; Result : Node) is
      S : constant String := Name_Of (Name);
      D : Declaration;
   begin
      Invalidate;
      if (for some Old of Table => Old.Name = S) then
         raise Input_Error with "duplicate declaration " & S;
      end if;
      D.Name := To_Unbounded_String (S);
      D.Result := Sort_Of (Result);
      if Parameters'Length > 0 then
         if Mode /= QF_UF then
            raise Input_Error with "uninterpreted functions require QF_UF";
         end if;
         for P of Parameters loop
            D.Params.Append (Sort_Of (P));
         end loop;
      else
         D.Constant_Term :=
           (case D.Result is
              when Bool   => Logical (Fresh),
              when Int    => Integer_Term (New_Integer, 1),
              when others =>
                Ground (D.Result, Application (Table.Last_Index + 1, [])));
      end if;
      Table.Append (D);
   end Declare_Symbol;

   function Apply (Name : String; Args : Values) return Value is
   begin
      for I in reverse 1 .. Local.Last_Index loop
         if Local (I).Name = Name then
            if Args'Length /= 0 then
               raise Input_Error with "let binding is not a function";
            end if;
            return Local (I).V;
         end if;
      end loop;
      for I in 1 .. Table.Last_Index loop
         if Table (I).Name = Name then
            declare
               D : Declaration renames Table (I);
               A : Arguments (1 .. Args'Length);
               T : Positive;
            begin
               if Args'Length /= D.Params.Last_Index then
                  raise Input_Error with "wrong arity for " & Name;
               end if;
               if Args'Length = 0 then
                  return
                    (if D.Result = Bool
                     then Logical (Read_Bit (D.Constant_Term.B))
                     else D.Constant_Term);
               end if;
               for J in Args'Range loop
                  Expect (Args (J), D.Params (J));
                  A (J) :=
                    (if Args (J).Kind = Bool
                     then Box (Args (J).B)
                     else Args (J).X);
               end loop;
               T := Application (I, A);
               return
                 (if D.Result = Bool
                  then Logical (Unbox (T))
                  else Ground (D.Result, T));
            end;
         end if;
      end loop;
      raise Input_Error with "unknown symbol or unsupported operator " & Name;
   end Apply;

   function Negate (A : Value) return Value is
   begin
      Expect (A, Int);
      return Integer_Term (A.Y, A.X, -A.Offset);
   end Negate;

   function Sum (A, B : Value) return Value is
      K : constant Long_Long_Integer := A.Offset + B.Offset;
   begin
      Expect (A, Int);
      Expect (B, Int);
      if A.X = A.Y then
         return Integer_Term (B.X, B.Y, K);
      elsif B.X = B.Y then
         return Integer_Term (A.X, A.Y, K);
      elsif A.X = B.Y then
         return Integer_Term (B.X, A.Y, K);
      elsif B.X = A.Y then
         return Integer_Term (A.X, B.Y, K);
      else
         raise Input_Error with "expected an integer difference";
      end if;
   end Sum;

   function Le (A, B : Value; Strict : Boolean := False) return Bit is
      D : constant Value := Sum (A, Negate (B));
   begin
      return Difference (D.X, D.Y, (if Strict then -1 else 0) - D.Offset);
   end Le;

   function Same (A, B : Value) return Bit is
   begin
      Expect (A, B.Kind);
      case A.Kind is
         when Bool   =>
            return -Gate (Exclusive_Or, A.B, B.B);

         when Int    =>
            return Gate (Conjunction, Le (A, B), Le (B, A));

         when others =>
            return Equal (A.X, B.X);
      end case;
   end Same;

   function Choose (Test : Bit; A, B : Value) return Value is
   begin
      Expect (A, B.Kind);
      if A.Kind = Bool then
         return Logical (Gate (Conditional, Test, A.B, B.B));
      elsif Test = 1 then
         return A;
      elsif Test = -1 then
         return B;
      elsif A.Kind /= Int then
         return Ground (A.Kind, Pick (Test, A.X, B.X));
      end if;
      declare
         Z : constant Value := Integer_Term (New_Integer, 1);
      begin
         Require (Gate (Disjunction, -Test, Same (Z, A)));
         Require (Gate (Disjunction, Test, Same (Z, B)));
         return Z;
      end;
   end Choose;

   function Eval (N : Node) return Value;

   function Eval_Let (Definitions : Nodes; Body_Term : Node) return Value is
      Added  : Bindings.Vector;
      Result : Value;
   begin
      if Definitions'Length = 0 then
         raise Input_Error with "empty let";
      end if;
      for D of Definitions loop
         declare
            Pair : constant Nodes := Items (D);
         begin
            if Pair'Length /= 2 then
               raise Input_Error with "invalid let binding";
            end if;
            declare
               Name : constant String := Name_Of (Pair (1));
            begin
               if (for some Old of Added => Old.Name = Name) then
                  raise Input_Error with "duplicate let binding";
               end if;
               Added.Append
                 (Binding'(To_Unbounded_String (Name), Eval (Pair (2))));
            end;
         end;
      end loop;
      --  All right hand sides see the same outer environment.
      Local.Append (Added);
      Result := Eval (Body_Term);
      Local.Delete_Last (Added.Length);
      return Result;
   end Eval_Let;

   function Operation (Op : String; Args : Values) return Value is
      N : constant Natural := Args'Length;
      B : Bit;
   begin
      if Op = "not" and then N = 1 then
         return Logical (-Boolean_Of (Args (1)));
      elsif Op = "ite" and then N = 3 then
         return Choose (Boolean_Of (Args (1)), Args (2), Args (3));
      elsif Op in "and" | "or" | "xor" and then N >= 2 then
         B := Truth (Op = "and");
         for V of Args loop
            B :=
              Gate
                ((if Op = "and"
                  then Conjunction
                  elsif Op = "or"
                  then Disjunction
                  else Exclusive_Or),
                 B,
                 Boolean_Of (V));
         end loop;
         return Logical (B);
      elsif Op = "=>" and then N >= 2 then
         B := Boolean_Of (Args (N));
         for I in reverse 1 .. N - 1 loop
            B := Gate (Disjunction, -Boolean_Of (Args (I)), B);
         end loop;
         return Logical (B);
      elsif Op = "distinct" and then N >= 2 then
         B := 1;
         for I in 1 .. N loop
            for J in 1 .. I - 1 loop
               B := Gate (Conjunction, B, -Same (Args (I), Args (J)));
            end loop;
         end loop;
         return Logical (B);
      elsif Op in "=" | "<" | "<=" | ">" | ">=" and then N >= 2 then
         B := 1;
         for I in 2 .. N loop
            declare
               X : Value renames Args (I - 1);
               Y : Value renames Args (I);
               C : constant Bit :=
                 (if Op = "="
                  then Same (X, Y)
                  elsif Op in "<" | "<="
                  then Le (X, Y, Op = "<")
                  else Le (Y, X, Op = ">"));
            begin
               B := Gate (Conjunction, B, C);
            end;
         end loop;
         return Logical (B);
      elsif (Op = "+" and then N >= 2) or (Op = "-" and then N >= 1) then
         if Op = "-" and N = 1 then
            return Negate (Args (1));
         end if;
         declare
            R : Value := Args (1);
         begin
            Expect (R, Int);
            for I in 2 .. N loop
               R :=
                 Sum (R, (if Op = "+" then Args (I) else Negate (Args (I))));
            end loop;
            return R;
         end;
      else
         return Apply (Op, Args);
      end if;
   end Operation;

   function Eval (N : Node) return Value is
   begin
      if not Is_List (N) then
         declare
            S : constant String := Spelling (N);
         begin
            if S = "true" then
               return Logical (1);
            elsif S = "false" then
               return Logical (-1);
            elsif (for all C of S => C in '0' .. '9') then
               if Mode /= QF_IDL then
                  raise Input_Error with "numeral requires QF_IDL";
               end if;
               if S'Length > 1 and S (1) = '0' then
                  raise Input_Error with "leading zero in numeral";
               end if;
               declare
                  use type Ore.Integers.Read_Status;
                  Parsed : constant Ore.Integers.Read_Result :=
                    Ore.Integers.Read (S);
               begin
                  if Parsed.Status /= Ore.Integers.Ok then
                     raise Input_Error
                       with "numeric or representation limit exceeded";
                  end if;
                  return Integer_Term (1, 1, Parsed.Value);
               end;
            end if;
            return Apply (S, []);
         end;
      end if;
      declare
         A : constant Nodes := Items (N);
      begin
         if A'Length = 0 then
            raise Input_Error with "empty term";
         end if;
         declare
            Op   : constant String := Spelling (A (1));
            Args : Values (1 .. A'Length - 1);
         begin
            if Op = "let" and then A'Length = 3 then
               return Eval_Let (Items (A (2)), A (3));
            end if;
            if Args'Length = 0 then
               raise Input_Error with "empty application";
            end if;
            for I in Args'Range loop
               Args (I) := Eval (A (I + 1));
            end loop;
            return Operation (Op, Args);
         end;
      end;
   end Eval;

   procedure Assert_Term (Term : Node) is
   begin
      Invalidate;
      Require (Boolean_Of (Eval (Term)));
   end Assert_Term;

   function Decimal (I : Long_Long_Integer) return String
   is (Ada.Strings.Fixed.Trim (I'Image, Ada.Strings.Left));

   function Domain_Value (Kind : Sort; X : Positive) return String
   is (if Kind = Bool
       then (if Label (X) = Label (1) then "true" else "false")
       else
         "(as @v"
         & Decimal (Long_Long_Integer (Label (X)))
         & " "
         & To_String (Sorts (Kind))
         & ")");

   function Show (V : Value) return String is
   begin
      case V.Kind is
         when Bool   =>
            return (if V.B = 1 then "true" else "false");

         when Int    =>
            declare
               I : constant Long_Long_Integer := Number (V.X, V.Y) + V.Offset;
            begin
               if I < 0 then
                  return "(- " & I'Image (2 .. I'Image'Last) & ")";
               end if;
               return Decimal (I);
            end;

         when others =>
            return Domain_Value (V.Kind, V.X);
      end case;
   end Show;

   procedure Get_Values (Terms : Nodes) is
      Out_Text : Unbounded_String;
   begin
      if Terms'Length = 0 then
         raise Input_Error with "empty value query";
      end if;
      for T of Terms loop
         if Length (Out_Text) /= 0 then
            Append (Out_Text, ' ');
         end if;
         Append (Out_Text, "(" & Image (T) & " " & Show (Eval (T)) & ")");
      end loop;
      Put_Line ("(" & To_String (Out_Text) & ")");
   end Get_Values;

   procedure Get_Model is
   begin
      Put_Line ("(");
      for I in 1 .. Table.Last_Index loop
         declare
            D    : Declaration renames Table (I);
            Rows : Natural := 0;
            function Parameter (J : Positive) return String
            is ("p" & Decimal (Long_Long_Integer (J)));
         begin
            Put ("  (define-fun " & To_String (D.Name) & " (");
            for J in 1 .. D.Params.Last_Index loop
               if J > 1 then
                  Put (' ');
               end if;
               Put
                 ("("
                  & Parameter (J)
                  & " "
                  & To_String (Sorts (D.Params (J)))
                  & ")");
            end loop;
            Put (") " & To_String (Sorts (D.Result)) & " ");
            if D.Params.Is_Empty then
               Put (Show (Apply (To_String (D.Name), [])));
            else
               for T in 1 .. Term_Count loop
                  if Symbol_Of (T) = I then
                     Put ("(ite ");
                     if D.Params.Last_Index > 1 then
                        Put ("(and ");
                     end if;
                     for J in 1 .. D.Params.Last_Index loop
                        if J > 1 then
                           Put (' ');
                        end if;
                        Put
                          ("(= "
                           & Parameter (J)
                           & " "
                           & Domain_Value (D.Params (J), Argument_Of (T, J))
                           & ")");
                     end loop;
                     if D.Params.Last_Index > 1 then
                        Put (")");
                     end if;
                     Put (" " & Domain_Value (D.Result, T) & " ");
                     Rows := Rows + 1;
                  end if;
               end loop;
               Put (Domain_Value (D.Result, 2));
               for J in 1 .. Rows loop
                  Put (')');
               end loop;
            end if;
            Put_Line (")");
         end;
      end loop;
      Put_Line (")");
   end Get_Model;
end Expressions;
