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

   procedure Put (Output : in out String; Offset : Natural; Part : String)
   with
     Pre  =>
       Offset <= Output'Length and then Part'Length <= Output'Length - Offset,
     Post =>
       (Static =>
          Slice (Output, Offset, Part'Length) = Part
          and then (for all K in Output'Range =>
                      (if K - Output'First < Offset
                         or else K - Output'First >= Offset + Part'Length
                       then Output (K) = Output'Old (K))))
   is
   begin
      if Part'Length > 0 then
         Output
           (Output'First
            + Offset
            .. Output'First + (Offset + Part'Length - 1)) :=
           Part;
      end if;
   end Put;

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
            if Needle'Length <= Chunk'Length - A.Consumed then
               pragma
                 Assert
                   (Slice (Chunk, A.Consumed, Needle'Length)
                      = Slice (Whole, P.Consumed, Needle'Length));
            end if;
            pragma
              Assert
                (Hit (Chunk, Needle, A.Consumed)
                   = Hit (Whole, Needle, P.Consumed));
            pragma
              Assert
                (Slice (Chunk, A.Consumed, 1) = Slice (Whole, P.Consumed, 1));
            pragma
              Assert (Part = Piece (Whole, Needle, Replacement, P.Consumed));
            pragma Assert (Slice (Emitted, A.Written, Part'Length) = Part);
            pragma
              Assert
                (Slice (Combined, P.Written, Part'Length)
                   = Slice (Emitted, A.Written, Part'Length));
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
         end;
      end if;
   end Unique;
end Fast_Strings.Rewriting;
