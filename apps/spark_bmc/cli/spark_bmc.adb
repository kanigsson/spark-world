with Solver_IO;
with SAT.Proofs;
with Ada.Exceptions;
with Ada.Command_Line; use Ada.Command_Line;
with Ada.Text_IO;      use Ada.Text_IO;
with BMC;              use BMC;
with SAT;

procedure Spark_BMC with SPARK_Mode => Off is
   Usage    : constant String :=
     "usage: spark-bmc [--external] BOUND [FILE.aag|-]";
   External : constant Boolean :=
     Argument_Count > 0 and then Argument (1) = "--external";
   First    : constant Positive := (if External then 2 else 1);
   Invalid  : exception;
   File     : File_Type;
   Bound    : Natural;

   procedure Require (Condition : Boolean; Message : String) is
   begin
      if not Condition then
         raise Invalid with Message;
      end if;
   end Require;

   function Decimal (Text : String) return Natural is
      Value : Natural := 0;
   begin
      Require (Text'Length > 0, "missing integer");
      for C of Text loop
         Require (C in '0' .. '9', "expected decimal integer");
         Value := Value * 10 + (Character'Pos (C) - Character'Pos ('0'));
      end loop;
      return Value;
   exception
      when Constraint_Error =>
         raise Invalid with "integer too large";
   end Decimal;

   type Numbers is array (Positive range <>) of Natural;
   function Read (Header : Boolean := False) return Numbers is
      Line   : constant String := Get_Line;
      Values : Numbers (1 .. 9);
      Count  : Natural := 0;
      P      : Positive := Line'First;
      First  : Positive;
   begin
      if Header then
         Require
           (Line'Length >= 4 and then Line (1 .. 4) = "aag ",
            "expected ASCII AIGER header");
         P := 5;
      end if;
      while P <= Line'Last loop
         if Line (P) in ' ' | ASCII.HT | ASCII.CR then
            P := P + 1;
         else
            First := P;
            while P <= Line'Last and then Line (P) in '0' .. '9' loop
               P := P + 1;
            end loop;
            Require (Count < Values'Last, "too many fields");
            Count := Count + 1;
            Values (Count) := Decimal (Line (First .. P - 1));
         end if;
      end loop;
      return Values (1 .. Count);
   end Read;

   procedure Run (S : Circuit) is
      Found : Boolean;
      Depth : Natural;
      Trace : SAT.Assignment (1 .. Length (S, Bound));
   begin
      if External then
         for D in 0 .. Bound loop
            declare
               N        : constant Cells := Length (S, D);
               L        : SAT.Literal_Array (1 .. 7 * N + 1);
               E        : SAT.End_Array (1 .. 3 * N + 1);
               Claim    : SAT.Verdict;
               Accepted : Boolean;
               procedure Verify
                 (Result   : SAT.Verdict;
                  M        : SAT.Assignment;
                  Extended : SAT.Literal_Array;
                  Bounds   : SAT.End_Array;
                  Proof    : SAT.Proofs.Certificate;
                  OK       : out Boolean) is
               begin
                  Validate (S, D, Result, M, Proof, OK);
               end Verify;
            begin
               Query (S, D, L, E);
               Solver_IO.Run
                 (L,
                  E,
                  Claim,
                  Trace (1 .. N),
                  Accepted,
                  Validate => Verify'Access);
               if not Accepted then
                  Put_Line ("unknown at" & D'Image);
                  Set_Exit_Status (Failure);
                  return;
               end if;
               Found := SAT."=" (Claim, SAT.Satisfiable);
               Depth := D;
               exit when Found;
            end;
         end loop;
      else
         Check (S, Bound, Found, Depth, Trace);
      end if;
      if not Found then
         Put_Line ("safe through" & Bound'Image);
         return;
      end if;
      Put_Line ("unsafe at" & Depth'Image);
      for D in 0 .. Depth loop
         Put ("frame" & D'Image);
         for K in Input .. Latch loop
            Put (if K = Input then " inputs=" else " latches=");
            for I in S.Nodes'Range loop
               if S.Nodes (I).What = K then
                  Put (if Trace (D * (S.Last + 1) + 1 + I) then '1' else '0');
               end if;
            end loop;
         end loop;
         New_Line;
      end loop;
   end Run;

   procedure Load is
      H : constant Numbers := Read (Header => True);
      function Field (I : Positive) return Natural
      is (if I in H'Range then H (I) else 0);
   begin
      Require
        (H'Length >= 5
         and then H (1) in Size
         and then H (2) <= H (1)
         and then H (3) <= H (1) - H (2)
         and then H (5) = H (1) - H (2) - H (3),
         "expected dense AIGER numbering within capacity");
      Require
        (((H (4) = 1 and Field (6) = 0) or (H (4) = 0 and Field (6) = 1))
         and then (for all I in 7 .. H'Last => H (I) = 0),
         "expected one output or bad property and no constraints, justice or fairness");
      declare
         S          : Circuit (H (1));
         Last_Latch : constant Natural := H (2) + H (3);
         procedure Definition (I : Positive; V : Numbers) is
         begin
            Require
              (V'Length >= 1 and then V (1) = 2 * I,
               "expected sequential node IDs");
            if I <= H (2) then
               Require (V'Length = 1, "invalid input");
               S.Nodes (I) := (What => Input);
            elsif I <= Last_Latch then
               Require
                 (V'Length in 2 .. 3
                  and then V (2) in Signal
                  and then (V'Length = 2 or else V (3) in 0 | 1 | V (1)),
                  "invalid latch");
               S.Nodes (I) :=
                 (Latch,
                  V (2),
                  (if V'Length = 2 or else V (3) = 0
                   then Zero
                   elsif V (3) = 1
                   then One
                   else Unknown));
            else
               Require
                 (V'Length = 3
                  and then V (2) in Signal
                  and then V (3) in Signal,
                  "invalid AND");
               S.Nodes (I) := (Gate, V (2), V (3));
            end if;
         end Definition;
      begin
         Require (Fits (S, Bound), "unrolling exceeds cell limit");
         for I in 1 .. Last_Latch loop
            Definition (I, Read);
         end loop;
         declare
            V : constant Numbers := Read;
         begin
            Require
              (V'Length = 1 and then V (1) in Signal, "invalid property");
            S.Bad := V (1);
         end;
         for I in Last_Latch + 1 .. S.Last loop
            Definition (I, Read);
         end loop;
         Require (Valid (S), "undefined reference or non-topological gate");
         Run (S);
      end;
   end Load;
begin
   if Argument_Count = 1 and then Argument (1) = "--help" then
      Put_Line (Usage);
      return;
   end if;
   Require (Argument_Count in First .. First + 1, Usage);
   Bound := Decimal (Argument (First));
   if Argument_Count = First + 1 and then Argument (First + 1) /= "-" then
      Open (File, In_File, Argument (First + 1));
      Set_Input (File);
   end if;
   Load;
exception
   when Storage_Error =>
      Put_Line (Standard_Error, "spark-bmc: insufficient memory or stack");
      Set_Exit_Status (Failure);
   when E : Invalid | End_Error | Name_Error | Use_Error =>
      Put_Line
        (Standard_Error, "spark-bmc: " & Ada.Exceptions.Exception_Message (E));
      Set_Exit_Status (Failure);
end Spark_BMC;
