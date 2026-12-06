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
       and then Output (1 .. Before) = Output'Old (1 .. Before)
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
                 Output (1 .. Sizes (I).Bytes)));
      end loop;
   end Render;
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
