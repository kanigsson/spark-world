with Ada.Numerics.Big_Numbers.Big_Integers;
with SAT;

package SMT.IDL
  with SPARK_Mode, Always_Terminates
is
   Max_Nodes : constant := 2**20;
   Magnitude : constant := 2**31;
   subtype Weight is Long_Long_Integer range -Magnitude .. Magnitude - 1;

   --  Atom I denotes X - Y <= Bound. A false Boolean selects its
   --  integer negation, Y - X <= -Bound - 1.
   type Atom is record
      X, Y  : Positive;
      Bound : Weight;
   end record;
   type Atom_Array is array (Positive range <>) of Atom;
   type Value_Array is array (Positive range <>) of Long_Long_Integer;
   type Path is array (Positive range <>) of Positive;

   function Select_Edge (A : Atom; Truth : Boolean) return Atom
   is (if Truth then A else (A.Y, A.X, -A.Bound - 1));

   function Valid (Nodes : Natural; Atoms : Atom_Array) return Boolean
   is (Nodes <= Max_Nodes
       and then Atoms'First = 1
       and then Atoms'Last in 0 .. SAT.Max_Variables
       and then (for all A of Atoms => A.X <= Nodes and A.Y <= Nodes));

   function Covers (Atoms : Atom_Array; Mask : SAT.Assignment) return Boolean
   is (Mask'First = 1 and then Mask'Last >= Atoms'Last);

   function Realizes
     (Atoms : Atom_Array; Fixed, Model : SAT.Assignment; Values : Value_Array)
      return Boolean
   is (for all I in Atoms'Range =>
         (if Fixed (I)
          then
            (Values (Atoms (I).X) - Values (Atoms (I).Y) <= Atoms (I).Bound)
            = Model (I)))
   with
     Pre =>
       Values'First = 1
       and then Values'Last >= 0
       and then Valid (Values'Last, Atoms)
       and then Covers (Atoms, Fixed)
       and then Covers (Atoms, Model)
       and then (for all V of Values => V in -2**52 .. 2**52);

   function Walk
     (Atoms : Atom_Array; Model : SAT.Assignment; Edges : Path) return Boolean
   is (Edges'First = 1
       and then Edges'Last in 1 .. Max_Nodes
       and then (for all E of Edges => E in Atoms'Range)
       and then (for all J in 2 .. Edges'Last =>
                   Select_Edge (Atoms (Edges (J - 1)), Model (Edges (J - 1))).Y
                   = Select_Edge (Atoms (Edges (J)), Model (Edges (J))).X))
   with Pre => Atoms'First = 1 and then Covers (Atoms, Model);

   function Sum
     (Atoms : Atom_Array; Model : SAT.Assignment; Edges : Path; K : Natural)
      return Long_Long_Integer
   with
     Ghost,
     Pre                =>
       Atoms'First = 1
       and then Covers (Atoms, Model)
       and then Walk (Atoms, Model, Edges)
       and then K <= Edges'Last,
     Post               =>
       Sum'Result
       in -(Long_Long_Integer (K) * Magnitude)
        .. Long_Long_Integer (K) * Magnitude,
     Subprogram_Variant => (Decreases => K);

   function Sum
     (Atoms : Atom_Array; Model : SAT.Assignment; Edges : Path; K : Natural)
      return Long_Long_Integer
   is (if K = 0
       then 0
       else
         Sum (Atoms, Model, Edges, K - 1)
         + Select_Edge (Atoms (Edges (K)), Model (Edges (K))).Bound);

   function Negative_Cycle
     (Atoms : Atom_Array; Fixed, Model : SAT.Assignment; Edges : Path)
      return Boolean
   with
     Pre  =>
       Atoms'First = 1
       and then Covers (Atoms, Fixed)
       and then Covers (Atoms, Model),
     Post =>
       Negative_Cycle'Result
       = (Walk (Atoms, Model, Edges)
          and then (for all E of Edges => Fixed (E))
          and then Select_Edge (Atoms (Edges (1)), Model (Edges (1))).X
                   = Select_Edge
                       (Atoms (Edges (Edges'Last)), Model (Edges (Edges'Last)))
                       .Y
          and then Sum (Atoms, Model, Edges, Edges'Last) < 0);

   package Big renames Ada.Numerics.Big_Numbers.Big_Integers;
   package Conversion is new Big.Signed_Conversions (Long_Long_Integer);
   use type Big.Valid_Big_Integer;
   type Integers is array (Positive range <>) of Big.Valid_Big_Integer
   with Ghost;

   function Realizes
     (Atoms : Atom_Array; Fixed, Model : SAT.Assignment; Candidate : Integers)
      return Boolean
   is (for all I in Atoms'Range =>
         (if Fixed (I)
          then
            (Candidate (Atoms (I).X) - Candidate (Atoms (I).Y)
             <= Conversion.To_Big_Integer (Atoms (I).Bound))
            = Model (I)))
   with
     Ghost,
     Pre =>
       Candidate'First = 1
       and then Candidate'Last >= 0
       and then Valid (Candidate'Last, Atoms)
       and then Covers (Atoms, Fixed)
       and then Covers (Atoms, Model);

   procedure Refute
     (Atoms        : Atom_Array;
      Fixed, Model : SAT.Assignment;
      Edges        : Path;
      Candidate    : Integers)
   with
     Ghost,
     Pre  =>
       Candidate'First = 1
       and then Candidate'Last >= 0
       and then Valid (Candidate'Last, Atoms)
       and then Covers (Atoms, Fixed)
       and then Covers (Atoms, Model)
       and then Negative_Cycle (Atoms, Fixed, Model, Edges),
     Post => not Realizes (Atoms, Fixed, Model, Candidate);
end SMT.IDL;
