with Spark_Regpat.Compiler;
with Spark_Regpat.Codec;
with Pattern_Bytes;
with Regpat_Syntax; use Regpat_Syntax;

private package Spark_Regpat.Atoms
  with SPARK_Mode, Preelaborate, Always_Terminates
is
   --  Half-open, zero-based ranges avoid forming Data'Last + 1.
   --  A reversed interval is absent. Equal endpoints denote an empty match.
   type Span is record
      Lo : Natural := 1;
      Hi : Natural := 0;
   end record;
   None : constant Span := (1, 0);

   function Origin (Data : String) return Positive
   is (Positive'Max (1, Data'First))
   with Inline;
   function Window
     (Data : String; Data_First : Integer; Data_Last : Positive) return Span
   is (if Data_Last < Origin (Data) - 1
       then None
       else
         (Lo =>
            (if Data_First <= Origin (Data)
             then 0
             else Data_First - Origin (Data)),
          Hi =>
            (if Data_Last >= Data'Last
             then Data'Length
             else Data_Last - (Origin (Data) - 1))))
   with Post => Window'Result.Hi <= Data'Length;

   function Within (Data : String; W : Span; Pos : Natural) return Boolean
   is (W.Hi <= Data'Length and Pos in W.Lo .. W.Hi)
   with Inline;

   type Atom is record
      PC    : Address;
      H     : Instruction;
      Saved : Span;
   end record;
   function Width (A : Atom) return Natural
   is (case A.H.Op is
         when Literal .. Not_Word => 1,
         when Reference           =>
           (if A.Saved.Lo <= A.Saved.Hi then A.Saved.Hi - A.Saved.Lo else 0),
         when others              => 0)
   with Inline;

   --  One transition can read a saved capture but cannot modify it.
   function Accepts
     (P : Pattern_Matcher; A : Atom; Data : String; W : Span; Pos : Natural)
      return Boolean
   with
     Pre  => Within (Data, W, Pos),
     Inline,
     Post => (if Accepts'Result then Width (A) <= W.Hi - Pos);

   pragma
     Postcondition
       (Static =>
          (if A.H.Op = Literal
           then
             Accepts'Result
             = (Pos < W.Hi
                and then Pattern_Bytes.Fold
                           (Pattern_Bytes.Byte (Data, Pos), Caseless (P.Flags))
                         = A.H.Arg)));
   pragma
     Postcondition
       (Static =>
          (if A.H.Op = Class
           then
             Accepts'Result
             = (Pos < W.Hi
                and then Codec.Member
                           (P.Code,
                            A.PC,
                            A.H,
                            Pattern_Bytes.Byte (Data, Pos)))));
   pragma
     Postcondition
       (Static =>
          (if A.H.Op = Begin_Data
             or else (A.H.Op = Begin_Line and (P.Flags and Multiple_Lines) = 0)
           then Accepts'Result = (Pos = 0)));

   pragma
     Postcondition
       (Static =>
          (if A.H.Op = End_Data
             or else (A.H.Op = End_Line and (P.Flags and Multiple_Lines) = 0)
           then Accepts'Result = (Pos = Data'Length)));

   function Limit (A : Atom; W : Span; Base : Natural) return Natural
   is (if A.H.Repeat.High = Unlimited then W.Hi - Base else A.H.Repeat.High)
   with Pre => Base <= W.Hi, Inline;

   --  No wraparound, even before a proposed count has been checked
   --  against the data window. All operands are at most 2**31 - 1.
   subtype Wide is Long_Long_Integer;
   function Endpoint (Base, Count, Step : Natural) return Wide
   is (Wide (Base) + Wide (Count) * Wide (Step))
   with Inline;

   function Greedy_Count
     (P : Pattern_Matcher; A : Atom; Data : String; W : Span; Base : Natural)
      return Natural
   with
     Pre  => Within (Data, W, Base) and Width (A) > 0,
     Post =>
       (Static =>
          (declare
             N : constant Natural := Greedy_Count'Result;
             D : constant Positive := Width (A);
           begin
             N <= Limit (A, W, Base)
             and then Endpoint (Base, N, D) <= Wide (W.Hi)
             and then (for all I in 0 .. N - 1 =>
                         Endpoint (Base, I, D) <= Wide (W.Hi)
                         and then Accepts
                                    (P,
                                     A,
                                     Data,
                                     W,
                                     Natural (Endpoint (Base, I, D))))
             and then (N = Limit (A, W, Base)
                       or else not Accepts
                                     (P,
                                      A,
                                      Data,
                                      W,
                                      Natural (Endpoint (Base, N, D))))));

   pragma
     Postcondition
       (Static =>
          (if Greedy_Count'Result > 0 then Accepts (P, A, Data, W, Base)));

   --  Candidate endpoints form an arithmetic progression. A lazy
   --  multiplier reverses the preference between these same candidates.
   type Progression is record
      Bounds : Span;
      Step   : Positive;
   end record;
   function Choices
     (P : Pattern_Matcher; A : Atom; Data : String; W : Span; Base : Natural)
      return Progression
   with
     Pre  => Within (Data, W, Base) and then A.H.Repeat.Low <= A.H.Repeat.High,
     Post =>
       (if Choices'Result.Bounds /= None
        then
          Choices'Result.Bounds.Lo in Base .. Choices'Result.Bounds.Hi
          and then Choices'Result.Bounds.Hi <= W.Hi
          and then (if A.H.Op /= Reference then Choices'Result.Step = 1));
   pragma
     Postcondition
       (Static =>
          (if Width (A) = 0
           then
             Choices'Result.Bounds
             = (if A.H.Repeat.Low = 0 or else Accepts (P, A, Data, W, Base)
                then Span'(Base, Base)
                else None)
           else
             (declare
                N : constant Natural := Greedy_Count (P, A, Data, W, Base);
                D : constant Positive := Width (A);
              begin
                (if N < A.H.Repeat.Low
                 then Choices'Result.Bounds = None
                 else
                   Choices'Result.Step = D
                   and then Wide (Choices'Result.Bounds.Lo)
                            = Endpoint (Base, A.H.Repeat.Low, D)
                   and then Wide (Choices'Result.Bounds.Hi)
                            = Endpoint (Base, N, D)))));
   pragma
     Postcondition
       (Static =>
          (if A.H.Repeat.Low > 0 and then not Accepts (P, A, Data, W, Base)
           then Choices'Result.Bounds = None));
   pragma
     Postcondition
       (Static =>
          (if Width (A) = 0 or Choices'Result.Bounds = None
           then Choices'Result.Step = 1));

   --  A plain atom has either no endpoint or precisely one.
   function Endpoints
     (P : Pattern_Matcher; A : Atom; Data : String; W : Span; Base : Natural)
      return Progression
   with
     Pre  => Within (Data, W, Base) and then A.H.Repeat.Low <= A.H.Repeat.High,
     Inline,
     Post =>
       (if Endpoints'Result.Bounds /= None
        then
          Endpoints'Result.Bounds.Lo in Base .. Endpoints'Result.Bounds.Hi
          and then Endpoints'Result.Bounds.Hi <= W.Hi
          and then (if A.H.Op /= Reference then Endpoints'Result.Step = 1));
   pragma
     Postcondition
       (Static =>
          (if A.H.Repeat /= Once
           then Endpoints'Result = Choices (P, A, Data, W, Base)
           elsif Accepts (P, A, Data, W, Base)
           then Endpoints'Result.Bounds = (Base + Width (A), Base + Width (A))
           else Endpoints'Result.Bounds = None));
   pragma
     Postcondition
       (Static =>
          (if A.H.Repeat.Low > 0 and then not Accepts (P, A, Data, W, Base)
           then Endpoints'Result.Bounds = None));
   pragma
     Postcondition
       (Static => (if A.H.Repeat = Once then Endpoints'Result.Step = 1));

   procedure Same_Endpoints
     (L, R : Pattern_Matcher; A : Atom; Data : String; W : Span; Pos : Natural)
   with
     Ghost => Static,
     Pre   =>
       Compiler.Equivalent (L, R)
       and then Within (Data, W, Pos)
       and then A.H.Repeat.Low <= A.H.Repeat.High,
     Post  => Endpoints (L, A, Data, W, Pos) = Endpoints (R, A, Data, W, Pos);
end Spark_Regpat.Atoms;
