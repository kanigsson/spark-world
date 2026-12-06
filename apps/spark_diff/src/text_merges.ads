with Merge_Paths; use Merge_Paths;
with Line_Alignments;

package Text_Merges
  with SPARK_Mode, Always_Terminates
is
   type Resolution is (Both, Take_Left, Take_Right, Conflict);
   function Resolve (Base, Left, Right : String) return Resolution
   is (if Left = Right
       then Both
       elsif Left = Base
       then Take_Right
       elsif Right = Base
       then Take_Left
       else Conflict);

   function Newline_If (Needed : Boolean) return String
   is (if Needed then [1 => ASCII.LF] else "");
   function Incomplete_Line (Text : String) return Boolean
   is (Text'Length > 0 and then Text (Text'Last) /= ASCII.LF);
   Left_Marker  : constant String := "<<<<<<< LEFT" & ASCII.LF;
   Base_Marker  : constant String := "||||||| BASE" & ASCII.LF;
   Separator    : constant String := "=======" & ASCII.LF;
   Right_Marker : constant String := ">>>>>>> RIGHT" & ASCII.LF;

   function Image (Base, Left, Right : String; At_BOL : Boolean) return String
   is (case Resolve (Base, Left, Right) is
         when Both | Take_Left => Left,
         when Take_Right       => Right,
         when Conflict         =>
           Newline_If (not At_BOL)
           & Left_Marker
           & Left
           & Newline_If (Incomplete_Line (Left))
           & Base_Marker
           & Base
           & Newline_If (Incomplete_Line (Base))
           & Separator
           & Right
           & Newline_If (Incomplete_Line (Right))
           & Right_Marker)
   with
     Pre  =>
       Base'Length <= Line_Alignments.Max_Bytes
       and then Left'Length <= Line_Alignments.Max_Bytes
       and then Right'Length <= Line_Alignments.Max_Bytes,
     Post =>
       Image'Result'Length <= Base'Length + Left'Length + Right'Length + 64;

   function Slice (Text : String; First, Last : Natural) return String
   is (Text (First + 1 .. Last))
   with
     Pre  =>
       Supported (Text) and then First <= Last and then Last <= Text'Length,
     Post => Slice'Result'Length = Last - First;

   type Output_State is record
      Bytes              : Natural;
      At_BOL, Conflicted : Boolean;
   end record;
   Empty : constant Output_State := (0, True, False);
   type Layout is array (Natural range <>) of Output_State;

   function Advance
     (Prior : Output_State; Base, Left, Right : String) return Output_State
   with
     Pre  =>
       Base'Length <= Line_Alignments.Max_Bytes
       and then Left'Length <= Line_Alignments.Max_Bytes
       and then Right'Length <= Line_Alignments.Max_Bytes
       and then Prior.Bytes
                <= Natural'Last
                   - (Base'Length + Left'Length + Right'Length + 64),
     Post =>
       Advance'Result.Bytes
       = Prior.Bytes + Image (Base, Left, Right, Prior.At_BOL)'Length
       and then Advance'Result.Conflicted
                = (Prior.Conflicted
                   or else Resolve (Base, Left, Right) = Conflict)
       and then Advance'Result.At_BOL
                = (if Image (Base, Left, Right, Prior.At_BOL)'Length = 0
                   then Prior.At_BOL
                   else
                     not Incomplete_Line
                           (Image (Base, Left, Right, Prior.At_BOL)));

   function Budget (P : Point; I : Natural) return Natural
   is (P.B + P.L + P.R + 64 * I)
   with Pre => I <= 2 * Line_Alignments.Max_Bytes + 1;

   function Within (Base, Left, Right : String; A, B : Point) return Boolean
   is (Supported (Base)
       and then Supported (Left)
       and then Supported (Right)
       and then Precedes (A, B)
       and then Precedes (B, (Base'Length, Left'Length, Right'Length)));

   function Fragment
     (Base, Left, Right : String; A, B : Point; At_BOL : Boolean) return String
   is (Image
         (Slice (Base, A.B, B.B),
          Slice (Left, A.L, B.L),
          Slice (Right, A.R, B.R),
          At_BOL))
   with
     Pre  => Within (Base, Left, Right, A, B),
     Post =>
       Fragment'Result'Length <= B.B - A.B + (B.L - A.L) + (B.R - A.R) + 64;

   function Decision
     (Base, Left, Right : String; A, B : Point) return Resolution
   is (Resolve
         (Slice (Base, A.B, B.B),
          Slice (Left, A.L, B.L),
          Slice (Right, A.R, B.R)))
   with Pre => Within (Base, Left, Right, A, B);

   function Step
     (Base, Left, Right : String; A, B : Point; Prior : Output_State)
      return Output_State
   is (Advance
         (Prior,
          Slice (Base, A.B, B.B),
          Slice (Left, A.L, B.L),
          Slice (Right, A.R, B.R)))
   with
     Pre  =>
       Within (Base, Left, Right, A, B)
       and then Prior.Bytes
                <= Natural'Last - (B.B - A.B + (B.L - A.L) + (B.R - A.R) + 64),
     Post =>
       Step'Result.Bytes
       = Prior.Bytes + Fragment (Base, Left, Right, A, B, Prior.At_BOL)'Length
       and then Step'Result.Conflicted
                = (Prior.Conflicted
                   or else Decision (Base, Left, Right, A, B) = Conflict);

   function Sized
     (Base, Left, Right : String; P : Path; Sizes : Layout) return Boolean
   is (Sizes'First = 0
       and then Sizes'Last = P'Last
       and then Sizes (0) = Empty
       and then (for all I in 1 .. P'Last =>
                   Sizes (I).Bytes <= Sizes (P'Last).Bytes
                   and then Sizes (I).Bytes <= Budget (P (I), I)
                   and then Sizes (I - 1).Bytes <= Budget (P (I - 1), I - 1)
                   and then Sizes (I)
                            = Step
                                (Base,
                                 Left,
                                 Right,
                                 P (I - 1),
                                 P (I),
                                 Sizes (I - 1))))
   with
     Pre =>
       Supported (Base)
       and then Supported (Left)
       and then Supported (Right)
       and then Covers (P, (Base'Length, Left'Length, Right'Length));

   function Measure (Base, Left, Right : String; P : Path) return Layout
   with
     Pre  =>
       Supported (Base)
       and then Supported (Left)
       and then Supported (Right)
       and then Covers (P, (Base'Length, Left'Length, Right'Length)),
     Post =>
       Sized (Base, Left, Right, P, Measure'Result)
       and then Measure'Result (P'Last).Conflicted
                = (for some I in 1 .. P'Last =>
                     Decision (Base, Left, Right, P (I - 1), P (I))
                     = Conflict);

   --  Read the output back from the last region to the first. Each step
   --  strips exactly the bytes spelled by the public rendering policy.
   function Prefix_Rendered
     (Base, Left, Right : String;
      P                 : Path;
      Sizes             : Layout;
      I                 : Natural;
      Output            : String) return Boolean
   is (if I = 0
       then Output'Length = 0
       else
         Sizes (I - 1).Bytes <= Output'Length
         and then Output (Sizes (I - 1).Bytes + 1 .. Output'Last)
                  = Fragment
                      (Base,
                       Left,
                       Right,
                       P (I - 1),
                       P (I),
                       Sizes (I - 1).At_BOL)
         and then Prefix_Rendered
                    (Base,
                     Left,
                     Right,
                     P,
                     Sizes,
                     I - 1,
                     Output (Output'First .. Sizes (I - 1).Bytes)))
   with
     Ghost,
     Subprogram_Variant => (Decreases => I),
     Pre                =>
       Supported (Base)
       and then Supported (Left)
       and then Supported (Right)
       and then Covers (P, (Base'Length, Left'Length, Right'Length))
       and then Sized (Base, Left, Right, P, Sizes)
       and then I <= P'Last
       and then Output'First = 1
       and then Output'Last = Sizes (I).Bytes;
   function Rendered
     (Base, Left, Right : String; P : Path; Sizes : Layout; Output : String)
      return Boolean
   is (Output'First = 1
       and then Output'Last = Sizes (Sizes'Last).Bytes
       and then Prefix_Rendered (Base, Left, Right, P, Sizes, P'Last, Output))
   with
     Ghost,
     Pre =>
       Supported (Base)
       and then Supported (Left)
       and then Supported (Right)
       and then Covers (P, (Base'Length, Left'Length, Right'Length))
       and then Sized (Base, Left, Right, P, Sizes);

   --  Every output byte belongs to the exact rendering of a region, in order.
   procedure Render
     (Base, Left, Right : String;
      P                 : Path;
      Sizes             : Layout;
      Output            : out String)
   with
     Pre  =>
       Supported (Base)
       and then Supported (Left)
       and then Supported (Right)
       and then Covers (P, (Base'Length, Left'Length, Right'Length))
       and then Sized (Base, Left, Right, P, Sizes)
       and then Output'First = 1
       and then Output'Last = Sizes (Sizes'Last).Bytes,
     Post => Rendered (Base, Left, Right, P, Sizes, Output);

   --  A client can pick any region of the completed output, including one
   --  adjacent to a conflict. Selecting a unilateral edit recovers the
   --  changed side exactly; identical replacements contribute one copy.
   procedure Lemma_Region
     (Base, Left, Right : String;
      P                 : Path;
      Sizes             : Layout;
      Output            : String;
      I                 : Positive)
   with
     Ghost,
     Pre  =>
       Supported (Base)
       and then Supported (Left)
       and then Supported (Right)
       and then Covers (P, (Base'Length, Left'Length, Right'Length))
       and then Sized (Base, Left, Right, P, Sizes)
       and then Rendered (Base, Left, Right, P, Sizes, Output)
       and then I <= P'Last,
     Post =>
       (declare
          B     : constant String := Slice (Base, P (I - 1).B, P (I).B);
          L     : constant String := Slice (Left, P (I - 1).L, P (I).L);
          R     : constant String := Slice (Right, P (I - 1).R, P (I).R);
          Bytes : constant String :=
            Output (Sizes (I - 1).Bytes + 1 .. Sizes (I).Bytes);
        begin
          (if L = B then Bytes = R)
          and then (if R = B or else L = R then Bytes = L)
          and then Bytes = Image (B, L, R, Sizes (I - 1).At_BOL));

   type Merge_Result (Length : Natural) is record
      Conflicted : Boolean;
      Bytes      : String (1 .. Length);
   end record;

   function Finish
     (Base, Left, Right : String; P : Path; Sizes : Layout) return Merge_Result
   with
     Pre  =>
       Supported (Base)
       and then Supported (Left)
       and then Supported (Right)
       and then Covers (P, (Base'Length, Left'Length, Right'Length))
       and then Sized (Base, Left, Right, P, Sizes),
     Post =>
       Finish'Result.Conflicted = Sizes (P'Last).Conflicted
       and then Rendered (Base, Left, Right, P, Sizes, Finish'Result.Bytes);

   function Matches_Plan
     (Base, Left, Right : String; P : Path; Actual : Merge_Result)
      return Boolean
   is (declare
         Sizes : constant Layout := Measure (Base, Left, Right, P);
       begin
         Actual.Conflicted
         = (for some I in 1 .. P'Last =>
              Decision (Base, Left, Right, P (I - 1), P (I)) = Conflict)
         and then Rendered (Base, Left, Right, P, Sizes, Actual.Bytes))
   with
     Ghost,
     Pre =>
       Supported (Base)
       and then Supported (Left)
       and then Supported (Right)
       and then Covers (P, (Base'Length, Left'Length, Right'Length));

   function Merge_Path
     (Base, Left, Right : String; P : Path) return Merge_Result
   is (Finish (Base, Left, Right, P, Measure (Base, Left, Right, P)))
   with
     Pre  =>
       Supported (Base)
       and then Supported (Left)
       and then Supported (Right)
       and then Covers (P, (Base'Length, Left'Length, Right'Length)),
     Post => Matches_Plan (Base, Left, Right, P, Merge_Path'Result);

   function Merge (Base, Left, Right : String) return Merge_Result
   is (if Left = Right or else Base = Right
       then (Left'Length, False, Left)
       elsif Base = Left
       then (Right'Length, False, Right)
       else Merge_Path (Base, Left, Right, Plan (Base, Left, Right)))
   with
     Pre  =>
       Supported (Base) and then Supported (Left) and then Supported (Right),
     Post =>
       (if Left = Right or else Base = Right
        then not Merge'Result.Conflicted and then Merge'Result.Bytes = Left
        elsif Base = Left
        then not Merge'Result.Conflicted and then Merge'Result.Bytes = Right
        else
          Matches_Plan
            (Base, Left, Right, Plan (Base, Left, Right), Merge'Result));
end Text_Merges;
