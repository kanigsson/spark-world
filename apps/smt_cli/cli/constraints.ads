with SAT;
with SMT.Gates;
with SMT.EUF;

--  Lower Boolean expressions and typed atoms into a single SAT problem.
--  In query mode the same operations read the last model instead.

package Constraints is
   type Logic is (QF_IDL, QF_UF);
   procedure Initialize (Mode : Logic);
   type Answer is (Sat_Model, Refuted, Unknown);
   function Check (Incremental, External : Boolean) return Answer;
   function Querying return Boolean;
   procedure Invalidate;

   type Mark is private;
   function Save return Mark;
   procedure Restore (M : Mark);

   subtype Bit is SAT.Literal;
   function Truth (B : Boolean) return Bit
   is (if B then 1 else -1);
   function Fresh return Bit;
   procedure Require (B : Bit);
   function Gate
     (Op : SMT.Gates.Operator; A, B : Bit; C : Bit := 1) return Bit;
   function Read_Bit (B : Bit) return Bit;

   function New_Integer return Positive;
   function Difference (X, Y : Positive; K : Long_Long_Integer) return Bit;
   function Number (X, Y : Positive) return Long_Long_Integer;

   subtype Arguments is SMT.EUF.Argument_Array;
   function Application (Symbol : Positive; Args : Arguments) return Positive;
   function Equal (X, Y : Positive) return Bit;
   function Pick (Cond : Bit; X, Y : Positive) return Positive;
   function Box (B : Bit) return Positive;
   function Unbox (X : Positive) return Bit;

   --  Rows of the finite function tables used to print models.
   function Term_Count return Natural;
   function Symbol_Of (I : Positive) return Natural;
   function Argument_Of (I, Position : Positive) return Positive;
   function Label (I : Positive) return Positive;
private
   type Mark is record
      Booleans,
      Integers,
      Literals,
      Clauses,
      Inequalities,
      Equalities,
      Terms,
      Args : Natural;
   end record;
end Constraints;
