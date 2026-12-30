with Editing; use Editing;
with Commands;
with Tui.Input;

--  The executable key grammar. A decision has no access to the document,
--  history or filesystem. The interpreter consumes exactly one decision.

package Keymap
  with SPARK_Mode, Always_Terminates
is
   package K renames Tui.Input;
   use type K.Key_Kind;
   type Mode is
     (Normal, Selecting, Inserting, Command_Line, Searching, Recovering);
   type Prefix is (None, Go, View, Replacing);
   type Placement is (Keep, At_Top, Center, At_Bottom);
   type Keys is record
      Current : Mode := Normal;
      Waiting : Prefix := None;
      Count   : Length := 0;
   end record;
   type Kind is
     (Ignore,
      Digit,
      Start_Go,
      Start_View,
      Reframe,
      Start_Replace,
      Toggle,
      Collapse,
      Move,
      Edit,
      Line_Insert,
      Line_Append,
      Copy,
      Undo,
      Redo,
      Start_Command,
      Start_Search,
      Add,
      Rubout,
      Submit,
      Next_Hit,
      Prev_Hit,
      Recover,
      Forget,
      Leave,
      Begin_Paste,
      Paste_Char,
      End_Paste);
   type Instruction is record
      What  : Kind := Ignore;
      How   : Motion := Left;
      Op    : Commands.Action := Commands.Insert;
      Glyph : Wide_Wide_Character := ' ';
      Place : Placement := Keep;
   end record;

   function Simple (What : Kind) return Instruction
   is ((What, others => <>));
   function Motion_Key (How : Motion) return Instruction
   is ((Move, How, others => <>));
   function Change
     (Op : Commands.Action; C : Wide_Wide_Character := ' ') return Instruction
   is ((What => Edit, Op => Op, Glyph => C, others => <>));
   function Arrow (Key : K.Key_Kind) return Instruction
   is (case Key is
         when K.Left               => Motion_Key (Left),
         when K.Right              => Motion_Key (Right),
         when K.Up | K.Page_Up     => Motion_Key (Up),
         when K.Down | K.Page_Down => Motion_Key (Down),
         when K.Home               => Motion_Key (Home),
         when K.End_Key            => Motion_Key (Line_End),
         when others               => Simple (Ignore));

   function Letter (C : Wide_Wide_Character) return Instruction
   is (case C is
         when 'h'        => Motion_Key (Left),
         when 'j'        => Motion_Key (Down),
         when 'k'        => Motion_Key (Up),
         when 'l'        => Motion_Key (Right),
         when 'w'        => Motion_Key (Next_Word),
         when 'e'        => Motion_Key (Word_End),
         when 'b'        => Motion_Key (Previous_Word),
         when 'x'        => Motion_Key (Whole_Line),
         when '%'        => Motion_Key (All_Text),
         when '0' .. '9' => (What => Digit, Glyph => C, others => <>),
         when 'g'        => Simple (Start_Go),
         when 'z'        => Simple (Start_View),
         when 'r'        => Simple (Start_Replace),
         when 'v'        => Simple (Toggle),
         when ';'        => Simple (Collapse),
         when 'I'        => Simple (Line_Insert),
         when 'A'        => Simple (Line_Append),
         when 'i'        => Change (Commands.Insert),
         when 'a'        => Change (Commands.Append),
         when 'o'        => Change (Commands.Open_Below),
         when 'O'        => Change (Commands.Open_Above),
         when 'd'        => Change (Commands.Cut),
         when 'c'        => Change (Commands.Change),
         when 'p'        => Change (Commands.Paste_After),
         when 'P'        => Change (Commands.Paste_Before),
         when 'y'        => Simple (Copy),
         when 'u'        => Simple (Undo),
         when 'U'        => Simple (Redo),
         when 'n'        => Simple (Next_Hit),
         when 'N'        => Simple (Prev_Hit),
         when ':'        => Simple (Start_Command),
         when '/'        => Simple (Start_Search),
         when others     => Simple (Ignore));

   function Interpret
     (State : Keys; Key : K.Key_Kind; C : Wide_Wide_Character)
      return Instruction
   is (if State.Current = Recovering
       then
         (if Key /= K.Char
          then Simple (Ignore)
          else
            Simple
              (case C is
                 when 'r'    => Recover,
                 when 'd'    => Forget,
                 when 'q'    => Leave,
                 when others => Ignore))
       elsif State.Current in Searching | Command_Line
       then
         (case Key is
            when K.Enter     => Simple (Submit),
            when K.Backspace => Simple (Rubout),
            when K.Char      => (What => Add, Glyph => C, others => <>),
            when others      => Simple (Ignore))
       elsif State.Current = Inserting
       then
         (case Key is
            when K.Char      => Change (Commands.Type_Char, C),
            when K.Tab       => Change (Commands.Type_Char, HT),
            when K.Enter     => Change (Commands.New_Line),
            when K.Backspace => Change (Commands.Erase_Left),
            when K.Delete    => Change (Commands.Erase_Right),
            when others      => Arrow (Key))
       elsif State.Waiting = Replacing
       then
         (if Key = K.Char
          then Change (Commands.Substitute, C)
          elsif Key = K.Enter
          then Change (Commands.Substitute, LF)
          else Simple (Ignore))
       elsif State.Waiting = View
       then
         (if Key = K.Char and C in 't' | 'z' | 'b'
          then
            (What   => (if State.Count = 0 then Reframe else Move),
             How    => Top,
             Place  =>
               (if C = 't'
                then At_Top
                elsif C = 'b'
                then At_Bottom
                else Center),
             others => <>)
          else Simple (Ignore))
       elsif State.Waiting = Go and then not (Key = K.Char and C in '0' .. '9')
       then
         (case C is
            when 'g'    => Motion_Key (Top),
            when 'e'    => Motion_Key (Bottom),
            when 'h'    => Motion_Key (Home),
            when 'l'    => Motion_Key (Line_End),
            when others => Simple (Ignore))
       elsif Key = K.Char
       then Letter (C)
       else Arrow (Key));

   --  Bracketed paste has priority even over recovery and command prompts.
   function Cancel
     (State : Keys; E : K.Key_Event; Pasting : Boolean) return Boolean
   is (State.Current /= Recovering
       and then (if Pasting
                 then
                   E.Kind = K.Paste_End and State.Current in Normal | Selecting
                 else
                   E.Kind /= K.Paste_Start
                   and (E.Mods.Alt or E.Kind = K.Escape)));
   function Base (State : Keys; E : K.Key_Event; Pasting : Boolean) return Keys
   is (if Cancel (State, E, Pasting) then (others => <>) else State);
   function Decode
     (State : Keys; E : K.Key_Event; Pasting : Boolean) return Instruction
   is (declare
         C : constant Wide_Wide_Character := Wide_Wide_Character'Val (E.Code);
       begin
         (if E.Kind = K.Paste_Start
          then Simple (Begin_Paste)
          elsif Pasting
          then
            (if E.Kind = K.Paste_End
             then Simple (End_Paste)
             elsif (E.Kind = K.Char and not E.Mods.Ctrl)
               or E.Kind in K.Enter | K.Tab
             then
               (What   => Paste_Char,
                Glyph  =>
                  (if E.Kind = K.Enter
                   then LF
                   elsif E.Kind = K.Tab
                   then HT
                   else C),
                others => <>)
             else Simple (Ignore))
          elsif State.Current = Inserting
            and E.Kind = K.Char
            and E.Mods.Ctrl
            and not E.Mods.Alt
            and C = 'W'
          then Change (Commands.Erase_Word_Left)
          elsif E.Kind = K.Escape or E.Mods.Ctrl
          then Simple (Ignore)
          else Interpret (Base (State, E, Pasting), E.Kind, C)));

   function Advance
     (State : Keys; I : Instruction; Empty_Prompt : Boolean) return Keys
   is (case I.What is
         when Begin_Paste | Paste_Char => State,
         when Digit                    =>
           (State
            with delta
              Count =>
                Integer'Min
                  (Max,
                   State.Count
                   * 10
                   + (if I.Glyph in '0' .. '9'
                      then Wide_Wide_Character'Pos (I.Glyph) - 48
                      else 0))),
         when Start_View               => (State with delta Waiting => View),
         when Start_Go                 => (State with delta Waiting => Go),
         when Start_Replace            => (State.Current, Replacing, 0),
         when Toggle                   =>
           ((if State.Current = Selecting then Normal else Selecting),
            None,
            0),
         when Start_Command            => (Command_Line, None, 0),
         when Start_Search             => (Searching, None, 0),
         when Submit | Collapse | Copy => (Normal, None, 0),
         when Rubout                   =>
           (if Empty_Prompt then (others => <>) else State),
         when others                   => (State.Current, None, 0));

   type Request is
     (Stay,
      Quit,
      Save,
      Save_Quit,
      Write_Draft,
      Remove_Draft,
      Drop_Draft,
      Read_Draft);
   type Notice is
     (Quiet,
      Full,
      Too_Long,
      No_History,
      No_Match,
      Yanked,
      Unsaved,
      Help,
      No_Wrap,
      No_Number,
      Enable_Eink,
      Disable_Eink,
      Written,
      Recovered,
      Write_Error,
      Conflict,
      Draft_Error,
      Exhausted);
   type Decision is record
      IO   : Request := Stay;
      Info : Notice := Quiet;
   end record;
   function Checkpoint (Dirty : Boolean) return Request
   is (if Dirty then Write_Draft else Remove_Draft);
   function Submit_Command
     (Cmd : Wide_Wide_String; Dirty : Boolean) return Decision
   is (if Cmd = "q!"
       then (Remove_Draft, Quiet)
       elsif Cmd = "stash"
       then (Checkpoint (Dirty), Quiet)
       elsif Cmd = "q"
       then (if Dirty then (Stay, Unsaved) else (Quit, Quiet))
       elsif Cmd = "nowrap"
       then (Stay, No_Wrap)
       elsif Cmd = "nonumber"
       then (Stay, No_Number)
       elsif Cmd = "eink"
       then (Stay, Enable_Eink)
       elsif Cmd = "noeink"
       then (Stay, Disable_Eink)
       elsif Cmd = "w"
       then (Save, Quiet)
       elsif Cmd = "wq"
       then (Save_Quit, Quiet)
       else (Stay, Help));
end Keymap;
