with Regpat_Syntax; use Regpat_Syntax;
with Pattern_Bytes; use Pattern_Bytes;

package Regpat_Quoting
  with SPARK_Mode, Pure, Always_Terminates
is
   subtype Wide is Long_Long_Integer;

   function Length (S : String; N : Natural) return Wide
   with
     Ghost              => Static,
     Pre                => N <= S'Length,
     Post               => Length'Result in Wide (N) .. 2 * Wide (N),
     Subprogram_Variant => (Decreases => N);

   function Correct (Source, Result : String) return Boolean
   with Ghost => Static;

   --  Quoting adds source escapes while compilation adds an opcode to
   --  control characters. The two lengths are generally different.
   function Footprint (S : String; N : Natural) return Wide
   is (if N = 0
       then 0
       else
         Footprint (S, N - 1) + Wide (Cost ((Literal, Byte (S, N - 1), Once))))
   with
     Ghost              => Static,
     Pre                => N <= S'Length,
     Post               => Footprint'Result in Wide (N) .. 2 * Wide (N),
     Subprogram_Variant => (Decreases => N);

   function Spells (S, Q : String; I : Positive) return Boolean
   is (declare
         C : constant Cursor := Prefix (Q, False, I - 1);
         H : constant Instruction := (Literal, Byte (S, I - 1), Once);
       begin
         not C.Error
         and then C.Offset < Q'Length
         and then Scan (Q, False, C).Item.Head = H
         and then Prefix (Q, False, I).Used = C.Used + Cost (H))
   with
     Ghost    => Static,
     Pre      => I <= S'Length,
     Annotate => (GNATprove, Hide_Info, "Expression_Function_Body");

   function Literal_Sequence (S, Q : String) return Boolean
   is (declare
         C : constant Cursor := Prefix (Q, False, Q'Length);
       begin
         Complete (C)
         and then C.Steps = S'Length
         and then C.Count = 0
         and then C.Peak = 0
         and then not C.Alternation
         and then C = Prefix (Q, False, S'Length)
         and then (for all I in 1 .. S'Length => Spells (S, Q, I)))
   with Ghost => Static;

   procedure Read_Literal (S, Q : String; I : Positive)
   with
     Ghost => Static,
     Pre   => I <= S'Length and then Spells (S, Q, I),
     Post  =>
       (declare
          C : constant Cursor := Prefix (Q, False, I - 1);
          H : constant Instruction := (Literal, Byte (S, I - 1), Once);
        begin
          not C.Error
          and then C.Offset < Q'Length
          and then Scan (Q, False, C).Item.Head = H
          and then Prefix (Q, False, I).Used = C.Used + Cost (H));

   procedure Lemma_Read (S, Q : String)
   with
     Ghost => Static,
     Pre   => Correct (S, Q) and then (for all C of S => C /= ASCII.NUL),
     Post  =>
       (if Footprint (S, S'Length) <= Max_Code
        then Literal_Sequence (S, Q)
        else not Legal (Q, False));

   function Measure (S : String) return Wide
   with Post => (Static => Measure'Result = Length (S, S'Length));

   function Escape (S : String; Size : Natural) return String
   with
     Pre  => (Static => Wide (Size) = Length (S, S'Length)),
     Post =>
       (Static =>
          Escape'Result'First = 1
          and then Escape'Result'Last = Size
          and then Correct (S, Escape'Result));
end Regpat_Quoting;
