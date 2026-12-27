with Ada.Text_IO; use Ada.Text_IO;
with Solver_IO;
with SAT.Proofs;
with Ada.Containers.Vectors;
with Sexprs;      use Sexprs;
with SMT.Gates;   use SMT.Gates;
with SMT.IDL.Solver;
with SMT.EUF.Solver;

package body Constraints is
   package IDL renames SMT.IDL;
   package EUF renames SMT.EUF;
   package Ints is new Ada.Containers.Vectors (Positive, Integer);
   package Values is new Ada.Containers.Vectors (Positive, Long_Long_Integer);
   package Bounds is new Ada.Containers.Vectors (Positive, IDL.Atom, IDL."=");
   package Eqs is new Ada.Containers.Vectors (Positive, EUF.Atom, EUF."=");
   package Apps is new Ada.Containers.Vectors (Positive, EUF.Term, EUF."=");

   Mode                 : Logic;
   Booleans, Integers   : Positive := 1;
   Literals, Ends, Args : Ints.Vector;
   Inequalities         : Bounds.Vector;
   Equalities           : Eqs.Vector;
   Terms                : Apps.Vector;

   In_Model      : Boolean := False;
   Bits, Classes : Ints.Vector;
   Distances     : Values.Vector;

   function Querying return Boolean
   is (In_Model);
   procedure Invalidate is
   begin
      In_Model := False;
   end Invalidate;

   function Save return Mark
   is (Booleans,
       Integers,
       Literals.Last_Index,
       Ends.Last_Index,
       Inequalities.Last_Index,
       Equalities.Last_Index,
       Terms.Last_Index,
       Args.Last_Index);

   procedure Restore (M : Mark) is
      use Ada.Containers;
   begin
      Invalidate;
      Booleans := M.Booleans;
      Integers := M.Integers;
      Literals.Set_Length (Count_Type (M.Literals));
      Ends.Set_Length (Count_Type (M.Clauses));
      Inequalities.Set_Length (Count_Type (M.Inequalities));
      Equalities.Set_Length (Count_Type (M.Equalities));
      Terms.Set_Length (Count_Type (M.Terms));
      Args.Set_Length (Count_Type (M.Args));
   end Restore;

   procedure Add (Clause : SAT.Literal_Array) is
   begin
      if Literals.Last_Index > SAT.Max_Literals - Clause'Length
        or else Ends.Last_Index = SAT.Max_Clauses
      then
         raise Input_Error with "CNF capacity exceeded";
      end if;
      for L of Clause loop
         Literals.Append (L);
      end loop;
      Ends.Append (Literals.Last_Index);
   end Add;

   procedure Require (B : Bit) is
   begin
      Add ([B]);
   end Require;

   --  Reserve variable 1 for true. During construction propositional IDs
   --  grow upwards and atom IDs downwards. Renumber once before solving.
   function Atom_Count return Natural
   is (Inequalities.Last_Index + Equalities.Last_Index);
   function Atom (I : Positive) return Bit is
   begin
      if I > SAT.Max_Variables - Booleans then
         raise Input_Error with "too many atoms";
      end if;
      return SAT.Max_Variables - I + 1;
   end Atom;

   function Fresh return Bit is
   begin
      if Booleans >= SAT.Max_Variables - Atom_Count then
         raise Input_Error with "too many variables";
      end if;
      Booleans := Booleans + 1;
      return Booleans;
   end Fresh;

   function Read_Bit (B : Bit) return Bit
   is (if not In_Model then B elsif B < 0 then -Bits (-B) else Bits (B));

   function Gate (Op : Operator; A, B : Bit; C : Bit := 1) return Bit is
   begin
      if In_Model then
         return Truth (Value (Op, A = 1, B = 1, C = 1));
      end if;
      case Op is
         when Conjunction  =>
            if A = 1 then
               return B;
            elsif B = 1 or else A = B then
               return A;
            elsif A = -1 or else B = -1 or else A = -B then
               return -1;
            end if;

         when Disjunction  =>
            if A = -1 then
               return B;
            elsif B = -1 or else A = B then
               return A;
            elsif A = 1 or else B = 1 or else A = -B then
               return 1;
            end if;

         when Exclusive_Or =>
            if A = -1 then
               return B;
            elsif B = -1 then
               return A;
            elsif A = B then
               return -1;
            elsif A = -B then
               return 1;
            end if;

         when Conditional  =>
            if A = 1 then
               return B;
            elsif A = -1 then
               return C;
            end if;
      end case;
      declare
         Output : constant Bit := Fresh;
         D      : constant Definition := Encode (Op, A, B, C, Output);
         First  : Positive := 1;
      begin
         for I in 1 .. D.Count loop
            Add (D.Literals (First .. D.Ends (I)));
            First := D.Ends (I) + 1;
         end loop;
         return Output;
      end;
   end Gate;

   function New_Integer return Positive is
   begin
      if Integers = IDL.Max_Nodes then
         raise Input_Error with "too many integer variables";
      end if;
      Integers := Integers + 1;
      return Integers;
   end New_Integer;

   function Number (X, Y : Positive) return Long_Long_Integer
   is (Distances (X) - Distances (Y));

   function Difference (X, Y : Positive; K : Long_Long_Integer) return Bit is
   begin
      if X = Y then
         return Truth (K >= 0);
      elsif In_Model then
         return Truth (Number (X, Y) <= K);
      elsif K not in IDL.Weight then
         raise Input_Error with "difference bound outside signed 32-bit range";
      end if;
      --  A bound and its integer complement can share a SAT variable.
      declare
         A : constant IDL.Atom := (X, Y, K);
         I : Natural := Inequalities.Find_Index (A);
      begin
         if I /= 0 then
            return Atom (I);
         end if;
         I := Inequalities.Find_Index (IDL.Select_Edge (A, False));
         if I /= 0 then
            return -Atom (I);
         end if;
         Inequalities.Append (A);
         return Atom (Inequalities.Last_Index);
      end;
   end Difference;

   function Term_Count return Natural
   is (Terms.Last_Index);
   function Symbol_Of (I : Positive) return Natural
   is (Terms (I).Symbol);
   function Base (I : Positive) return Natural
   is (if I = 1 then 0 else Terms (I - 1).Last);
   function Argument_Of (I, Position : Positive) return Positive
   is (Args (Base (I) + Position));
   function Label (I : Positive) return Positive
   is (Classes (I));

   function New_Term (Symbol : Positive; Children : Arguments) return Positive
   is
   begin
      if Term_Count = SAT.Max_Variables
        or else Args.Last_Index > SAT.Max_Literals - Children'Length
      then
         raise Input_Error with "too many ground terms or arguments";
      end if;
      for X of Children loop
         Args.Append (X);
      end loop;
      Terms.Append (EUF.Term'(Symbol, Args.Last_Index));
      return Term_Count;
   end New_Term;

   --  Application symbols are declaration IDs. A separate high range is
   --  reserved for Boolean constants and fresh conditional result terms.
   function Anonymous return Positive
   is (New_Term (Positive'Last - Term_Count, []));

   function Application (Symbol : Positive; Args : Arguments) return Positive
   is
   begin
      for I in 1 .. Term_Count loop
         if Symbol_Of (I) = Symbol
           and then (for all J in Args'Range =>
                       (if In_Model
                        then Label (Argument_Of (I, J)) = Label (Args (J))
                        else Argument_Of (I, J) = Args (J)))
         then
            return I;
         end if;
      end loop;
      --  Unobserved tuples map to a default domain element. Term 2 is
      --  false, so this same convention also works for predicates.
      return (if In_Model then 2 else New_Term (Symbol, Args));
   end Application;

   function Equal (X, Y : Positive) return Bit is
   begin
      if X = Y then
         return 1;
      elsif In_Model then
         return Truth (Label (X) = Label (Y));
      end if;
      declare
         A : constant EUF.Atom := (Positive'Min (X, Y), Positive'Max (X, Y));
         I : constant Natural := Equalities.Find_Index (A);
      begin
         if I /= 0 then
            return Atom (I);
         end if;
         Equalities.Append (A);
         return Atom (Equalities.Last_Index);
      end;
   end Equal;

   function Pick (Cond : Bit; X, Y : Positive) return Positive is
   begin
      if Cond = 1 then
         return X;
      elsif Cond = -1 then
         return Y;
      end if;
      declare
         Result : constant Positive := Anonymous;
      begin
         Add ([-Cond, Equal (Result, X)]);
         Add ([Cond, Equal (Result, Y)]);
         return Result;
      end;
   end Pick;

   function Box (B : Bit) return Positive
   is (Pick (B, 1, 2));
   function Unbox (X : Positive) return Bit is
      B : constant Bit := Equal (X, 1);
   begin
      if not In_Model then
         Add ([B, Equal (X, 2)]);
      end if;
      return B;
   end Unbox;

   procedure Initialize (Mode : Logic) is
   begin
      Constraints.Mode := Mode;
      Require (1);
      if Mode = QF_UF then
         declare
            T : constant Positive := Anonymous;
            F : constant Positive := Anonymous;
         begin
            Require (-Equal (T, F));
         end;
      end if;
   end Initialize;

   function Check (Incremental, External : Boolean) return Answer is
      use type SAT.Verdict;
      Count    : constant Natural := Atom_Count;
      function Map (L : Bit) return Bit
      is ((if L > 0 then 1 else -1)
          * (if abs L <= Booleans
             then Count + abs L
             else SAT.Max_Variables + 1 - abs L));
      L        : constant SAT.Literal_Array :=
        [for I in 1 .. Literals.Last_Index => Map (Literals (I))];
      E        : constant SAT.End_Array :=
        [for I in 1 .. Ends.Last_Index => Ends (I)];
      Model    : SAT.Assignment (1 .. Count + Booleans);
      Result   : SAT.Verdict;
      Accepted : Boolean := True;
   begin
      Invalidate;
      case Mode is
         when QF_IDL =>
            declare
               A : constant IDL.Atom_Array :=
                 [for I in 1 .. Count => Inequalities (I)];
               V : IDL.Value_Array (1 .. Integers);
               procedure Write_Theory (File : File_Type) is
               begin
                  Put_Line (File, "idl" & Integers'Image);
                  for X of A loop
                     Put_Line
                       (File,
                        X.X'Image & " " & X.Y'Image & " " & X.Bound'Image);
                  end loop;
               end Write_Theory;
               procedure Validate
                 (Claim    : SAT.Verdict;
                  M        : SAT.Assignment;
                  Extended : SAT.Literal_Array;
                  Bounds   : SAT.End_Array;
                  Proof    : SAT.Proofs.Certificate;
                  OK       : out Boolean) is
               begin
                  IDL.Solver.Validate
                    (A, L, E, Claim, M, V, Extended, Bounds, Proof, OK);
               end Validate;
            begin
               if External then
                  Solver_IO.Run
                    (L,
                     E,
                     Result,
                     Model,
                     Accepted,
                     Write_Theory'Access,
                     Validate'Access);
                  if not Accepted then
                     return Unknown;
                  end if;
               else
                  IDL.Solver.Solve (A, L, E, Result, Model, V, Incremental);
               end if;
               Distances.Clear;
               if Result = SAT.Satisfiable then
                  for X of V loop
                     Distances.Append (X);
                  end loop;
               end if;
            end;

         when QF_UF  =>
            declare
               T : constant EUF.Term_Array :=
                 [for I in 1 .. Term_Count => Terms (I)];
               P : constant EUF.Argument_Array :=
                 [for I in 1 .. Args.Last_Index => Args (I)];
               A : constant EUF.Atom_Array :=
                 [for I in 1 .. Count => Equalities (I)];
               V : EUF.Partition (1 .. Term_Count);
               procedure Write_Theory (File : File_Type) is
               begin
                  Put_Line (File, "uf" & Term_Count'Image);
                  for I in T'Range loop
                     Put (File, T (I).Symbol'Image);
                     for J in EUF.Base (T, I) + 1 .. T (I).Last loop
                        Put (File, P (J)'Image);
                     end loop;
                     New_Line (File);
                  end loop;
                  for X of A loop
                     Put_Line (File, X.Left'Image & X.Right'Image);
                  end loop;
               end Write_Theory;
               procedure Validate
                 (Claim    : SAT.Verdict;
                  M        : SAT.Assignment;
                  Extended : SAT.Literal_Array;
                  Bounds   : SAT.End_Array;
                  Proof    : SAT.Proofs.Certificate;
                  OK       : out Boolean) is
               begin
                  EUF.Solver.Validate
                    (T, P, A, L, E, Claim, M, V, Extended, Bounds, Proof, OK);
               end Validate;
            begin
               if External then
                  Solver_IO.Run
                    (L,
                     E,
                     Result,
                     Model,
                     Accepted,
                     Write_Theory'Access,
                     Validate'Access);
                  if not Accepted then
                     return Unknown;
                  end if;
               else
                  EUF.Solver.Solve
                    (T, P, A, L, E, Result, Model, V, Incremental);
               end if;
               Classes.Clear;
               if Result = SAT.Satisfiable then
                  for X of V loop
                     Classes.Append (X);
                  end loop;
               end if;
            end;
      end case;
      Bits.Clear;
      In_Model := Result = SAT.Satisfiable;
      if In_Model then
         for I in 1 .. Booleans loop
            Bits.Append (Truth (Model (Count + I)));
         end loop;
      end if;
      return (if In_Model then Sat_Model else Refuted);
   end Check;
end Constraints;
