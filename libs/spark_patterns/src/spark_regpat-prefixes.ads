with Pattern_Bytes;
with Spark_Regpat.Segments;
with Regpat_Syntax;          use Regpat_Syntax;
with Spark_Regpat.Atoms;     use Spark_Regpat.Atoms;
with Spark_Regpat.Paths;     use Spark_Regpat.Paths;
with Spark_Regpat.Rules;     use Spark_Regpat.Rules;
with Spark_Regpat.Semantics; use Spark_Regpat.Semantics;
with Spark_Regpat.Codec;     use Spark_Regpat.Codec;

private package Spark_Regpat.Prefixes
  with SPARK_Mode, Preelaborate, Always_Terminates
is
   function Straight (P : Pattern_Matcher) return Boolean
   is (Cut (P, 0, P.Used) = P.Used)
   with Inline;

   function New_Path
     (P : Pattern_Matcher; PC : Address; Pos : Natural) return State
   is ((Depth  => P.Peak,
        Count  => P.Count,
        Here   => Start (Chain, PC, P.Used, Pos),
        others => <>))
   with Ghost => Static;

   function From_PC
     (P    : Pattern_Matcher;
      Data : String;
      W    : Span;
      PC   : Address;
      Pos  : Natural) return Verdict
   is (Solve (P, Data, W, New_Path (P, PC, Pos)))
   with Ghost => Static, Pre => Within (Data, W, Pos);

   procedure Open_Chain
     (P : Pattern_Matcher; Data : String; W : Span; Base : Natural)
   with
     Ghost => Static,
     Pre   => Within (Data, W, Base) and Straight (P),
     Post  =>
       Same
         (Solve (P, Data, W, Initial (P, Base)),
          From_PC (P, Data, W, 0, Base));

   procedure End_Chain
     (P : Pattern_Matcher; Data : String; W : Span; Pos : Natural)
   with
     Ghost => Static,
     Pre   => Within (Data, W, Pos),
     Post  =>
       Same
         (From_PC (P, Data, W, P.Used, Pos),
          Success (New_Path (P, P.Used, Pos)));

   function Literal_Hit
     (P    : Pattern_Matcher;
      Data : String;
      W    : Span;
      PC   : Address;
      Pos  : Natural) return Boolean
   with
     Pre  => Within (Data, W, Pos),
     Inline,
     Post => (if Literal_Hit'Result then Pos < W.Hi);
   pragma
     Postcondition
       (Static =>
          (if Read (P.Code, PC + 1) >= 32
           then
             Literal_Hit'Result
             = Accepts (P, (PC, Decode (P.Code, PC), None), Data, W, Pos)));

   procedure Consume_Literal
     (P    : Pattern_Matcher;
      Data : String;
      W    : Span;
      PC   : Address;
      Pos  : Natural;
      Ch   : Character)
   with
     Ghost => Static,
     Pre   =>
       Within (Data, W, Pos)
       and then PC + Cost ((Literal, Ch, Once)) <= P.Used
       and then Decode (P.Code, PC) = (Literal, Ch, Once),
     Post  =>
       (if Pos < W.Hi
          and then Pattern_Bytes.Fold
                     (Pattern_Bytes.Byte (Data, Pos), Caseless (P.Flags))
                   = Ch
        then
          Same
            (From_PC (P, Data, W, PC, Pos),
             From_PC (P, Data, W, PC + Cost ((Literal, Ch, Once)), Pos + 1))
        else Same (From_PC (P, Data, W, PC, Pos), Miss));

   procedure Consume
     (P    : Pattern_Matcher;
      Data : String;
      W    : Span;
      PC   : Address;
      Pos  : Natural)
   with
     Ghost => Static,
     Pre   =>
       Within (Data, W, Pos)
       and then PC < P.Used
       and then Read (P.Code, PC + 1) >= 32,
     Post  =>
       (if Literal_Hit (P, Data, W, PC, Pos)
        then
          Same
            (From_PC (P, Data, W, PC, Pos),
             From_PC (P, Data, W, PC + 1, Pos + 1))
        else Same (From_PC (P, Data, W, PC, Pos), Miss));
   function Anchor
     (P : Pattern_Matcher; Data : String; PC : Address; Pos : Natural)
      return Boolean
   is (if Read (P.Code, PC + 1)
          in Opcode'Pos (Begin_Line) | Opcode'Pos (Begin_Data)
       then Pos = 0
       else Pos = Data'Length)
   with Inline;

   procedure Check_Anchor
     (P    : Pattern_Matcher;
      Data : String;
      W    : Span;
      PC   : Address;
      Pos  : Natural)
   with
     Ghost => Static,
     Pre   =>
       Within (Data, W, Pos)
       and then PC < P.Used
       and then (P.Flags and Multiple_Lines) = 0
       and then Read (P.Code, PC + 1) in Assertion_Tag,
     Post  =>
       (if Anchor (P, Data, PC, Pos)
        then
          Same
            (From_PC (P, Data, W, PC, Pos), From_PC (P, Data, W, PC + 1, Pos))
        else Same (From_PC (P, Data, W, PC, Pos), Miss));

   type Candidate is record
      Live     : Boolean;
      Position : Natural := 0;
      Certain  : Boolean := True;
   end record;

   --  A certain step preserves both success and failure. An uncertain
   --  step follows the first viable choice, so it preserves a success
   --  but a failure must still consider the remaining alternatives.
   function Refines
     (P        : Pattern_Matcher;
      Data     : String;
      W        : Span;
      Original : Verdict;
      PC       : Address;
      C        : Candidate) return Boolean
   is (if C.Live
       then
         Within (Data, W, C.Position)
         and then (declare
                     Tail : constant Verdict :=
                       From_PC (P, Data, W, PC, C.Position);
                   begin
                     (if C.Certain or Tail.Found then Same (Original, Tail)))
       else Same (Original, Miss))
   with Ghost => Static;

   function Advance
     (P     : Pattern_Matcher;
      Data  : String;
      W     : Span;
      PC    : Address;
      Pos   : Natural;
      H     : Instruction;
      After : Address) return Candidate
   with
     Inline,
     Pre  =>
       Within (Data, W, Pos)
       and then PC < P.Used
       and then Ordinary (H)
       and then H.Repeat.Low <= H.Repeat.High,
     Post =>
       (if Advance'Result.Live then Within (Data, W, Advance'Result.Position));
   pragma
     Precondition
       (Static =>
          H = Decode (P.Code, PC)
          and then After = Segments.Next (PC, P.Used, H));
   pragma
     Postcondition
       (Static =>
          Refines
            (P,
             Data,
             W,
             From_PC (P, Data, W, PC, Pos),
             After,
             Advance'Result));
end Spark_Regpat.Prefixes;
