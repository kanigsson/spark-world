--  Tui.Input — a byte-at-a-time terminal input decoder.
--
--  Feed it one byte at a time; it accumulates internal state and emits at most
--  one Key_Event per byte. It recognises:
--    * printable ASCII and C0 control codes (the latter as Ctrl-<letter>),
--    * UTF-8 multibyte sequences (assembled into a Char code point),
--    * CSI escape sequences  (ESC [ ... final)  — arrows, nav, function keys,
--      and the standard modifier encoding (ESC [ 1 ; 5 A = Ctrl-Up),
--    * SS3 escape sequences  (ESC O x)          — application-mode F1-F4/arrows,
--    * SGR mouse reports     (ESC [ < b ; x ; y M/m) — button presses,
--      releases, drag motion and wheel notches, with their 1-based position
--      (a driver must have asked the terminal for them; see the term crate),
--    * ESC <byte> as an Alt-modified key.
--
--  The lone-ESC ambiguity (is a bare ESC the Escape key, or the start of a
--  sequence whose tail has not arrived yet?) is resolved by the CALLER's clock:
--  the decoder never guesses on a timer. A driver that sees no follow-up byte
--  within its timeout calls Flush, which turns a pending bare ESC into Escape.
--  This keeps the decoder pure — no notion of time — and SPARK-provable.
--
--  Feed proves an exact finite-state transition relation, including events,
--  parameter saturation, malformed input and strict UTF-8 scalar validation.
--  No I/O, no OS: a driver crate reads the raw bytes; this only interprets them.

package Tui.Input
  with SPARK_Mode => On
is

   --  Names kept for the clients that spell them `Tui.Input.Byte`; the type
   --  itself is the root's, so a byte read here and a byte held by Tui.Text
   --  are now one type rather than two that need a conversion between them.
   subtype Byte is Tui.Byte;
   subtype Code_Point is Tui.Code_Point;

   type Key_Kind is
     (Char,                                   --  a printable character (Code)
      Enter,
      Tab,
      Backspace,
      Escape,          --  common editing keys
      Up,
      Down,
      Left,
      Right,                   --  cursor keys
      Home,
      End_Key,
      Page_Up,
      Page_Down,       --  navigation
      Insert,
      Delete,
      F1,
      F2,
      F3,
      F4,
      F5,
      F6,                  --  function keys
      F7,
      F8,
      F9,
      F10,
      F11,
      F12,
      Paste_Start,
      Paste_End,
      Mouse_Press,
      Mouse_Release,
      Mouse_Motion, --  button down / up / drag
      Wheel_Up,
      Wheel_Down,                    --  scroll-wheel notches
      Unknown);                                --  recognised structure, no mapping

   type Modifiers is record
      Ctrl, Alt, Shift : Boolean := False;
   end record;

   No_Modifiers : constant Modifiers := (others => False);

   --  Mouse reports carry a 1-based screen position; 0 means "no position"
   --  (every non-mouse event). The bound is the CSI parameter range, which
   --  comfortably exceeds any real terminal's extent.
   subtype Mouse_Coordinate is Natural range 0 .. 9_999;

   --  Which button a press/release/motion report names. No_Button covers the
   --  reports that name none (it never accompanies a press from a terminal
   --  honouring the protocol, but the decoder does not trust the wire).
   type Mouse_Button is (Left_Button, Middle_Button, Right_Button, No_Button);

   --  One decoded key event. Code is meaningful only when Kind = Char, and
   --  Button/Col/Row only for the mouse kinds; everywhere else they hold
   --  their defaults and should be ignored. (A flat record rather than a
   --  discriminated one keeps `out` usage and aggregates trivial.)
   type Key_Event is record
      Kind   : Key_Kind := Unknown;
      Mods   : Modifiers := No_Modifiers;
      Code   : Code_Point := 0;
      Button : Mouse_Button := No_Button;
      Col    : Mouse_Coordinate := 0;
      Row    : Mouse_Coordinate := 0;
   end record;

   ---------------------------------------------------------------------------
   --  The decoder
   ---------------------------------------------------------------------------

   type Decoder is private with Default_Initial_Condition => Initial (Decoder);
   function Initial (D : Decoder) return Boolean
   with Ghost, Global => null;
   --  Default-initialised to the Ground state; just declare `D : Decoder;`.

   --  Complete transition relation: the private definition gives the state,
   --  pending scalar, CSI parameters, event and availability after one byte.
   --  It is a declarative state machine, independent of Feed's handlers.
   function Follows
     (Before    : Decoder;
      B         : Byte;
      After     : Decoder;
      Event     : Key_Event;
      Available : Boolean) return Boolean
   with Ghost, Global => null;

   function Flushed
     (Before, After : Decoder; Event : Key_Event; Available : Boolean)
      return Boolean
   with Ghost, Global => null;

   --  Consume one byte. On return, Available says whether Event holds a
   --  freshly-completed key event. Bytes that merely advance a pending sequence
   --  return Available = False.
   procedure Feed
     (D         : in out Decoder;
      Input     : Byte;
      Event     : out Key_Event;
      Available : out Boolean)
   with Global => null, Post => Follows (D'Old, Input, D, Event, Available);

   --  Resolve a pending sequence with no further input (driver timeout / EOF).
   --  A pending bare ESC becomes the Escape key; any other partial sequence is
   --  discarded. Always leaves the decoder in the Ground state.
   procedure Flush
     (D : in out Decoder; Event : out Key_Event; Available : out Boolean)
   with
     Global => null,
     Post   =>
       not Is_Pending (D) and then Flushed (D'Old, D, Event, Available);

   --  True when the decoder is mid-sequence — i.e. a Flush could still produce
   --  an event. Drivers use this to decide whether to arm an ESC timeout.
   function Is_Pending (D : Decoder) return Boolean
   with Global => null;

private

   ESC : constant Byte := 16#1B#;

   type Parser_State is (Ground, After_Esc, In_Csi, In_Ss3, In_Utf8);

   subtype Pending_Count is Natural range 0 .. 3;          --  UTF-8 bytes left
   subtype Acc_Type is Natural range 0 .. 2_097_151;  --  UTF-8 accumulator
   subtype Param_Val is Mouse_Coordinate;              --  one CSI parameter
   subtype Param_Index is Positive range 1 .. 3;         --  which param

   --  The predicate ties the UTF-8 accumulator to the number of continuation
   --  bytes still expected, so that each `Acc * 64 + ...` step is provably
   --  in range (max legitimate value is 0x1F_FFFF, the subtype's bound).
   type Decoder is record
      St      : Parser_State := Ground;
      Acc     : Acc_Type := 0;
      Pending : Pending_Count := 0;
      Minimum : Natural range 0 .. 65_536 := 0;
      P1      : Param_Val := 0;
      P2      : Param_Val := 0;
      P3      : Param_Val := 0;
      PIdx    : Param_Index := 1;
      Mouse   : Boolean := False;   --  saw the SGR '<' marker after CSI
   end record
   with
     Dynamic_Predicate =>
       ((Decoder.St = In_Utf8) = (Decoder.Pending > 0))
       and then (if Decoder.Pending = 1 then Decoder.Acc <= 32_767)
       and then (if Decoder.Pending = 2 then Decoder.Acc <= 511)
       and then (if Decoder.Pending = 3 then Decoder.Acc <= 7);

   function Initial (D : Decoder) return Boolean
   is (D
       = (St      => Ground,
          Acc     => 0,
          Pending => 0,
          Minimum => 0,
          P1      => 0,
          P2      => 0,
          P3      => 0,
          PIdx    => 1,
          Mouse   => False));

   function Is_Pending (D : Decoder) return Boolean
   is (D.St /= Ground);

   Unknown_Event : constant Key_Event :=
     (Kind => Unknown, Mods => No_Modifiers, Code => 0, others => <>);

   function Modifier_Model (P : Param_Val) return Modifiers
   is (if P = 0
       then No_Modifiers
       else
         (Shift => (P - 1) mod 2 = 1,
          Alt   => ((P - 1) / 2) mod 2 = 1,
          Ctrl  => ((P - 1) / 4) mod 2 = 1));

   function Tilde_Model (P : Param_Val) return Key_Kind
   is (case P is
         when 1 | 7  => Home,
         when 4 | 8  => End_Key,
         when 2      => Insert,
         when 3      => Delete,
         when 5      => Page_Up,
         when 6      => Page_Down,
         when 11     => F1,
         when 12     => F2,
         when 13     => F3,
         when 14     => F4,
         when 15     => F5,
         when 17     => F6,
         when 18     => F7,
         when 19     => F8,
         when 20     => F9,
         when 21     => F10,
         when 23     => F11,
         when 24     => F12,
         when 200    => Paste_Start,
         when 201    => Paste_End,
         when others => Unknown);

   function Simple_Model (B : Byte; Alt : Boolean) return Key_Event
   is (if B = 13 or else B = 10
       then
         (Kind => Enter, Mods => (Alt => Alt, others => False), others => <>)
       elsif B = 9
       then (Kind => Tab, Mods => (Alt => Alt, others => False), others => <>)
       elsif B = 8 or else B = 127
       then
         (Kind   => Backspace,
          Mods   => (Alt => Alt, others => False),
          others => <>)
       elsif B < 32
       then
         (Kind   => Char,
          Mods   => (Ctrl => True, Alt => Alt, Shift => False),
          Code   => Natural (B) + 64,
          others => <>)
       elsif B < 127
       then
         (Kind   => Char,
          Mods   => (Alt => Alt, others => False),
          Code   => Natural (B),
          others => <>)
       else
         (Kind   => Unknown,
          Mods   => (Alt => Alt, others => False),
          others => <>));

   function Ss3_Model (B : Byte) return Key_Kind
   is (case B is
         when 16#41# => Up,
         when 16#42# => Down,
         when 16#43# => Right,
         when 16#44# => Left,
         when 16#48# => Home,
         when 16#46# => End_Key,
         when 16#50# => F1,
         when 16#51# => F2,
         when 16#52# => F3,
         when 16#53# => F4,
         when others => Unknown);

   function Csi_Model (P1, P2 : Param_Val; B : Byte) return Key_Event
   is (if B = 16#5A#
       then
         (Kind => Tab, Mods => (Shift => True, others => False), others => <>)
       else
         (Kind   =>
            (case B is
               when 16#41# => Up,
               when 16#42# => Down,
               when 16#43# => Right,
               when 16#44# => Left,
               when 16#48# => Home,
               when 16#46# => End_Key,
               when 16#7E# => Tilde_Model (P1),
               when others => Unknown),
          Mods   => Modifier_Model (P2),
          others => <>));

   function Mouse_Kind (Pb : Param_Val; B : Byte) return Key_Kind
   is (if (Pb / 64) mod 2 = 1
       then
         (case Pb mod 4 is
            when 0      => Wheel_Up,
            when 1      => Wheel_Down,
            when others => Unknown)
       elsif (Pb / 32) mod 2 = 1
       then Mouse_Motion
       elsif B = 16#4D#
       then Mouse_Press
       else Mouse_Release);

   function Mouse_Model (Pb, Px, Py : Param_Val; B : Byte) return Key_Event
   is (if Mouse_Kind (Pb, B) = Unknown
       then Unknown_Event
       else
         (Kind   => Mouse_Kind (Pb, B),
          Mods   =>
            (Shift => (Pb / 4) mod 2 = 1,
             Alt   => (Pb / 8) mod 2 = 1,
             Ctrl  => (Pb / 16) mod 2 = 1),
          Code   => 0,
          Button =>
            (if (Pb / 64) mod 2 = 1
             then No_Button
             else
               (case Pb mod 4 is
                  when 0      => Left_Button,
                  when 1      => Middle_Button,
                  when 2      => Right_Button,
                  when others => No_Button)),
          Col    => Px,
          Row    => Py));

   function Grounded (D : Decoder) return Decoder
   is (D with delta St => Ground, Acc => 0, Pending => 0, Minimum => 0);

   function Accumulated (D : Decoder; B : Byte) return Acc_Type
   is (D.Acc * 64 + Natural (B) - 128)
   with Pre => D.St = In_Utf8 and then B in 128 .. 191;

   --  CSI digits stop accumulating once the current value exceeds 999;
   --  separators saturate at parameter 3. Private/intermediate bytes are
   --  ignored, except '<' which selects the SGR mouse grammar.
   function Digit_Model (P : Param_Val; B : Byte) return Param_Val
   is (if P <= 999 then P * 10 + Natural (B) - 48 else P)
   with Pre => B in 48 .. 57;

   function Next_Decoder (D : Decoder; B : Byte) return Decoder
   is (case D.St is
         when Ground    =>
           (if B = ESC
            then (D with delta St => After_Esc)
            elsif B in 16#C2# .. 16#F4#
            then
              (St      => In_Utf8,
               Acc     =>
                 (if B < 224
                  then Natural (B) - 192
                  elsif B < 240
                  then Natural (B) - 224
                  else Natural (B) - 240),
               Pending => (if B < 224 then 1 elsif B < 240 then 2 else 3),
               Minimum =>
                 (if B < 224 then 128 elsif B < 240 then 2048 else 65536),
               P1      => 0,
               P2      => 0,
               P3      => 0,
               PIdx    => 1,
               Mouse   => False)
            else D),
         when After_Esc =>
           (if B = 16#5B#
            then
              (D
               with delta
                 St    => In_Csi,
                 P1    => 0,
                 P2    => 0,
                 P3    => 0,
                 PIdx  => 1,
                 Mouse => False)
            elsif B = 16#4F#
            then (D with delta St => In_Ss3)
            elsif B = ESC
            then D
            else (D with delta St => Ground)),
         when In_Ss3    => (D with delta St => Ground),
         when In_Utf8   =>
           (if B in 128 .. 191 and then D.Pending > 1
            then
              (D
               with delta Acc => Accumulated (D, B), Pending => D.Pending - 1)
            else Grounded (D)),
         when In_Csi    =>
           (if B in 48 .. 57
            then
              (case D.PIdx is
                 when 1 => (D with delta P1 => Digit_Model (D.P1, B)),
                 when 2 => (D with delta P2 => Digit_Model (D.P2, B)),
                 when 3 => (D with delta P3 => Digit_Model (D.P3, B)))
            elsif B = 59
            then (D with delta PIdx => (if D.PIdx < 3 then D.PIdx + 1 else 3))
            elsif B = 60
            then (D with delta Mouse => True)
            elsif B in 61 .. 63 or else B in 32 .. 47
            then D
            elsif B = ESC
            then (D with delta St => After_Esc)
            else (D with delta St => Ground)))
   with Ghost;

   function Emits (D : Decoder; B : Byte) return Boolean
   is (case D.St is
         when Ground    => B /= ESC and then B not in 16#C2# .. 16#F4#,
         when After_Esc => B /= 16#5B# and then B /= 16#4F#,
         when In_Ss3    => True,
         when In_Utf8   => B in 128 .. 191 and then D.Pending = 1,
         when In_Csi    => B in 64 .. 126)
   with Ghost;

   function Event_Model (D : Decoder; B : Byte) return Key_Event
   is (if not Emits (D, B)
       then Unknown_Event
       else
         (case D.St is
            when Ground    => Simple_Model (B, False),
            when After_Esc =>
              (if B = ESC
               then (Kind => Escape, others => <>)
               else Simple_Model (B, True)),
            when In_Ss3    => (Kind => Ss3_Model (B), others => <>),
            when In_Csi    =>
              (if not D.Mouse
               then Csi_Model (D.P1, D.P2, B)
               elsif B = 16#4D# or else B = 16#6D#
               then Mouse_Model (D.P1, D.P2, D.P3, B)
               else Unknown_Event),
            when In_Utf8   =>
              (if Accumulated (D, B) >= D.Minimum
                 and then Accumulated (D, B) <= 16#10_FFFF#
                 and then Accumulated (D, B) not in 16#D800# .. 16#DFFF#
               then (Kind => Char, Code => Accumulated (D, B), others => <>)
               else Unknown_Event)))
   with Ghost;

   function Follows
     (Before    : Decoder;
      B         : Byte;
      After     : Decoder;
      Event     : Key_Event;
      Available : Boolean) return Boolean
   is (After = Next_Decoder (Before, B)
       and then Available = Emits (Before, B)
       and then Event = Event_Model (Before, B));

   function Flushed
     (Before, After : Decoder; Event : Key_Event; Available : Boolean)
      return Boolean
   is (After = Grounded (Before)
       and then Available = (Before.St = After_Esc)
       and then Event
                = (if Before.St = After_Esc
                   then (Kind => Escape, others => <>)
                   else Unknown_Event));

end Tui.Input;
