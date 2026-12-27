with Ada.Command_Line;
with Merge_Prefixes;
with Ada.Containers.Ordered_Maps;
with Ada.Containers.Vectors;
with Ada.Text_IO;
with Ada.Unchecked_Deallocation;
with Diff_Text;
with Line_Correspondence;
with Line_Query;
with Merge_Cuts;
with Merge_Paths; use Merge_Paths;
with Spark_Diffs; use Spark_Diffs;
with Text_File_IO;
with Text_Lines;
with Text_Merges;
with Unified_Diff_Output;

package body Merge_Analysis is
   --  Increasing the work budget must not permit unbounded retention.
   --  Use powers of two so a full vector never needs to double again.
   --  On GNAT the two link vectors then take at most 96 + 160 MiB.
   Max_Vertices : constant := 2**20;
   Max_States   : constant := 2**20;
   Max_Links    : constant := 2**23;

   --  One vertex per possible keep. An alignment chooses exactly one
   --  vertex of each rank, increasing strictly in both coordinates.
   type Vertex is record
      X, Y, Rank, Sibling : Natural;
   end record;
   package Vertices is new Ada.Containers.Vectors (Natural, Vertex);
   package Indices is new Ada.Containers.Vectors (Natural, Natural);
   type Graph is record
      Nodes    : Vertices.Vector;
      Head     : Indices.Vector;
      Distance : Natural;
   end record;

   procedure Build (Base, Side : String; G : out Graph; Limit : Positive) is
      Symbols : Diff_Text.Dictionary;
      A, B    : Diff_Text.Sequence_Access;
      procedure Free is new
        Ada.Unchecked_Deallocation (Sequence, Diff_Text.Sequence_Access);
      Empty   : Script (1 .. 0);
      Tails   : Indices.Vector;

      procedure Add (I, J : Positive) is
         Lo  : Positive := 1;
         Hi  : Positive := Tails.Last_Index + 1;
         Mid : Positive;
      begin
         if G.Nodes.Last_Index >= Natural'Min (Limit, Max_Vertices - 1) then
            raise Constraint_Error with "unresolved (keep limit)";
         end if;
         while Lo < Hi loop
            Mid := (Lo + Hi) / 2;
            if Tails (Mid) < J then
               Lo := Mid + 1;
            else
               Hi := Mid;
            end if;
         end loop;
         if Lo > Tails.Last_Index then
            Tails.Append (J);
            G.Head.Append (0);
         else
            Tails.Replace_Element (Lo, J);
         end if;
         G.Nodes.Append (Vertex'(I, J, Lo, G.Head (Lo)));
         G.Head.Replace_Element (Lo, G.Nodes.Last_Index);
      end Add;

      --  Descending columns prevent two matches on one row from
      --  extending each other in the increasing-subsequence recurrence.
      procedure Visit (I : Positive; Row : Line_Correspondence.Choices) is
      begin
         for J in reverse Row'Range loop
            if Row (J).Keep then
               Add (I, J);
            end if;
         end loop;
      end Visit;
   begin
      G.Nodes.Append (Vertex'(0, 0, 0, 0));
      G.Head.Append (0);
      Tails.Append (0);
      Diff_Text.Intern_Pair (Base, Side, Symbols, A, B);
      Line_Query (A.all, B.all, 0, -1, Empty, G.Distance, False, Visit'Access);
      if 2 * Tails.Last_Index + G.Distance /= A'Length + B'Length then
         raise Program_Error with "alignment rank mismatch";
      end if;
      Add (A'Length + 1, B'Length + 1);
      Free (A);
      Free (B);
   end Build;

   --  At gap G the cursor either points to a keep at G (choose a
   --  successor) or to a pending keep beyond G. In the latter case
   --  the opening cut has passed. Only the closing cut can matter,
   --  so different predecessors share one state.
   type State is record
      L, R   : Natural := 0;
      Last   : Point := Origin;
      --  In explanation mode, matching prefixes with different lengths
      --  must stay distinct even if the alignments have rejoined.
      Offset : Natural := 0;
   end record;

   function "<" (A, B : State) return Boolean is
      type Key is array (1 .. 6) of Natural;
      function Fields (S : State) return Key
      is ([S.L, S.R, S.Last.B, S.Last.L, S.Last.R, S.Offset]);
   begin
      return Fields (A) < Fields (B);
   end "<";

   --  Separate back links for the chosen matches and for clean output
   --  bytes. Equal outputs may have completely different fragmentations.
   type Step is record
      Prior, L, R : Natural;
   end record;
   package Steps is new Ada.Containers.Vectors (Positive, Step);
   type Piece is record
      Prior, First, Last, Total : Natural;
      Is_Left                   : Boolean;
   end record;
   package Pieces is new Ada.Containers.Vectors (Positive, Piece);
   type Witness is record
      Path, Text : Natural := 0;
      Exists     : Boolean := False;
   end record;
   subtype Path_Count is Long_Long_Integer range 0 .. Long_Long_Integer'Last;
   --  Future choices depend only on State. Appending the same suffix to
   --  two distinct clean prefixes keeps them distinct. A conflict is
   --  irreversible. See experiments/sequence_diff/lean/Merge.lean.
   type Summary is record
      First, Second, Bad : Witness;
      Paths              : Path_Count := 0;
   end record;
   package States is new Ada.Containers.Ordered_Maps (State, Summary);

   procedure Analyze
     (Base, Left, Right : String;
      Select_Path       : Selection;
      Show              : Output;
      Limit             : Positive;
      Mode              : Operation;
      Candidate         : String)
   is
      B                       : constant Text_Lines.Boundaries := Lines (Base);
      L                       : constant Text_Lines.Boundaries := Lines (Left);
      R                       : constant Text_Lines.Boundaries :=
        Lines (Right);
      LG, RG                  : Graph;
      Trace                   : Steps.Vector;
      Text                    : Pieces.Vector;
      Current, Following      : States.Map;
      Work, Transitions, Peak : Natural := 0;
      Answer                  : Summary;
      Longest                 : Natural := 0;

      procedure Impossible is
      begin
         Ada.Command_Line.Set_Exit_Status (1);
         if Show = Merged then
            Ada.Text_IO.Put_Line
              ("impossible at byte" & Positive'Image (Longest + 1));
         end if;
      end Impossible;

      function Size (Id : Natural) return Natural
      is (if Id = 0 then 0 else Text (Id).Total);

      function Equal (X, Y : Natural) return Boolean is
         I : Natural := X;
         J : Natural := Y;
         N : Natural := Size (X);
         --  Compare suffixes down to a common ancestor, regardless of
         --  whether both paths emitted those bytes at the same cuts.
         function Part (P : Piece; Stop : Natural) return String is
            Last  : constant Positive := P.Last - (P.Total - N);
            First : constant Positive := Last - (N - Stop) + 1;
         begin
            return
              (if P.Is_Left
               then Left (First .. Last)
               else Right (First .. Last));
         end Part;
      begin
         if N /= Size (Y) then
            return False;
         end if;
         while I /= J loop
            declare
               A    : constant Piece := Text (I);
               D    : constant Piece := Text (J);
               Stop : constant Natural :=
                 Natural'Max
                   (A.Total - (A.Last - A.First),
                    D.Total - (D.Last - D.First));
            begin
               if Part (A, Stop) /= Part (D, Stop) then
                  return False;
               end if;
               N := Stop;
               if N = A.Total - (A.Last - A.First) then
                  I := A.Prior;
               end if;
               if N = D.Total - (D.Last - D.First) then
                  J := D.Prior;
               end if;
            end;
         end loop;
         return True;
      end Equal;

      procedure Spend is
      begin
         if Work = Limit then
            raise Constraint_Error with "unresolved (search limit)";
         end if;
         Work := Work + 1;
      end Spend;

      procedure Choices
        (G           : Graph;
         Cursor, Gap : Natural;
         Visit       : access procedure (Id : Positive))
      is
         Prev : constant Vertex := G.Nodes (Cursor);
         I    : Natural;
      begin
         if Prev.X > Gap then
            Visit (Cursor);
            return;
         end if;
         I := G.Head (Prev.Rank + 1);
         while I /= 0 loop
            Spend;
            declare
               V : constant Vertex := G.Nodes (I);
            begin
               if V.X > Prev.X and then V.Y > Prev.Y then
                  Visit (I);
               end if;
               I := V.Sibling;
            end;
         end loop;
      end Choices;

      procedure Extend
        (Gap : Natural; S : State; Old : Summary; I, J : Positive)
      is
         --  Zero stands in for the forgotten predecessor. In that
         --  case 0 < Gap and only the next vertex determines the cut.
         LP         : constant Vertex := LG.Nodes (if I = S.L then 0 else S.L);
         RP         : constant Vertex := RG.Nodes (if J = S.R then 0 else S.R);
         LN         : constant Vertex := LG.Nodes (I);
         RN         : constant Vertex := RG.Nodes (J);
         Keep_L     : constant Boolean := LN.X = Gap + 1;
         Keep_R     : constant Boolean := RN.X = Gap + 1;
         Next       : State := (I, J, S.Last, S.Offset);
         Compatible : Boolean := True;
         type Segment is record
            First, Last : Natural;
            Is_Left     : Boolean;
         end record;
         Parts      : array (1 .. 2) of Segment;
         Length     : Natural := 0;
         Failed     : Boolean := False;

         procedure Cut (After : Boolean) is
            LC : constant Merge_Cuts.Cut :=
              Merge_Cuts.Gap_Value
                (LP.Rank, Gap, LP.X, LP.Y, LN.X - 1, LN.Y - 1, After);
            RC : constant Merge_Cuts.Cut :=
              Merge_Cuts.Gap_Value
                (RP.Rank, Gap, RP.X, RP.Y, RN.X - 1, RN.Y - 1, After);
            A  : constant Point := Next.Last;
            Z  : constant Point := (B (Gap), L (LC.Position), R (RC.Position));
         begin
            if not Compatible
              or else not LC.Enabled
              or else not RC.Enabled
              or else A = Z
            then
               return;
            end if;
            Next.Last := Z;
            if Mode = Explain then
               declare
                  Part : constant String :=
                    Text_Merges.Fragment
                      (Base,
                       Left,
                       Right,
                       A,
                       Z,
                       Next.Offset = 0
                       or else Candidate (Next.Offset) = ASCII.LF);
                  N    : constant Natural :=
                    Merge_Prefixes.Common (Candidate, Next.Offset, Part);
               begin
                  Next.Offset := Next.Offset + N;
                  Longest := Natural'Max (Longest, Next.Offset);
                  Compatible := N = Part'Length;
               end;
            end if;
            case Text_Merges.Decision (Base, Left, Right, A, Z) is
               when Text_Merges.Conflict                     =>
                  Failed := True;

               when Text_Merges.Both | Text_Merges.Take_Left =>
                  if A.L < Z.L then
                     Length := Length + 1;
                     Parts (Length) := (A.L, Z.L, True);
                  end if;

               when Text_Merges.Take_Right                   =>
                  if A.R < Z.R then
                     Length := Length + 1;
                     Parts (Length) := (A.R, Z.R, False);
                  end if;
            end case;
         end Cut;

         Position : States.Cursor;
         Inserted : Boolean;

         procedure Collect (Key : State; Dest : in out Summary) is
            pragma Unreferenced (Key);

            procedure Add (W : Witness; Bad : Boolean) is
               T    : Natural := W.Text;
               Path : Natural := W.Path;
            begin
               if not W.Exists
                 or else (if Bad then Dest.Bad.Exists else Dest.Second.Exists)
               then
                  return;
               end if;
               if Mode = Explain then
                  if not Bad and then Dest.First.Exists then
                     return;
                  end if;
               elsif not Bad then
                  for P of Parts (1 .. Length) loop
                     if Text.Last_Index = Max_Links then
                        raise Constraint_Error
                          with "unresolved (output storage limit)";
                     end if;
                     Text.Append
                       (Piece'
                          (T,
                           P.First,
                           P.Last,
                           Size (T) + P.Last - P.First,
                           P.Is_Left));
                     T := Text.Last_Index;
                  end loop;
                  if Dest.First.Exists and then Equal (Dest.First.Text, T) then
                     return;
                  end if;
               end if;
               if Gap < B'Last and then (Keep_L or Keep_R) then
                  if Trace.Last_Index = Max_Links then
                     raise Constraint_Error
                       with "unresolved (trace storage limit)";
                  end if;
                  Trace.Append
                    (Step'
                       (Path,
                        (if Keep_L then I else 0),
                        (if Keep_R then J else 0)));
                  Path := Trace.Last_Index;
               end if;
               if Bad then
                  Dest.Bad := (Path, 0, True);
               elsif Dest.First.Exists then
                  Dest.Second := (Path, T, True);
               else
                  Dest.First := (Path, T, True);
               end if;
            end Add;
         begin
            Dest.Paths :=
              Dest.Paths
              + Path_Count'Min (Old.Paths, Path_Count'Last - Dest.Paths);
            Add (Old.Bad, True);
            Add (Old.First, Failed);
            Add (Old.Second, Failed);
         end Collect;
      begin
         Spend;
         Transitions := Transitions + 1;
         --  Conflict is absorbing. Once every path here has failed,
         --  no further output comparison is necessary.
         if Mode = Explain or else Old.First.Exists then
            Cut (False);
            Cut (True);
         end if;
         if not Compatible
           or else (Mode = Explain
                    and then Gap = B'Last
                    and then Next.Offset /= Candidate'Length)
         then
            return;
         end if;
         if Gap = B'Last
           or else (Mode /= Explain
                    and then (Failed or else not Old.First.Exists))
         then
            Next.Last := Origin;
         end if;
         Following.Insert (Next, Summary'(others => <>), Position, Inserted);
         if Natural (Following.Length) > Max_States then
            raise Constraint_Error with "unresolved (state limit)";
         end if;
         Following.Update_Element (Position, Collect'Access);
      end Extend;

      procedure Advance (Gap : Natural; S : State; Old : Summary) is
         procedure On_Left (I : Positive) is
            procedure On_Right (J : Positive) is
            begin
               Extend (Gap, S, Old, I, J);
            end On_Right;
         begin
            Choices (RG, S.R, Gap, On_Right'Access);
         end On_Left;
      begin
         Choices (LG, S.L, Gap, On_Left'Access);
      end Advance;

      procedure Patch (Side : String; Pairs : Matches; Distance : Natural) is
         Symbols : Diff_Text.Dictionary;
         A, T    : Diff_Text.Sequence_Access;
         procedure Free is new
           Ada.Unchecked_Deallocation (Sequence, Diff_Text.Sequence_Access);
      begin
         Diff_Text.Intern_Pair (Base, Side, Symbols, A, T);
         declare
            S    : Script (1 .. A'Length + T'Length);
            Last : Natural;
         begin
            From_Matches (A.all, T.all, Pairs, S, Last);
            if not Describes (A.all, T.all, S (1 .. Last))
              or else Edit_Cost (S (1 .. Last)) /= Distance
            then
               raise Program_Error with "invalid alignment witness";
            end if;
            declare
               Proposal : constant String :=
                 Diff_Text.Proposal
                   (S (1 .. Last), Symbols, "base", "side", 3);
            begin
               if Unified_Diff_Output.Render (Base, Side, Proposal) /= Proposal
               then
                  raise Program_Error with "cannot render alignment witness";
               end if;
               Text_File_IO.Print (Proposal);
            end;
         end;
         Free (A);
         Free (T);
      end Patch;

      --  A positive answer only needs one pair. Try the ordinary merge
      --  before allocating correspondence tables for a wider search.
      function Explain_Default return Boolean is
         LM     : constant Matches := Alignment (Base, Left, B, L);
         RM     : constant Matches := Alignment (Base, Right, B, R);
         Result : constant Text_Merges.Merge_Result :=
           Text_Merges.Merge_Path
             (Base,
              Left,
              Right,
              Join
                (B,
                 L,
                 R,
                 Gaps (LM, B'Last, L'Last),
                 Gaps (RM, B'Last, R'Last)));
      begin
         if Result.Bytes /= Candidate then
            return False;
         end if;
         case Show is
            when Left_Patch  =>
               Patch (Left, LM, B'Last + L'Last - 2 * LM'Length);

            when Right_Patch =>
               Patch (Right, RM, B'Last + R'Last - 2 * RM'Length);

            when Merged      =>
               Ada.Text_IO.Put_Line
                 (if Result.Conflicted
                  then "explained conflict"
                  else "explained clean");
         end case;
         return True;
      end Explain_Default;

      procedure Replay (W : Witness; Bad : Boolean := False) is
         LM : Matches (1 .. LG.Head.Last_Index - 1);
         RM : Matches (1 .. RG.Head.Last_Index - 1);
         Id : Natural := W.Path;
         procedure Record_Keep (G : Graph; K : Natural; Pairs : in out Matches)
         is
         begin
            if K /= 0 then
               declare
                  V : constant Vertex := G.Nodes (K);
               begin
                  Pairs (V.Rank) := (V.X, V.Y);
               end;
            end if;
         end Record_Keep;
      begin
         if not W.Exists then
            raise Constraint_Error with "no such witness";
         end if;
         while Id /= 0 loop
            declare
               Item : constant Step := Trace (Id);
            begin
               Record_Keep (LG, Item.L, LM);
               Record_Keep (RG, Item.R, RM);
               Id := Item.Prior;
            end;
         end loop;
         case Show is
            when Left_Patch  =>
               Patch (Left, LM, LG.Distance);

            when Right_Patch =>
               Patch (Right, RM, RG.Distance);

            when Merged      =>
               declare
                  Result : constant Text_Merges.Merge_Result :=
                    Text_Merges.Merge_Path
                      (Base,
                       Left,
                       Right,
                       Join
                         (B,
                          L,
                          R,
                          Gaps (LM, B'Last, L'Last),
                          Gaps (RM, B'Last, R'Last)));
                  T      : Natural := W.Text;
               begin
                  if Mode = Explain then
                     if Result.Bytes /= Candidate
                       or else Bad /= Result.Conflicted
                     then
                        raise Program_Error with "explanation replay mismatch";
                     end if;
                     Ada.Text_IO.Put_Line
                       (if Bad
                        then "explained conflict"
                        else "explained clean");
                     return;
                  end if;
                  if Result.Conflicted /= (Select_Path = Conflict)
                    or else (not Result.Conflicted
                             and then Result.Length /= Size (T))
                  then
                     raise Program_Error with "merge replay mismatch";
                  end if;
                  while T /= 0 loop
                     declare
                        P     : constant Piece := Text (T);
                        Bytes : String renames
                          Result.Bytes (Size (P.Prior) + 1 .. P.Total);
                     begin
                        if (if P.Is_Left
                            then Bytes /= Left (P.First + 1 .. P.Last)
                            else Bytes /= Right (P.First + 1 .. P.Last))
                        then
                           raise Program_Error with "output replay mismatch";
                        end if;
                        T := P.Prior;
                     end;
                  end loop;
                  Text_File_IO.Print (Result.Bytes);
               end;
         end case;
      end Replay;
   begin
      if Base = Left or else Base = Right or else Left = Right then
         if Mode = Explain then
            declare
               Actual : constant String :=
                 (if Base = Left then Right else Left);
            begin
               Longest := Merge_Prefixes.Common (Candidate, 0, Actual);
               if Candidate /= Actual then
                  Impossible;
                  return;
               elsif Show = Merged then
                  Ada.Text_IO.Put_Line ("explained clean");
                  return;
               end if;
            end;
         end if;
         if Mode = Classify and then Select_Path = Report then
            Ada.Text_IO.Put_Line ("unique");
            Ada.Text_IO.Put_Line ("shortcut");
         elsif Mode = Classify and then Select_Path /= Clean_1 then
            raise Constraint_Error with "no such witness";
         elsif Show = Merged then
            Text_File_IO.Print (if Base = Left then Right else Left);
         else
            declare
               Side  : constant String :=
                 (if Show = Left_Patch then Left else Right);
               Pairs : constant Matches :=
                 Alignment (Base, Side, B, Lines (Side));
            begin
               Patch
                 (Side,
                  Pairs,
                  B'Last + Text_Lines.Line_Count (Side) - 2 * Pairs'Length);
            end;
         end if;
         return;
      end if;
      if Mode = Explain and then Explain_Default then
         return;
      end if;
      Build (Base, Left, LG, Limit);
      Build (Base, Right, RG, Limit);
      Current.Insert
        (State'(others => <>),
         Summary'(First => (0, 0, True), Paths => 1, others => <>));
      for Gap in 0 .. B'Last loop
         for C in Current.Iterate loop
            Advance (Gap, States.Key (C), States.Element (C));
         end loop;
         Current.Move (Following);
         if Current.Is_Empty and then Mode = Explain then
            Impossible;
            return;
         end if;
         Peak := Natural'Max (Peak, Natural (Current.Length));
      end loop;
      if Natural (Current.Length) /= 1 then
         raise Program_Error with "expected one terminal state";
      end if;
      Answer := Current.First_Element;
      if Mode = Explain then
         if Answer.First.Exists then
            Replay (Answer.First);
         else
            Replay (Answer.Bad, True);
         end if;
         return;
      end if;
      case Select_Path is
         when Report   =>
            Ada.Text_IO.Put_Line
              (if not Answer.First.Exists
               then "inevitable conflict"
               elsif Answer.Second.Exists and Answer.Bad.Exists
               then "ambiguous, conditional conflict"
               elsif Answer.Bad.Exists
               then "conditional conflict"
               elsif Answer.Second.Exists
               then "ambiguous"
               else "unique");
            Ada.Text_IO.Put_Line
              ("alignments"
               & (if Answer.Paths = Path_Count'Last then " >=" else "")
               & Answer.Paths'Image);
            Ada.Text_IO.Put_Line
              ("transitions" & Transitions'Image & " peak" & Peak'Image);

         when Clean_1  =>
            Replay (Answer.First);

         when Clean_2  =>
            Replay (Answer.Second);

         when Conflict =>
            Replay (Answer.Bad);
      end case;
   end Analyze;
end Merge_Analysis;
