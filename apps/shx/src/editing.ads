package Editing
  with SPARK_Mode, Always_Terminates
is
   Max   : constant := 2**18;
   subtype Length is Natural range 0 .. Max;
   subtype Position is Positive range 1 .. Max + 1;
   --  Text owns the storage. Clients carry the active length N and see
   --  only scalar positions and half-open ranges. Model excludes slack.
   type Text is private;
   Empty : constant Text;
   function Cells (B : Text) return Wide_Wide_String
   with
     Ghost => Static,
     Post  => Cells'Result'First = 1 and Cells'Result'Length = Max;
   function Model (B : Text; N : Length) return Wide_Wide_String
   is (Cells (B) (1 .. N))
   with Ghost => Static;

   function Slice (B : Text; From, Stop : Position) return Wide_Wide_String
   with
     Pre  => From <= Stop,
     Post =>
       (Runtime =>
          Slice'Result'First = From and Slice'Result'Length = Stop - From,
        Static  =>
          Slice'Result = Cells (B) (From .. Stop - 1)
          and (if From = 1 then Slice'Result = Model (B, Stop - 1)));

   function Element (B : Text; P : Positive) return Wide_Wide_Character
   with
     Inline,
     Pre  => P <= Max,
     Post => (Static => Element'Result = Cells (B) (P));

   procedure Load (B : out Text; Value : Wide_Wide_String)
   with
     Pre  => Value'Length <= Max,
     Post =>
       (Static  => Model (B, Value'Length) = Value,
        Runtime => Slice (B, 1, Value'Length + 1) = Value);

   procedure Set_Element
     (B : in out Text; P : Positive; C : Wide_Wide_Character)
   with
     Pre  => P <= Max,
     Post =>
       (Static =>
          Element (B, P) = C
          and then (for all I in 1 .. Max =>
                      (if I /= P then Element (B, I) = Element (B'Old, I))));

   LF : constant Wide_Wide_Character := Wide_Wide_Character'Val (10);
   HT : constant Wide_Wide_Character := Wide_Wide_Character'Val (9);

   --  One-based scalar positions. Both endpoints are inclusive. The virtual
   --  cell just beyond the file can be selected but never copied or deleted.
   type Selection is record
      Anchor, Head : Position := 1;
   end record;
   function First (S : Selection) return Position
   is (Position'Min (S.Anchor, S.Head));
   function Last (S : Selection) return Position
   is (Position'Max (S.Anchor, S.Head));

   function Replaced
     (Old, B     : Text;
      Before, N  : Length;
      From, Stop : Position;
      Item       : Wide_Wide_String) return Boolean
   is (N = Before - (Stop - From) + Item'Length
       and then Model (B, N) (1 .. From - 1)
                = Model (Old, Before) (1 .. From - 1)
       and then Model (B, N) (From .. From + Item'Length - 1) = Item
       and then Model (B, N) (From + Item'Length .. N)
                = Model (Old, Before) (Stop .. Before))
   with
     Ghost => Static,
     Pre   => From <= Stop and Stop <= Before + 1 and Item'Length <= Max + 1;

   --  Replace [From, Until_Pos) atomically. A full buffer rejects the
   --  complete change, including the deletion part.
   procedure Replace
     (Buffer          : in out Text;
      N               : in out Length;
      From, Until_Pos : Position;
      Item            : Wide_Wide_String;
      Accepted        : out Boolean)
   with
     Pre  => From <= Until_Pos and then Until_Pos <= N + 1,
     Post =>
       (Runtime =>
          Accepted = (Item'Length <= Max - (N'Old - (Until_Pos - From)))
          and then (if Accepted
                    then N = N'Old - (Until_Pos - From) + Item'Length
                    else Buffer = Buffer'Old and N = N'Old),
        Static  =>
          (if Accepted
           then
             Replaced (Buffer'Old, Buffer, N'Old, N, From, Until_Pos, Item)));

   function Breaks (B : Text; N : Length) return Length
   is (if N = 0
       then 0
       else Breaks (B, N - 1) + Boolean'Pos (Element (B, N) = LF))
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => N),
     Post               => Breaks'Result <= N;

   function Line_Of (B : Text; P : Position) return Position
   with Post => (Static => Line_Of'Result = 1 + Breaks (B, P - 1));

   function Start (B : Text; P : Position) return Position
   with
     Post =>
       Start'Result <= P
       and then (Start'Result = 1 or else Element (B, Start'Result - 1) = LF)
       and then (for all I in Start'Result .. P - 1 => Element (B, I) /= LF);
   function Finish (B : Text; N : Length; P : Position) return Position
   with
     Pre  => P <= N + 1,
     Post =>
       Finish'Result in P .. N + 1
       and then (Finish'Result > N or else Element (B, Finish'Result) = LF)
       and then (for all I in P .. Finish'Result - 1 => Element (B, I) /= LF);

   type Motion is
     (Left,
      Right,
      Up,
      Down,
      Home,
      Line_End,
      Top,
      Bottom,
      Next_Word,
      Word_End,
      Previous_Word,
      Whole_Line,
      All_Text);
   type Category is (Space, Word, Punctuation);
   function Kind (C : Wide_Wide_Character) return Category
   is (if C in LF | HT | ' '
       then Space
       elsif C in 'A' .. 'Z' | 'a' .. 'z' | '0' .. '9' | '_'
         or else Wide_Wide_Character'Pos (C) >= 128
       then Word
       else Punctuation);

   --  Maximal run of a class in either direction. If the first character
   --  is outside the class, the run is empty.
   function Forward
     (B : Text; N : Length; P : Position; Class : Category) return Position
   with
     Pre  => P <= N + 1,
     Post =>
       Forward'Result in P .. N + 1
       and then (for all I in P .. Forward'Result - 1 =>
                   Kind (Element (B, I)) = Class)
       and then (Forward'Result > N
                 or else Kind (Element (B, Forward'Result)) /= Class);
   function Back (B : Text; P : Position; Class : Category) return Position
   with
     Post =>
       Back'Result <= P
       and then (for all I in Back'Result .. P - 1 =>
                   Kind (Element (B, I)) = Class)
       and then (Back'Result = 1
                 or else Kind (Element (B, Back'Result - 1)) /= Class);

   function Word_Left (B : Text; P : Position) return Position
   is (declare
         Q : constant Position := Back (B, P, Space);
       begin
         (if Q = 1 then 1 else Back (B, Q, Kind (Element (B, Q - 1)))))
   with Post => Word_Left'Result <= P;

   function Word_Right
     (B : Text; N : Length; P : Position; To_End : Boolean) return Position
   is (if P > N
       then P
       else
         (declare
            Q    : constant Position :=
              (if To_End then Forward (B, N, P, Space) else P);
            Stop : constant Position :=
              (if Q > N then Q else Forward (B, N, Q, Kind (Element (B, Q))));
          begin
            (if To_End then Stop - 1 else Forward (B, N, Stop, Space) - 1)))
   with Pre => P <= N + 1, Post => Word_Right'Result in P .. N + 1;

   --  Initial endpoints before applying a count. A forward selection
   --  already covers its head, and a complete line includes its newline.
   function Origin
     (B : Text; N : Length; S : Selection; How : Motion; Extend : Boolean)
      return Selection
   is (declare
         A : constant Position :=
           (if How = Whole_Line then Start (B, First (S)) else First (S));
         P : constant Position :=
           (case How is
              when Top | All_Text       => 1,
              when Whole_Line           =>
                (if A = First (S)
                   and then Last (S) > A
                   and then Last (S) <= N
                   and then Element (B, Last (S)) = LF
                 then Last (S) + 1
                 else Last (S)),
              when Next_Word | Word_End =>
                (if S.Head > S.Anchor and then S.Head < N
                 then S.Head + 1
                 else S.Head),
              when others               => S.Head);
       begin
         ((if How = Whole_Line
           then A
           elsif How = All_Text
           then 1
           elsif Extend
           then S.Anchor
           elsif How = Previous_Word
           then Integer'Max (1, P - 1)
           else P),
          P))
   with Pre => Last (S) <= N + 1, Post => Last (Origin'Result) <= N + 1;

   function Advance
     (B              : Text;
      N              : Length;
      P, Goal        : Position;
      How            : Motion;
      Initial, Final : Boolean) return Position
   is (case How is
         when Left                    =>
           (if P > 1 and then Element (B, P - 1) /= LF then P - 1 else P),
         when Right                   =>
           (if P <= N and then Element (B, P) /= LF then P + 1 else P),
         when Home                    => Start (B, P),
         when Line_End                => Finish (B, N, P),
         when Bottom                  => Start (B, N + 1),
         when All_Text                => Integer'Max (1, N),
         when Previous_Word           => Word_Left (B, P),
         when Next_Word | Word_End    =>
           (if P >= N
            then P
            else
              Word_Right
                (B,
                 N,
                 (if not Initial
                    or else (How = Word_End
                             and then Kind (Element (B, P))
                                      /= Kind (Element (B, P + 1)))
                  then P + 1
                  else P),
                 How = Word_End)),
         when Up                      =>
           (declare
              A : constant Position := Start (B, P);
            begin
              (if A = 1
               then P
               else Integer'Min (A - 1, Start (B, A - 1) + Goal - 1))),
         when Top | Down | Whole_Line =>
           (declare
              Q : constant Position := Finish (B, N, P);
            begin
              (if How = Whole_Line
               then (if Final or Q > N then Q else Q + 1)
               elsif Q > N or (How = Top and Final)
               then P
               elsif How = Top
               then Q + 1
               else Integer'Min (Finish (B, N, Q + 1), Q + Goal))))
   with Pre => P <= N + 1, Post => Advance'Result <= N + 1;

   --  Mathematical iteration. Only the executable loop below runs on a count.
   function Walk
     (B            : Text;
      N            : Length;
      P, Goal      : Position;
      How          : Motion;
      Count, Steps : Length) return Position
   is (if Steps = 0
       then P
       else
         Advance
           (B,
            N,
            Walk (B, N, P, Goal, How, Count, Steps - 1),
            Goal,
            How,
            Steps = 1,
            Steps = Count))
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => Steps),
     Pre                => P <= N + 1,
     Post               => Walk'Result <= N + 1;

   function Endpoints
     (N : Length; A, P : Position; How : Motion; Extend : Boolean)
      return Selection
   is (if How = Whole_Line
       then (A, Integer'Max (A, Integer'Min (P, N)))
       elsif Extend or How in All_Text | Next_Word | Word_End | Previous_Word
       then (A, P)
       else (P, P));

   procedure Move
     (B      : Text;
      N      : Length;
      S      : in out Selection;
      Goal   : in out Position;
      How    : Motion;
      Extend : Boolean;
      Count  : Positive)
   with
     Pre  => Last (S) <= N + 1 and Count <= Max,
     Post =>
       (Runtime =>
          Last (S) <= N + 1
          and then (if Extend and How not in Whole_Line | All_Text
                    then S.Anchor = S.Anchor'Old)
          and then (if How = All_Text then S = (1, Positive'Max (1, N)))
          and then Goal
                   = (if How in Up | Down
                      then Goal'Old
                      else S.Head - Start (B, S.Head) + 1),
        Static  =>
          (declare
             O : constant Selection := Origin (B, N, S'Old, How, Extend);
           begin
             S
             = Endpoints
                 (N,
                  O.Anchor,
                  Walk (B, N, O.Head, Goal'Old, How, Count, Count),
                  How,
                  Extend)));
private
   type Text is record
      Data : Wide_Wide_String (1 .. Max);
   end record;

   --  Append one unchanged range and its following replacement to a
   --  separate output buffer. Only this package knows how to copy text.
   procedure Append
     (Target     : in out Text;
      Offset     : Length;
      B          : Text;
      N          : Length;
      From, Stop : Position;
      Item       : Wide_Wide_String;
      Written    : Length)
   with
     Pre  =>
       (From <= Stop and Stop <= N + 1 and Item'Length <= Max)
       and then Written = Offset + (Stop - From) + Item'Length,
     Post =>
       (Static =>
          Model (Target, Written) (1 .. Offset) = Model (Target'Old, Offset)
          and Model (Target, Written) (Offset + 1 .. Written - Item'Length)
              = Model (B, N) (From .. Stop - 1)
          and Model (Target, Written) (Written - Item'Length + 1 .. Written)
              = Item);

   function Cells (B : Text) return Wide_Wide_String
   is (B.Data);
   Empty : constant Text := (Data => [others => ' ']);
end Editing;
