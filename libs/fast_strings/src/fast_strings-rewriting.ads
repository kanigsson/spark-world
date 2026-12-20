--  Literal, left-to-right, non-overlapping replacement on byte strings.

package Fast_Strings.Rewriting
  with Pure, SPARK_Mode, Always_Terminates
is
   type Cursor is record
      Consumed, Written : Natural;
   end record;
   Origin : constant Cursor := (0, 0);

   function Slice (S : String; Offset, Size : Natural) return String
   is (if Size = 0
       then ""
       else S (S'First + Offset .. S'First + (Offset + Size - 1)))
   with
     Pre  => Offset <= S'Length and then Size <= S'Length - Offset,
     Post => Slice'Result'Length = Size;

   function Hit (Input, Needle : String; Offset : Natural) return Boolean
   is (Needle'Length <= Input'Length - Offset
       and then Slice (Input, Offset, Needle'Length) = Needle)
   with Pre => Offset <= Input'Length;

   function Take (Input, Needle : String; Offset : Natural) return Positive
   is (if Hit (Input, Needle, Offset) then Needle'Length else 1)
   with
     Pre  => Offset < Input'Length and then Needle'Length > 0,
     Post => Take'Result <= Input'Length - Offset;

   function Piece
     (Input, Needle, Replacement : String; Offset : Natural) return String
   is (if Hit (Input, Needle, Offset)
       then Replacement
       else Slice (Input, Offset, 1))
   with Pre => Offset < Input'Length and then Needle'Length > 0;

   function Within (P : Cursor; Input, Output : String) return Boolean
   is (P.Consumed <= Input'Length and then P.Written <= Output'Length);

   --  Each step consumes the whole needle on a hit and one byte on a miss.
   function Trace
     (Input, Needle, Replacement, Output : String; A, B : Cursor)
      return Boolean
   is (if A.Consumed >= B.Consumed
       then A = B
       else
         (declare
            N    : constant Positive := Take (Input, Needle, A.Consumed);
            Part : constant String :=
              Piece (Input, Needle, Replacement, A.Consumed);
          begin
            (A.Written <= B.Written
             and then Part'Length <= B.Written - A.Written
             and then Slice (Output, A.Written, Part'Length) = Part
             and then Trace
                        (Input,
                         Needle,
                         Replacement,
                         Output,
                         (A.Consumed + N, A.Written + Part'Length),
                         B))))
   with
     Ghost              => Static,
     Pre                =>
       Needle'Length > 0
       and then Within (A, Input, Output)
       and then Within (B, Input, Output),
     Subprogram_Variant => (Increases => A.Consumed);

   --  A short output buffer leaves the first piece that did not fit
   --  entirely unconsumed. An empty replacement deletes each match.
   procedure Replace_All
     (Input, Needle, Replacement : String;
      Output                     : in out String;
      Stop                       : out Cursor)
   with
     Pre  => Needle'Length > 0,
     Post =>
       (Static =>
          Within (Stop, Input, Output)
          and then Trace (Input, Needle, Replacement, Output, Origin, Stop)
          and then (Stop.Consumed = Input'Length
                    or else Piece
                              (Input,
                               Needle,
                               Replacement,
                               Stop.Consumed)'Length
                            > Output'Length - Stop.Written)
          and then (for all K in Output'Range =>
                      (if K - Output'First >= Stop.Written
                       then Output (K) = Output'Old (K))));
end Fast_Strings.Rewriting;
