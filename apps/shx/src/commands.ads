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
      Erase_Word_Left,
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
   function Indentation (B : Text; A, Limit : Position) return Length
   with
     Pre  => A <= Limit,
     Post =>
       A + Indentation'Result <= Limit
       and then (for all I in A .. A + Indentation'Result - 1 =>
                   Element (B, I) in ' ' | HT)
       and then (A + Indentation'Result = Limit
                 or else Element (B, A + Indentation'Result) not in ' ' | HT);

   function Plan
     (B : Text; N : Length; S : Selection; Op : Action; Linewise : Boolean)
      return Splice
   is (declare
         P      : constant Position := S.Head;
         Lo     : constant Position := First (S);
         Hi     : constant Position := Integer'Min (Last (S), N) + 1;
         A      : constant Position :=
           (if Op in Open_Above | Open_Below | New_Line
            then Start (B, P)
            else 1);
         At_Pos : constant Position :=
           (case Op is
              when Insert | Cut | Change | Substitute => Lo,
              when Append                             => Hi,
              when Paste_Before                       =>
                (if Linewise then Start (B, Lo) else Lo),
              when Paste_After                        =>
                (if Linewise
                 then Integer'Min (N + 1, Finish (B, N, Last (S)) + 1)
                 else Hi),
              when Erase_Left                         =>
                Integer'Max (1, P - 1),
              when Erase_Word_Left                    => Word_Left (B, P),
              when Open_Above                         => A,
              when Open_Below                         => Finish (B, N, P),
              when others                             => P);
       begin
         (At_Pos,
          (case Op is
             when Cut | Change | Substitute    => Hi,
             when Erase_Left | Erase_Word_Left => P,
             when Erase_Right                  => Integer'Min (P + 1, N + 1),
             when others                       => At_Pos),
          A,
          (if Op in Open_Above | Open_Below | New_Line
           then Indentation (B, A, (if Op = New_Line then P else N + 1))
           else 0)))
   with
     Pre  => Last (S) <= N + 1,
     Post =>
       Plan'Result.From <= Plan'Result.Stop
       and then Plan'Result.Stop <= N + 1
       and then Plan'Result.Indent_From + Plan'Result.Indent_Count <= N + 1
       and then (if Op in Cut | Change | Substitute
                 then
                   Plan'Result.From = First (S)
                   and Plan'Result.Stop = Integer'Min (Last (S), N) + 1
                 elsif Op = Erase_Word_Left
                 then
                   Plan'Result.From = Word_Left (B, S.Head)
                   and Plan'Result.Stop = S.Head
                 elsif Op not in Erase_Left | Erase_Right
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

   function Match
     (B : Text; N : Length; Pattern : Wide_Wide_String; P : Position)
      return Boolean
   is (P + Pattern'Length - 1 <= N
       and then Slice (B, P, P + Pattern'Length) = Pattern)
   with Pre => Pattern'Length in 1 .. Max;

   --  Two inclusive intervals, in traversal order. Empty intervals have
   --  Lo > Hi. A hit is the nearest in the requested direction.
   function Nearest
     (B        : Text;
      N        : Length;
      Pattern  : Wide_Wide_String;
      Lo, Hi   : Natural;
      Backward : Boolean) return Length
   with
     Pre  => Pattern'Length in 1 .. Max and Lo in 1 .. Max + 1 and Hi <= N,
     Post =>
       (if Nearest'Result = 0
        then (for all I in Lo .. Hi => not Match (B, N, Pattern, I))
        else
          Nearest'Result in Lo .. Hi
          and then Match (B, N, Pattern, Nearest'Result)
          and then (for all I in Lo .. Hi =>
                      (if (if Backward
                           then I > Nearest'Result
                           else I < Nearest'Result)
                       then not Match (B, N, Pattern, I))));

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
       (declare
          Hit : constant Length :=
            (if Backward
             then Nearest (B, N, Pattern, 1, From - 1, True)
             else
               Nearest (B, N, Pattern, Integer'Min (N, From) + 1, N, False));
        begin
          Find'Result
          = (if Hit /= 0
             then Hit
             elsif Backward
             then Nearest (B, N, Pattern, From, N, True)
             else Nearest (B, N, Pattern, 1, Integer'Min (N, From), False)))
       and then (Find'Result = 0
                 or else (Find'Result <= N
                          and then Match (B, N, Pattern, Find'Result)));
end Commands;
