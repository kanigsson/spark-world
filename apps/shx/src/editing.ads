package Editing
  with SPARK_Mode, Always_Terminates
is
   Max : constant := 2**18;
   subtype Length is Natural range 0 .. Max;
   subtype Position is Positive range 1 .. Max + 1;
   subtype Text is Wide_Wide_String (1 .. Max);
   LF  : constant Wide_Wide_Character := Wide_Wide_Character'Val (10);
   HT  : constant Wide_Wide_Character := Wide_Wide_Character'Val (9);

   --  One-based scalar positions. Both endpoints are inclusive. The virtual
   --  cell just beyond the file can be selected but never copied or deleted.
   type Selection is record
      Anchor, Head : Position := 1;
   end record;
   function First (S : Selection) return Position
   is (Position'Min (S.Anchor, S.Head));
   function Last (S : Selection) return Position
   is (Position'Max (S.Anchor, S.Head));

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
       Accepted = (Item'Length <= Max - (N'Old - (Until_Pos - From)))
       and then (if not Accepted
                 then Buffer = Buffer'Old and N = N'Old
                 else
                   N = N'Old - (Until_Pos - From) + Item'Length
                   and then Buffer (1 .. From - 1) = Buffer'Old (1 .. From - 1)
                   and then Buffer (From .. From - 1 + Item'Length) = Item
                   and then Buffer (From + Item'Length .. N)
                            = Buffer'Old (Until_Pos .. N'Old));

   function Start (B : Text; P : Position) return Position
   with
     Post =>
       Start'Result <= P
       and then (Start'Result = 1 or else B (Start'Result - 1) = LF)
       and then (for all I in Start'Result .. P - 1 => B (I) /= LF);
   function Finish (B : Text; N : Length; P : Position) return Position
   with
     Pre  => P <= N + 1,
     Post =>
       Finish'Result in P .. N + 1
       and then (Finish'Result > N or else B (Finish'Result) = LF)
       and then (for all I in P .. Finish'Result - 1 => B (I) /= LF);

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
       Last (S) <= N + 1
       and then (if Extend and How not in Whole_Line | All_Text
                 then S.Anchor = S.Anchor'Old)
       and then (if How = All_Text then S = (1, Positive'Max (1, N)));
end Editing;
