with Text_Lines;
with Unified_Syntax; use Unified_Syntax;

--  Operational grammar for one file. A transition consumes patch bytes or
--  source bytes and emits at most one contiguous slice. File names are data.

package Unified_Rules
  with SPARK_Mode, Pure, Always_Terminates
is
   subtype Total is Natural range 0 .. 2 * Max_Input;
   type Cursor is record
      Source, Patch           : Offset := 0;
      Old_Lines, New_Lines    : Total := 0;
      Gap, Old_Left, New_Left : Offset := 0;
      Sealed                  : Boolean :=
        False; -- last emitted line had no LF
   end record;
   Start : constant Cursor := (others => <>);

   function Fits (S : Cursor; A, P : Natural) return Boolean
   is (S.Source <= A
       and then S.Patch <= P
       and then S.Old_Lines <= S.Source
       and then S.New_Lines <= S.Source + S.Patch);

   type Action is (Reject, Finish, Consume, Copy_Source, Copy_Patch);
   type Transition is record
      Kind        : Action;
      After       : Cursor;
      First, Last : Natural;
   end record;
   function Width (T : Transition) return Natural
   is (if T.First in 1 .. T.Last then T.Last - T.First + 1 else 0);

   function Supported (Old, Patch : String; S : Cursor) return Boolean
   is (Old'First = 1
       and then Patch'First = 1
       and then Old'Length <= Max_Input
       and then Patch'Length <= Max_Input
       and then Fits (S, Old'Length, Patch'Length));

   function Bad (S : Cursor) return Transition
   is ((Reject, S, 1, 0));
   function End_Of_Line (Text : String; Before : Natural) return Natural
   renames Text_Lines.Next_End;
   function File_Headers (Patch : String; S : Cursor) return Transition
   is (declare
         E : constant Natural := End_Of_Line (Patch, 0);
       begin
         (if not Starts (Patch, 0, "--- ")
            or else E <= 5
            or else Patch (E) /= ASCII.LF
            or else not Starts (Patch, E, "+++ ")
          then Bad (S)
          else
            (declare
               F : constant Natural := End_Of_Line (Patch, E);
             begin
               (if F <= E + 5
                  or else Patch (F) /= ASCII.LF
                  or else F = Patch'Last
                then Bad (S)
                else (Consume, (S with delta Patch => F), 1, 0)))))
   with Pre => Patch'First = 1 and then Patch'Length in 1 .. Max_Input;

   function Gap_Line (Old : String; S : Cursor) return Transition
   is (if S.Source = Old'Length
       then (if S.Gap = 0 then (Finish, S, 1, 0) else Bad (S))
       elsif S.Sealed
       then Bad (S)
       else
         (declare
            E : constant Natural := End_Of_Line (Old, S.Source);
          begin
            (Copy_Source,
             (S
              with delta
                Source    => E,
                Old_Lines => S.Old_Lines + 1,
                New_Lines => S.New_Lines + 1,
                Gap       => (if S.Gap > 0 then S.Gap - 1 else 0),
                Sealed    => Old (E) /= ASCII.LF),
             S.Source + 1,
             E)))
   with
     Pre =>
       Old'First = 1
       and then Old'Length <= Max_Input
       and then Fits (S, Old'Length, Max_Input);

   function Range_Header (H : Header; E : Offset; S : Cursor) return Transition
   is (if not H.Valid
         or else H.Old_File.Before < S.Old_Lines
         or else H.New_File.Before < S.New_Lines
         or else H.Old_File.Before - S.Old_Lines
                 /= H.New_File.Before - S.New_Lines
       then Bad (S)
       else
         (Consume,
          (S
           with delta
             Patch    => E,
             Gap      => H.Old_File.Before - S.Old_Lines,
             Old_Left => H.Old_File.Count,
             New_Left => H.New_File.Count),
          1,
          0));

   function Data_Line
     (Old, Patch : String; S : Cursor; E : Offset) return Transition
   is (declare
         Tag    : constant Character := Patch (S.Patch + 1);
         In_Old : constant Boolean := Tag in ' ' | '-';
         In_New : constant Boolean := Tag in ' ' | '+';
         Marked : constant Boolean := Starts (Patch, E, Marker);
         First  : constant Positive := S.Patch + 2;
         Last   : constant Natural := (if Marked then E - 1 else E);
         F      : constant Natural :=
           (if In_Old and then S.Source < Old'Length
            then End_Of_Line (Old, S.Source)
            else S.Source);
       begin
         (if (not In_Old and not In_New)
            or else (In_Old and S.Old_Left = 0)
            or else (In_New and (S.New_Left = 0 or S.Sealed))
            or else First > Last
            or else (In_Old
                     and then Old (S.Source + 1 .. F) /= Patch (First .. Last))
          then Bad (S)
          else
            (declare
               N : constant Cursor :=
                 (S
                  with delta
                    Source    => F,
                    Patch     => (if Marked then E + Marker'Length else E),
                    Old_Lines => S.Old_Lines + Boolean'Pos (In_Old),
                    New_Lines => S.New_Lines + Boolean'Pos (In_New),
                    Old_Left  => S.Old_Left - Boolean'Pos (In_Old),
                    New_Left  => S.New_Left - Boolean'Pos (In_New),
                    Sealed    => (if In_New then Marked else S.Sealed));
             begin
               (if In_New
                then (Copy_Patch, N, First, Last)
                else (Consume, N, 1, 0)))))
   with
     Pre =>
       Supported (Old, Patch, S) and then E in S.Patch + 1 .. Patch'Length;

   function Based (S : String) return String
   with
     Pre  => S'Length <= Max_Input,
     Post => Based'Result'First = 1 and then Based'Result = S;

   function Step (Old, Patch : String; S : Cursor) return Transition
   is (if S.Patch = 0 and then Patch'Length > 0
       then File_Headers (Patch, S)
       elsif S.Gap > 0
         or else (S.Patch = Patch'Length and S.Old_Left = 0 and S.New_Left = 0)
       then Gap_Line (Old, S)
       elsif S.Patch = Patch'Length
       then Bad (S)
       else
         (declare
            E : constant Natural := End_Of_Line (Patch, S.Patch);
          begin
            (if Patch (E) /= ASCII.LF
             then Bad (S)
             elsif S.Old_Left = 0 and S.New_Left = 0
             then
               Range_Header (Hunk (Based (Patch (S.Patch + 1 .. E - 1))), E, S)
             else Data_Line (Old, Patch, S, E))))
   with
     Annotate => (GNATprove, Hide_Info, "Expression_Function_Body"),
     Pre      =>
       Old'First = 1
       and then Patch'First = 1
       and then Old'Length <= Max_Input
       and then Patch'Length <= Max_Input
       and then Fits (S, Old'Length, Patch'Length),
     Post     =>
       (if Step'Result.Kind in Consume .. Copy_Patch
        then
          Fits (Step'Result.After, Old'Length, Patch'Length)
          and then Step'Result.After.Source >= S.Source
          and then Step'Result.After.Patch >= S.Patch
          and then Step'Result.After.Source + Step'Result.After.Patch
                   > S.Source + S.Patch
          and then Width (Step'Result)
                   <= Step'Result.After.Source
                      + Step'Result.After.Patch
                      - S.Source
                      - S.Patch
          and then (case Step'Result.Kind is
                      when Copy_Source =>
                        Step'Result.First in 1 .. Step'Result.Last
                        and then Step'Result.Last <= Old'Length,
                      when Copy_Patch  =>
                        Step'Result.First in 1 .. Step'Result.Last
                        and then Step'Result.Last <= Patch'Length,
                      when others      => Width (Step'Result) = 0));
end Unified_Rules;
