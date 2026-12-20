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
     (Input, Needle, Replacement, Output : String;
      A, B                               : Cursor;
      Final                              : Boolean := True) return Boolean
   is (if A.Consumed >= B.Consumed
       then A = B
       elsif not Final and then Needle'Length > Input'Length - A.Consumed
       then False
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
                         B,
                         Final))))
   with
     Ghost              => Static,
     Pre                =>
       Needle'Length > 0
       and then Within (A, Input, Output)
       and then Within (B, Input, Output),
     Subprogram_Variant => (Increases => A.Consumed);

   --  A short output buffer leaves the first piece that did not fit
   --  entirely unconsumed. An empty replacement deletes each match.
   --  For streaming, retain the unconsumed suffix before the next
   --  chunk. Set Final on the last chunk to flush short literal tails.
   procedure Replace_All
     (Input, Needle, Replacement : String;
      Output                     : in out String;
      Stop                       : out Cursor;
      Final                      : Boolean := True)
   with
     Pre  => Needle'Length > 0,
     Post =>
       (Static =>
          Within (Stop, Input, Output)
          and then Trace
                     (Input, Needle, Replacement, Output, Origin, Stop, Final)
          and then (Stop.Consumed = Input'Length
                    or else (not Final
                             and then Input'Length - Stop.Consumed
                                      < Needle'Length)
                    or else Piece
                              (Input,
                               Needle,
                               Replacement,
                               Stop.Consumed)'Length
                            > Output'Length - Stop.Written)
          and then (for all K in Output'Range =>
                      (if K - Output'First >= Stop.Written
                       then Output (K) = Output'Old (K))));

   --  Embed a chunk at Base in the complete input and output. If the
   --  remainder from Base + B is a one-shot trace, then the combined
   --  output starting at Base + A is also a one-shot trace.
   function Shift (Base, P : Cursor) return Cursor
   is ((Base.Consumed + P.Consumed, Base.Written + P.Written))
   with
     Ghost => Static,
     Pre   =>
       P.Consumed <= Natural'Last - Base.Consumed
       and then P.Written <= Natural'Last - Base.Written;

   procedure Compose
     (Chunk, Needle, Replacement, Emitted, Whole, Combined : String;
      Base, A, B, Finish                                   : Cursor;
      Final                                                : Boolean)
   with
     Ghost              => Static,
     Pre                =>
       Needle'Length > 0
       and then Within (Base, Whole, Combined)
       and then Within (Finish, Whole, Combined)
       and then Within (A, Chunk, Emitted)
       and then Within (B, Chunk, Emitted)
       and then A.Consumed <= B.Consumed
       and then A.Written <= B.Written
       and then Chunk'Length <= Whole'Length - Base.Consumed
       and then (if Final then Chunk'Length = Whole'Length - Base.Consumed)
       and then B.Written <= Combined'Length - Base.Written
       and then Shift (Base, B).Consumed <= Finish.Consumed
       and then Shift (Base, B).Written <= Finish.Written
       and then Slice (Whole, Base.Consumed, Chunk'Length) = Chunk
       and then Slice (Combined, Base.Written, B.Written)
                = Slice (Emitted, 0, B.Written)
       and then Trace (Chunk, Needle, Replacement, Emitted, A, B, Final)
       and then Trace
                  (Whole,
                   Needle,
                   Replacement,
                   Combined,
                   Shift (Base, B),
                   Finish),
     Post               =>
       Trace (Whole, Needle, Replacement, Combined, Shift (Base, A), Finish),
     Subprogram_Variant => (Increases => A.Consumed);

   --  Completed traces are unique. Apply after Compose to compare
   --  collected chunks with a single call on the complete input.
   procedure Unique
     (Input, Needle, Replacement, Left, Right : String; A, B, C : Cursor)
   with
     Ghost              => Static,
     Pre                =>
       Needle'Length > 0
       and then Within (A, Input, Left)
       and then Within (A, Input, Right)
       and then Within (B, Input, Left)
       and then Within (C, Input, Right)
       and then B.Consumed = C.Consumed
       and then Trace (Input, Needle, Replacement, Left, A, B)
       and then Trace (Input, Needle, Replacement, Right, A, C),
     Post               =>
       B = C
       and then A.Written <= B.Written
       and then Slice (Left, A.Written, B.Written - A.Written)
                = Slice (Right, A.Written, C.Written - A.Written),
     Subprogram_Variant => (Increases => A.Consumed);
end Fast_Strings.Rewriting;
