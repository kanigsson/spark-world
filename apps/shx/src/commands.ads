with Editing; use Editing;

package Commands
  with SPARK_Mode, Always_Terminates
is
   type Action is
     (Insert,
      Append,
      Cut,
      Change,
      Substitute,
      Type_Char,
      Erase_Left,
      Erase_Right,
      Paste_Before,
      Paste_After,
      Open_Above,
      Open_Below,
      New_Line);
   type Splice is record
      From, Stop   : Position;
      --  Indentation copied from the current line for o, O and Enter.
      Indent_From  : Position := 1;
      Indent_Count : Length := 0;
   end record;
   function Plan
     (B : Text; N : Length; S : Selection; Op : Action; Linewise : Boolean)
      return Splice
   with
     Pre  => Last (S) <= N + 1,
     Post =>
       Plan'Result.From <= Plan'Result.Stop
       and then Plan'Result.Stop <= N + 1
       and then Plan'Result.Indent_From + Plan'Result.Indent_Count <= N + 1
       and then (if Op in Cut | Change | Substitute
                 then
                   Plan'Result.From = First (S)
                   and Plan'Result.Stop = Integer'Min (Last (S), N) + 1)
       and then (if Op
                    not in Cut | Change | Substitute | Erase_Left | Erase_Right
                 then Plan'Result.From = Plan'Result.Stop);

   --  Selection after a successful edit. A line break added before a
   --  linewise paste into an unterminated file stays outside the selection.
   function After
     (Op : Action; From : Position; Size : Length; Add_Break : Boolean)
      return Selection
   with
     Pre  =>
       From + Size <= Max + 1
       and (if Op = Open_Above then Size > 0)
       and (if Add_Break then Size >= 2 and Op = Paste_After),
     Post =>
       First (After'Result) >= From
       and then Last (After'Result) <= From + Size
       and then (if Op in Paste_After | Paste_Before | Substitute and Size > 0
                 then
                   After'Result
                   = (From + Boolean'Pos (Add_Break), From + Size - 1)
                 elsif Op = Open_Above
                 then After'Result = (others => From + Size - 1)
                 else After'Result = (others => From + Size));

   --  Literal, wrapping search. Return zero on a miss.
   function Find
     (B        : Text;
      N        : Length;
      From     : Position;
      Pattern  : Wide_Wide_String;
      Backward : Boolean) return Natural
   with
     Pre  => From <= N + 1 and Pattern'Length in 1 .. Max,
     Post =>
       Find'Result = 0
       or else (Find'Result + Pattern'Length - 1 <= N
                and then B (Find'Result .. Find'Result + Pattern'Length - 1)
                         = Pattern);
end Commands;
