package body Text_Templates
  with SPARK_Mode
is
   --  Appending a piece preserves the earlier steps, even though the
   --  proof of those steps refers to the old output buffer.
   procedure Extend
     (Form          : String;
      Values        : Arguments;
      Before, After : String;
      A, B, C       : Cursor)
   with
     Ghost              => Static,
     Pre                =>
       Before'First = After'First
       and then Before'Last = After'Last
       and then Within (A, Form, Before)
       and then Within (B, Form, Before)
       and then Within (C, Form, After)
       and then B.Consumed <= C.Consumed
       and then B.Written <= C.Written
       and then (for all K in Before'Range =>
                   (if K - Before'First < B.Written
                    then Before (K) = After (K)))
       and then Renders (Form, Values, Before, A, B)
       and then Renders (Form, Values, After, B, C),
     Post               => Renders (Form, Values, After, A, C),
     Subprogram_Variant => (Increases => A.Consumed)
   is
   begin
      if A.Consumed < B.Consumed then
         declare
            Part : constant String := Expand (Form, Values, A.Consumed);
            Next : constant Cursor :=
              (A.Consumed + Scan (Form, A.Consumed).Length,
               A.Written + Part'Length);
         begin
            pragma Assert (Slice (Before, A.Written, Part'Length) = Part);
            pragma
              Assert
                (Slice (Before, A.Written, Part'Length)
                   = Slice (After, A.Written, Part'Length));
            pragma Assert (Slice (After, A.Written, Part'Length) = Part);
            Extend (Form, Values, Before, After, Next, B, C);
         end;
      end if;
   end Extend;

   procedure Format
     (Form   : String;
      Values : Arguments;
      Output : in out String;
      Stop   : out Cursor;
      Result : out Status)
   is
      T : Token;
   begin
      Stop := Origin;
      loop
         pragma Loop_Variant (Increases => Stop.Consumed);
         pragma Loop_Invariant (Within (Stop, Form, Output));
         pragma
           Loop_Invariant
             (Static => Renders (Form, Values, Output, Origin, Stop));
         pragma
           Loop_Invariant
             (Static =>
                (for all K in Output'Range =>
                   (if K - Output'First >= Stop.Written
                    then Output (K) = Output'Loop_Entry (K))));
         Result := Ok;
         exit when Stop.Consumed = Form'Length;
         T := Scan (Form, Stop.Consumed);
         if T.Length = 0 then
            Result := Bad_Syntax;
            exit;
         elsif T.Index > Values'Length then
            Result := Missing_Argument;
            exit;
         end if;
         declare
            Part  : constant String :=
              (if T.Index = 0
               then Slice (Form, Stop.Consumed, 1)
               else Values (Values'First + (T.Index - 1)).Value);
            Old   : constant Cursor := Stop
            with Ghost => Static;
            Saved : constant String := Output
            with Ghost => Static;
         begin
            if Part'Length > Output'Length - Stop.Written then
               Result := No_Space;
               exit;
            end if;
            Put (Output, Stop.Written, Part);
            Stop := (Stop.Consumed + T.Length, Stop.Written + Part'Length);
            pragma
              Assert (Static => Renders (Form, Values, Output, Stop, Stop));
            pragma
              Assert
                (Static => Slice (Output, Old.Written, Part'Length) = Part);
            pragma
              Assert (Static => Renders (Form, Values, Output, Old, Stop));
            Extend (Form, Values, Saved, Output, Origin, Old, Stop);
         end;
      end loop;
   end Format;

end Text_Templates;
