package body Text_Merges
  with SPARK_Mode
is
   function Advance
     (Prior : Output_State; Base, Left, Right : String) return Output_State
   is
      Kind   : constant Resolution := Resolve (Base, Left, Right);
      N      : Natural;
      At_BOL : Boolean;
   begin
      case Kind is
         when Both | Take_Left =>
            N := Left'Length;
            At_BOL :=
              (if N = 0 then Prior.At_BOL else not Incomplete_Line (Left));

         when Take_Right       =>
            N := Right'Length;
            At_BOL :=
              (if N = 0 then Prior.At_BOL else not Incomplete_Line (Right));

         when Conflict         =>
            N :=
              Left_Marker'Length
              + Base_Marker'Length
              + Separator'Length
              + Right_Marker'Length
              + Base'Length
              + Left'Length
              + Right'Length
              + Boolean'Pos (not Prior.At_BOL)
              + Boolean'Pos (Incomplete_Line (Base))
              + Boolean'Pos (Incomplete_Line (Left))
              + Boolean'Pos (Incomplete_Line (Right));
            At_BOL := True;
      end case;
      return
        (Prior.Bytes + N, At_BOL, Prior.Conflicted or else Kind = Conflict);
   end Advance;

   function Measure (Base, Left, Right : String; P : Path) return Layout is
      pragma Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Step);
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Fragment);
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Decision);
      Sizes : Layout (P'Range) := [others => Empty];
   begin
      for I in 1 .. P'Last loop
         Sizes (I) :=
           Step (Base, Left, Right, P (I - 1), P (I), Sizes (I - 1));
         pragma Loop_Invariant (Sizes (0) = Empty);
         pragma
           Loop_Invariant
             (Sizes (I).Conflicted
                = (for some J in 1 .. I =>
                     Decision (Base, Left, Right, P (J - 1), P (J))
                     = Conflict));
         pragma
           Loop_Invariant
             (for all J in 1 .. I => Sizes (J).Bytes <= Sizes (I).Bytes);
         pragma
           Loop_Invariant
             (for all J in 0 .. I => Sizes (J).Bytes <= Budget (P (J), J));
         pragma
           Loop_Invariant
             (for all J in 1 .. I =>
                Sizes (J)
                = Step (Base, Left, Right, P (J - 1), P (J), Sizes (J - 1)));
      end loop;
      return Sizes;
   end Measure;

   procedure Put_Fragment
     (Output : in out String; Before, Last : Natural; Bytes : String)
   with
     Pre  =>
       Output'First = 1
       and then Output'Last < Natural'Last
       and then Before <= Last
       and then Last <= Output'Last
       and then Last - Before = Bytes'Length,
     Post =>
       Output (Before + 1 .. Last) = Bytes
       and then Output (Output'First .. Before)
                = Output'Old (Output'First .. Before)
   is
   begin
      Output (Before + 1 .. Last) := Bytes;
   end Put_Fragment;

   procedure Render
     (Base, Left, Right : String;
      P                 : Path;
      Sizes             : Layout;
      Output            : out String)
   is
      pragma Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Step);
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Fragment);
   begin
      Output := [others => ' '];
      for I in 1 .. P'Last loop
         Put_Fragment
           (Output,
            Sizes (I - 1).Bytes,
            Sizes (I).Bytes,
            Fragment
              (Base, Left, Right, P (I - 1), P (I), Sizes (I - 1).At_BOL));
         pragma
           Loop_Invariant
             (Prefix_Rendered
                (Base,
                 Left,
                 Right,
                 P,
                 Sizes,
                 I,
                 Output (Output'First .. Sizes (I).Bytes)));
      end loop;
   end Render;
   procedure Lemma_Choice (Base, Left, Right, Bytes : String; At_BOL : Boolean)
   with
     Ghost,
     Pre  =>
       Base'Length <= Line_Alignments.Max_Bytes
       and then Left'Length <= Line_Alignments.Max_Bytes
       and then Right'Length <= Line_Alignments.Max_Bytes
       and then Bytes = Image (Base, Left, Right, At_BOL),
     Post =>
       (if Left = Base then Bytes = Right)
       and then (if Right = Base or else Left = Right then Bytes = Left)
   is
   begin
      if Left = Right then
         for Offset in 0 .. Left'Length - 1 loop
            pragma
              Assert
                (Bytes (Bytes'First + Offset) = Left (Left'First + Offset));
            pragma
              Assert
                (Left (Left'First + Offset) = Right (Right'First + Offset));
            pragma
              Loop_Invariant
                (for all J in 0 .. Offset =>
                   Bytes (Bytes'First + J) = Right (Right'First + J));
         end loop;
      end if;
   end Lemma_Choice;

   procedure Last_Fragment
     (Base, Left, Right : String;
      P                 : Path;
      Sizes             : Layout;
      I                 : Positive;
      Prefix            : String)
   with
     Ghost,
     Pre  =>
       Supported (Base)
       and then Supported (Left)
       and then Supported (Right)
       and then Covers (P, (Base'Length, Left'Length, Right'Length))
       and then Sized (Base, Left, Right, P, Sizes)
       and then I <= P'Last
       and then Prefix'First = 1
       and then Prefix'Last = Sizes (I).Bytes
       and then Prefix_Rendered (Base, Left, Right, P, Sizes, I, Prefix),
     Post =>
       Prefix (Sizes (I - 1).Bytes + 1 .. Prefix'Last)
       = Fragment (Base, Left, Right, P (I - 1), P (I), Sizes (I - 1).At_BOL)
   is
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Fragment);
   begin
      null;
   end Last_Fragment;

   procedure Lemma_Region
     (Base, Left, Right : String;
      P                 : Path;
      Sizes             : Layout;
      Output            : String;
      I                 : Positive)
   is
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Image);
      K : Natural := P'Last;
   begin
      while K > I loop
         pragma Loop_Invariant (K in I .. P'Last);
         pragma
           Loop_Invariant
             (Prefix_Rendered
                (Base,
                 Left,
                 Right,
                 P,
                 Sizes,
                 K,
                 Output (Output'First .. Sizes (K).Bytes)));
         pragma Loop_Variant (Decreases => K);
         K := K - 1;
      end loop;
      declare
         B     : constant String := Slice (Base, P (I - 1).B, P (I).B);
         L     : constant String := Slice (Left, P (I - 1).L, P (I).L);
         R     : constant String := Slice (Right, P (I - 1).R, P (I).R);
         Bytes : constant String :=
           Output (Sizes (I - 1).Bytes + 1 .. Sizes (I).Bytes);
      begin
         Last_Fragment
           (Base,
            Left,
            Right,
            P,
            Sizes,
            I,
            Output (Output'First .. Sizes (I).Bytes));
         pragma
           Assert
             (Bytes
                = Fragment
                    (Base,
                     Left,
                     Right,
                     P (I - 1),
                     P (I),
                     Sizes (I - 1).At_BOL));
         Lemma_Choice (B, L, R, Bytes, Sizes (I - 1).At_BOL);
      end;
   end Lemma_Region;

   function Finish
     (Base, Left, Right : String; P : Path; Sizes : Layout) return Merge_Result
   is
   begin
      return Result : Merge_Result (Sizes (P'Last).Bytes) do
         Render (Base, Left, Right, P, Sizes, Result.Bytes);
         Result.Conflicted := Sizes (P'Last).Conflicted;
      end return;
   end Finish;
end Text_Merges;
