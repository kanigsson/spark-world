package body Fast_Strings.Rewriting
  with SPARK_Mode
is
   --  Appending a piece preserves the earlier steps, even though the
   --  proof of those steps refers to the old output buffer.
   procedure Extend
     (Input, Needle, Replacement, Before, After : String;
      A, B, C                                   : Cursor;
      Final                                     : Boolean)
   with
     Ghost              => Static,
     Pre                =>
       Needle'Length > 0
       and then Before'First = After'First
       and then Before'Last = After'Last
       and then Within (A, Input, Before)
       and then Within (B, Input, Before)
       and then Within (C, Input, After)
       and then B.Consumed <= C.Consumed
       and then B.Written <= C.Written
       and then (for all K in Before'Range =>
                   (if K - Before'First < B.Written
                    then Before (K) = After (K)))
       and then Trace (Input, Needle, Replacement, Before, A, B, Final)
       and then Trace (Input, Needle, Replacement, After, B, C, Final),
     Post               =>
       Trace (Input, Needle, Replacement, After, A, C, Final),
     Subprogram_Variant => (Increases => A.Consumed)
   is
   begin
      if A.Consumed < B.Consumed then
         declare
            Part : constant String :=
              Piece (Input, Needle, Replacement, A.Consumed);
            Next : constant Cursor :=
              (A.Consumed + Take (Input, Needle, A.Consumed),
               A.Written + Part'Length);
         begin
            pragma Assert (Slice (Before, A.Written, Part'Length) = Part);
            pragma
              Assert
                (Slice (Before, A.Written, Part'Length)
                   = Slice (After, A.Written, Part'Length));
            pragma Assert (Slice (After, A.Written, Part'Length) = Part);
            Extend
              (Input, Needle, Replacement, Before, After, Next, B, C, Final);
         end;
      end if;
   end Extend;

   procedure Replace_All
     (Input, Needle, Replacement : String;
      Output                     : in out String;
      Stop                       : out Cursor;
      Final                      : Boolean := True) is
   begin
      Stop := Origin;
      while Stop.Consumed < Input'Length
        and then (Final or else Needle'Length <= Input'Length - Stop.Consumed)
      loop
         pragma Loop_Variant (Increases => Stop.Consumed);
         pragma Loop_Invariant (Within (Stop, Input, Output));
         pragma
           Loop_Invariant
             (Static =>
                Trace
                  (Input, Needle, Replacement, Output, Origin, Stop, Final));
         pragma
           Loop_Invariant
             (Static =>
                (for all K in Output'Range =>
                   (if K - Output'First >= Stop.Written
                    then Output (K) = Output'Loop_Entry (K))));
         declare
            Part  : constant String :=
              Piece (Input, Needle, Replacement, Stop.Consumed);
            Old   : constant Cursor := Stop
            with Ghost => Static;
            Saved : constant String := Output
            with Ghost => Static;
         begin
            exit when Part'Length > Output'Length - Stop.Written;
            Put (Output, Stop.Written, Part);
            Stop :=
              (Stop.Consumed + Take (Input, Needle, Stop.Consumed),
               Stop.Written + Part'Length);
            pragma
              Assert
                (Static =>
                   Trace
                     (Input, Needle, Replacement, Output, Stop, Stop, Final));
            pragma
              Assert
                (Static => Slice (Output, Old.Written, Part'Length) = Part);
            pragma
              Assert
                (Static =>
                   Trace
                     (Input, Needle, Replacement, Output, Old, Stop, Final));
            Extend
              (Input,
               Needle,
               Replacement,
               Saved,
               Output,
               Origin,
               Old,
               Stop,
               Final);
         end;
      end loop;
   end Replace_All;

   procedure Prepend
     (Input, Needle, Replacement, Output : String; A, B, C : Cursor)
   with
     Ghost => Static,
     Pre   =>
       Needle'Length > 0
       and then Within (A, Input, Output)
       and then Within (B, Input, Output)
       and then Within (C, Input, Output)
       and then A.Consumed < C.Consumed
       and then B.Written <= C.Written
       and then B.Consumed = A.Consumed + Take (Input, Needle, A.Consumed)
       and then B.Written >= A.Written
       and then Slice (Output, A.Written, B.Written - A.Written)
                = Piece (Input, Needle, Replacement, A.Consumed)
       and then Trace (Input, Needle, Replacement, Output, B, C),
     Post  => Trace (Input, Needle, Replacement, Output, A, C)
   is
   begin
      null;
   end Prepend;

   --  Equal windows have equal subranges even when the two buffers
   --  start at unrelated indices.
   procedure Subrange
     (Small, Large : String; Base, Length, Offset, Size : Natural)
   with
     Ghost => Static,
     Pre   =>
       Base <= Large'Length
       and then Length <= Large'Length - Base
       and then Length <= Small'Length
       and then Offset <= Length
       and then Size <= Length - Offset
       and then Slice (Large, Base, Length) = Slice (Small, 0, Length),
     Post  => Slice (Large, Base + Offset, Size) = Slice (Small, Offset, Size)
   is
   begin
      null;
   end Subrange;

   procedure Same_Match (X, Y, Needle : String; I, J : Natural)
   with
     Ghost => Static,
     Pre   =>
       I <= X'Length
       and then J <= Y'Length
       and then (Needle'Length <= X'Length - I)
                = (Needle'Length <= Y'Length - J)
       and then (if Needle'Length <= X'Length - I
                 then
                   Slice (X, I, Needle'Length) = Slice (Y, J, Needle'Length)),
     Post  => Hit (X, Needle, I) = Hit (Y, Needle, J)
   is
   begin
      null;
   end Same_Match;

   procedure Compose
     (Chunk, Needle, Replacement, Emitted, Whole, Combined : String;
      Base, A, B, Finish                                   : Cursor;
      Final                                                : Boolean)
   is
      P : constant Cursor := Shift (Base, A);
   begin
      if A.Consumed < B.Consumed then
         declare
            Part : constant String :=
              Piece (Chunk, Needle, Replacement, A.Consumed);
            Next : constant Cursor :=
              (A.Consumed + Take (Chunk, Needle, A.Consumed),
               A.Written + Part'Length);
         begin
            pragma Assert (Next.Consumed <= B.Consumed);
            pragma Assert (P.Consumed < Whole'Length);
            pragma Assert (Slice (Chunk, 0, Chunk'Length) = Chunk);
            if Needle'Length <= Chunk'Length - A.Consumed then
               Subrange
                 (Chunk,
                  Whole,
                  Base.Consumed,
                  Chunk'Length,
                  A.Consumed,
                  Needle'Length);
            end if;
            Same_Match (Chunk, Whole, Needle, A.Consumed, P.Consumed);
            Subrange
              (Chunk, Whole, Base.Consumed, Chunk'Length, A.Consumed, 1);
            pragma
              Assert (Part = Piece (Whole, Needle, Replacement, P.Consumed));
            pragma Assert (Slice (Emitted, A.Written, Part'Length) = Part);
            Subrange
              (Emitted,
               Combined,
               Base.Written,
               B.Written,
               A.Written,
               Part'Length);
            pragma Assert (Slice (Combined, P.Written, Part'Length) = Part);
            pragma
              Assert
                (Slice (Combined, P.Written, Part'Length)
                   = Piece (Whole, Needle, Replacement, P.Consumed));
            pragma
              Assert (Shift (Base, Next).Written - P.Written = Part'Length);
            Compose
              (Chunk,
               Needle,
               Replacement,
               Emitted,
               Whole,
               Combined,
               Base,
               Next,
               B,
               Finish,
               Final);
            Prepend
              (Whole,
               Needle,
               Replacement,
               Combined,
               P,
               Shift (Base, Next),
               Finish);
         end;
      end if;
   end Compose;

   procedure Equal_Parts (Left, Right : String; First, Cut, Last : Natural)
   with
     Ghost => Static,
     Pre   =>
       First <= Cut
       and then Cut <= Last
       and then Last <= Left'Length
       and then Last <= Right'Length
       and then Slice (Left, First, Cut - First)
                = Slice (Right, First, Cut - First)
       and then Slice (Left, Cut, Last - Cut) = Slice (Right, Cut, Last - Cut),
     Post  =>
       Slice (Left, First, Last - First) = Slice (Right, First, Last - First)
   is
   begin
      null;
   end Equal_Parts;

   procedure Unique
     (Input, Needle, Replacement, Left, Right : String; A, B, C : Cursor) is
   begin
      if A.Consumed < B.Consumed then
         declare
            Part : constant String :=
              Piece (Input, Needle, Replacement, A.Consumed);
            Next : constant Cursor :=
              (A.Consumed + Take (Input, Needle, A.Consumed),
               A.Written + Part'Length);
         begin
            pragma
              Assert
                (Slice (Left, A.Written, Part'Length)
                   = Slice (Right, A.Written, Part'Length));
            Unique (Input, Needle, Replacement, Left, Right, Next, B, C);
            Equal_Parts (Left, Right, A.Written, Next.Written, B.Written);
         end;
      end if;
   end Unique;
end Fast_Strings.Rewriting;
