with Ada.Text_IO;
with SAT; use SAT;
with SAT.Proofs;

--  Untrusted process and text adapter. No fallback on failure.

package Solver_IO is
   procedure Run
     (L            : Literal_Array;
      E            : End_Array;
      Claim        : out Verdict;
      Model        : out Assignment;
      Accepted     : out Boolean;
      Write_Theory : access procedure (File : Ada.Text_IO.File_Type) := null;
      Validate     :
        access procedure
          (Result   : Verdict;
           M        : Assignment;
           Extended : Literal_Array;
           Bounds   : End_Array;
           Proof    : Proofs.Certificate;
           OK       : out Boolean) := null);
end Solver_IO;
