--  Positions are in the original document. Each edit consumes the next
--  Size characters of a shared payload. Coincident insertions are emitted
--  in proposal order. There can be at most Max descriptors in one batch.

package Editing.Splices
  with SPARK_Mode, Always_Terminates
is
   type Edit is record
      From, Stop : Position;
      Size       : Length;
   end record;
   subtype Index is Positive range 1 .. Max;
   type List is array (Index range <>) of Edit;

   --  A prefix consumes Source(1 .. Next-1) and Data's first Used
   --  characters and emits Written characters. Only endpoints that have
   --  left the unconsumed suffix have a final mapping.
   type Progress is record
      OK            : Boolean := True;
      Changed       : Boolean := False;
      Next          : Position := 1;
      Written, Used : Length := 0;
      Mapped        : Selection;
   end record;
   Invalid : constant Progress := (OK => False, others => <>);
   function Fits
     (A : Progress; E : Edit; N, Available : Natural) return Boolean
   is (A.OK
       and then A.Next <= E.From
       and then E.From <= E.Stop
       and then E.Stop <= N + 1
       and then A.Used + E.Size <= Integer'Min (Available, Max)
       and then A.Written + (E.From - A.Next) + E.Size <= Max)
   with Pre => N <= Max;

   --  Unchanged characters keep their offset in the gap. An endpoint
   --  inside a replacement lands on its first character (the successor
   --  for deletion). Insertions precede the character at their position.
   function Map_Point
     (P, Prior : Position; A : Progress; E : Edit; Final : Boolean)
      return Position
   is (if P < A.Next or else (P >= E.Stop and not Final)
       then Prior
       else A.Written + 1 + (Integer'Min (P, E.From) - A.Next))
   with
     Pre  =>
       A.Next <= E.From
       and A.Written + (E.From - A.Next) + E.Size <= Max
       and Prior <= A.Written + 1,
     Post => Map_Point'Result <= A.Written + (E.From - A.Next) + E.Size + 1;

   function Step
     (A         : Progress;
      E         : Edit;
      N         : Length;
      S         : Selection;
      Available : Natural;
      Final     : Boolean) return Progress
   is (if not Fits (A, E, N, Available) or else (Final and A.Used /= Available)
       then Invalid
       else
         (True,
          A.Changed or E.From /= E.Stop or E.Size /= 0,
          E.Stop,
          A.Written + (E.From - A.Next) + E.Size,
          A.Used + E.Size,
          (Map_Point (S.Anchor, A.Mapped.Anchor, A, E, Final),
           Map_Point (S.Head, A.Mapped.Head, A, E, Final))))
   with
     Pre  => Last (A.Mapped) <= A.Written + 1,
     Post => Last (Step'Result.Mapped) <= Step'Result.Written + 1;

   --  A final empty splice copies the tail and maps the virtual EOF cell.
   function Part (Edits : List; N : Length; K : Positive) return Edit
   is (if K > Edits'Length
       then (N + 1, N + 1, 0)
       else Edits (Edits'First + (K - 1)));

   function Fold
     (Edits : List; N : Length; S : Selection; Available, K : Natural)
      return Progress
   is (if K = 0
       then (others => <>)
       else
         Step
           (Fold (Edits, N, S, Available, K - 1),
            Part (Edits, N, K),
            N,
            S,
            Available,
            K > Edits'Length))
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => K),
     Pre                => K <= Edits'Length + 1,
     Post               =>
       Last (Fold'Result.Mapped) <= Fold'Result.Written + 1;

   function Chunk
     (Data : Wide_Wide_String; Used, Count : Length) return Wide_Wide_String
   is (if Count = 0
       then ""
       else Data (Data'First + Used .. Data'First - 1 + Used + Count))
   with
     Pre  => Used + Count <= Data'Length,
     Post => Chunk'Result'Length = Count;

   --  Exact simultaneous result. Strip the last replacement and the
   --  untouched gap before it and specify the remaining prefix recursively.
   function Exact
     (Source, Data, Output : Wide_Wide_String;
      Edits                : List;
      S                    : Selection;
      K                    : Natural) return Boolean
   is (if K = 0
       then Output'Length = 0
       else
         (declare
            A   : constant Progress :=
              Fold (Edits, Source'Length, S, Data'Length, K - 1);
            E   : constant Edit := Part (Edits, Source'Length, K);
            Mid : constant Integer := A.Written + E.From - A.Next;
          begin
            Fits (A, E, Source'Length, Data'Length)
            and then Output'Length = Mid + E.Size
            and then Output (A.Written + 1 .. Mid)
                     = Source (A.Next .. E.From - 1)
            and then Output (Mid + 1 .. Output'Last)
                     = Chunk (Data, A.Used, E.Size)
            and then Exact
                       (Source,
                        Data,
                        Output (Output'First .. A.Written),
                        Edits,
                        S,
                        K - 1)))
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => K),
     Pre                =>
       K <= Edits'Length + 1
       and Source'First = 1
       and Source'Length <= Max
       and Output'First = 1;

   --  An accepted in-place replacement has the same logical text as
   --  the corresponding batch. Commands choose their own cursor policy.
   procedure Single
     (Old, B     : Text;
      Before, N  : Length;
      S          : Selection;
      From, Stop : Position;
      Item       : Wide_Wide_String)
   with
     Ghost => Static,
     Pre   =>
       (From <= Stop and Stop <= Before + 1 and Item'Length <= Max)
       and then Replaced (Old, B, Before, N, From, Stop, Item),
     Post  =>
       (declare
          Edits : constant List := [(From, Stop, Item'Length)];
          A     : constant Progress := Fold (Edits, Before, S, Item'Length, 2);
        begin
          A.OK
          and A.Written = N
          and Exact (Model (Old, Before), Item, Model (B, N), Edits, S, 2));

   procedure Prepare
     (B      : Text;
      N      : Length;
      S      : Selection;
      Edits  : List;
      Data   : Wide_Wide_String;
      Target : out Text;
      A      : out Progress)
   with
     Pre  => Last (S) <= N + 1,
     Post =>
       (Runtime => Last (A.Mapped) <= A.Written + 1,
        Static  =>
          A = Fold (Edits, N, S, Data'Length, Edits'Length + 1)
          and then (if A.OK
                    then
                      Exact
                        (Model (B, N),
                         Data,
                         Model (Target, A.Written),
                         Edits,
                         S,
                         Edits'Length + 1)));
end Editing.Splices;
