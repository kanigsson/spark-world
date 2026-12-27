with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Command_Line;
with Merge_Prefixes;
with Merge_Witnesses;
with Ada.Containers.Ordered_Maps;
with Ada.Containers.Vectors;
with Ada.Text_IO;
with Ada.Unchecked_Deallocation;
with Diff_Text;
with Line_Correspondence;
with Line_Query;
with Merge_Cuts;
with Merge_Paths;           use Merge_Paths;
with Spark_Diffs;           use Spark_Diffs;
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
            raise Diff_Text.Limit_Error with "unresolved (keep limit)";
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
   exception
      when others =>
         Free (A);
         Free (B);
         raise;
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

   function Class (Answer : Summary) return Verdict
   is (if not Answer.First.Exists
       then Inevitable
       elsif Answer.Second.Exists and Answer.Bad.Exists
       then Mixed
       elsif Answer.Bad.Exists
       then Conditional
       elsif Answer.Second.Exists
       then Ambiguous
       else Unique);

   function Label (Kind : Verdict) return String
   is (case Kind is
         when Inevitable  => "inevitable conflict",
         when Mixed       => "ambiguous, conditional conflict",
         when Conditional => "conditional conflict",
         when Ambiguous   => "ambiguous",
         when Unique      => "unique");

   --  If this is the only vertex at its rank, every path uses it.
   function Forced (G : Graph; Id : Natural; X : Positive) return Boolean
   is (G.Nodes (Id).X = X
       and then G.Nodes (Id).Sibling = 0
       and then G.Head (G.Nodes (Id).Rank) = Id);

   type Span is record
      First, Last : Point;
      Outcome     : Verdict;
   end record;
   package Spans is new Ada.Containers.Vectors (Positive, Span);

   procedure Search
     (Base, Left, Right : String;
      Select_Path       : Selection;
      Show              : Output;
      Limit             : Positive;
      Mode              : Operation;
      Candidate         : String;
      Region            : Natural;
      Review            : access Review_Result)
   is
      B                              : constant Text_Lines.Boundaries :=
        Lines (Base);
      L                              : constant Text_Lines.Boundaries :=
        Lines (Left);
      R                              : constant Text_Lines.Boundaries :=
        Lines (Right);
      LG, RG                         : Graph;
      Trace                          : Steps.Vector;
      Text                           : Pieces.Vector;
      Current, Following             : States.Map;
      Work, Transitions, Peak        : Natural := 0;
      Answer                         : Summary;
      Reported                       : Spans.Vector;
      --  Coordinates here are consumed line counts, unlike State.Last
      --  which records byte offsets in the original files.
      First                          : Point := Origin;
      Last                           : Point := (B'Last, L'Last, R'Last);
      Start_L, Start_R, End_L, End_R : Natural := 0;
      Boundary                       : Boolean := False;
      Longest                        : Natural := 0;

      procedure Impossible is
      begin
         if Review /= null then
            Review.Recorded := Merge_Analysis.Impossible;
            return;
         end if;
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
            raise Diff_Text.Limit_Error with "unresolved (search limit)";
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
                        raise Diff_Text.Limit_Error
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
               if Gap < B'Last
                 and then not Boundary
                 and then (Keep_L or Keep_R)
               then
                  if Trace.Last_Index = Max_Links then
                     raise Diff_Text.Limit_Error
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
         --  A shared forced keep separates independent alignment choices.
         --  Every transition on this layer sees the same boundary flag.
         Boundary :=
           Mode = Regions
           and then Forced (LG, I, Gap + 1)
           and then Forced (RG, J, Gap + 1);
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
         if Boundary
           or else Gap = B'Last
           or else (Mode /= Explain
                    and then (Failed or else not Old.First.Exists))
         then
            Next.Last := Origin;
         end if;
         Following.Insert (Next, Summary'(others => <>), Position, Inserted);
         if Natural (Following.Length) > Max_States then
            raise Diff_Text.Limit_Error with "unresolved (state limit)";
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

      procedure Patch
        (Source, Side : String; Pairs : Matches; Distance : Natural)
      is
         Symbols : Diff_Text.Dictionary;
         A, T    : Diff_Text.Sequence_Access;
         procedure Free is new
           Ada.Unchecked_Deallocation (Sequence, Diff_Text.Sequence_Access);
      begin
         Diff_Text.Intern_Pair (Source, Side, Symbols, A, T);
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
               if Unified_Diff_Output.Render (Source, Side, Proposal)
                 /= Proposal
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
               Patch (Base, Left, LM, B'Last + L'Last - 2 * LM'Length);

            when Right_Patch =>
               Patch (Base, Right, RM, B'Last + R'Last - 2 * RM'Length);

            when Merged      =>
               Ada.Text_IO.Put_Line
                 (if Result.Conflicted
                  then "explained conflict"
                  else "explained clean");
         end case;
         return True;
      end Explain_Default;

      procedure Replay
        (W : Witness; Bad : Boolean := False; Second : Boolean := False)
      is
         LM     : Matches (1 .. End_L - Start_L - 1);
         RM     : Matches (1 .. End_R - Start_R - 1);
         Id     : Natural := W.Path;
         Next_L : Natural := LM'Length;
         Next_R : Natural := RM'Length;
         procedure Record_Keep
           (G          : Graph;
            K, Rank, Y : Natural;
            Next       : in out Natural;
            Pairs      : in out Matches) is
         begin
            if K /= 0 then
               declare
                  V : constant Vertex := G.Nodes (K);
               begin
                  if V.Rank /= Rank + Next or else Next = 0 then
                     raise Program_Error with "missing alignment rank";
                  end if;
                  Pairs (Next) := (V.X - First.B, V.Y - Y);
                  Next := Next - 1;
               end;
            end if;
         end Record_Keep;

         procedure Emit
           (Source, A, D : String; EB, EL, ER : Text_Lines.Boundaries)
         is
            --  The graph distance is global. For a local witness, get
            --  independent optimal lengths on just the requested slices.
            LD     : constant Natural :=
              (if Mode = Regions
               then
                 EB'Last + EL'Last - 2 * Alignment (Source, A, EB, EL)'Length
               else LG.Distance);
            RD     : constant Natural :=
              (if Mode = Regions
               then
                 EB'Last + ER'Last - 2 * Alignment (Source, D, EB, ER)'Length
               else RG.Distance);
            Check  : constant Merge_Witnesses.Checked :=
              Merge_Witnesses.Replay
                (Source, A, D, EB, EL, ER, LM, RM, LD, RD);
            Result : Text_Merges.Merge_Result renames Check.Output;
         begin
            if not Check.Accepted then
               raise Program_Error with "invalid merge witness";
            end if;
            if Mode = Explain
              and then (Result.Bytes /= Candidate
                        or else Bad /= Result.Conflicted)
            then
               raise Program_Error with "explanation replay mismatch";
            end if;
            case Show is
               when Left_Patch  =>
                  Patch (Source, A, LM, LD);

               when Right_Patch =>
                  Patch (Source, D, RM, RD);

               when Merged      =>
                  declare
                     T : Natural := W.Text;
                  begin
                     if Mode = Explain and then Review /= null then
                        Review.Recorded :=
                          (if Bad then Markers else Another_Clean);
                        return;
                     elsif Mode = Explain then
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
                              raise Program_Error
                                with "output replay mismatch";
                           end if;
                           T := P.Prior;
                        end;
                     end loop;
                     if Review = null then
                        Text_File_IO.Print (Result.Bytes);
                     elsif Second then
                        Append (Review.Second, Result.Bytes);
                     else
                        Append (Review.First, Result.Bytes);
                        if not Answer.Second.Exists then
                           Append (Review.Second, Result.Bytes);
                        end if;
                     end if;
                  end;
            end case;
         end Emit;
      begin
         if not W.Exists then
            raise Constraint_Error with "no such witness";
         end if;
         while Id /= 0 loop
            declare
               Item : constant Step := Trace (Id);
            begin
               Record_Keep (LG, Item.L, Start_L, First.L, Next_L, LM);
               Record_Keep (RG, Item.R, Start_R, First.R, Next_R, RM);
               Id := Item.Prior;
            end;
         end loop;
         if Next_L /= 0 or else Next_R /= 0 then
            raise Program_Error with "incomplete alignment witness";
         end if;
         if Mode = Regions then
            declare
               Source : constant String (1 .. B (Last.B) - B (First.B)) :=
                 Base (B (First.B) + 1 .. B (Last.B));
               A      : constant String (1 .. L (Last.L) - L (First.L)) :=
                 Left (L (First.L) + 1 .. L (Last.L));
               D      : constant String (1 .. R (Last.R) - R (First.R)) :=
                 Right (R (First.R) + 1 .. R (Last.R));
            begin
               Emit (Source, A, D, Lines (Source), Lines (A), Lines (D));
            end;
         else
            Emit (Base, Left, Right, B, L, R);
         end if;
      end Replay;

      function Range_Image (Start, Stop : Natural) return String
      is (Start'Image & Natural'Image (Stop - Start));

      procedure Print_Regions is
      begin
         for K in 1 .. Reported.Last_Index loop
            declare
               S : constant Span := Reported (K);
            begin
               Ada.Text_IO.Put_Line
                 ("region"
                  & K'Image
                  & " base"
                  & Range_Image (S.First.B, S.Last.B)
                  & " left"
                  & Range_Image (S.First.L, S.Last.L)
                  & " right"
                  & Range_Image (S.First.R, S.Last.R)
                  & " "
                  & Label (S.Outcome));
            end;
         end loop;
      end Print_Regions;

      --  Both choices rejoin at the same forced keep. Replay each
      --  nonempty slice before recycling its trace, then restore that
      --  common line exactly once in both complete examples.
      procedure Collect_Span (LN, RN : Vertex) is
      begin
         End_L := LN.Rank;
         End_R := RN.Rank;
         if Answer.Second.Exists then
            Review.Ambiguities := Review.Ambiguities + 1;
         end if;
         Review.Kind :=
           (if Answer.Bad.Exists or else Review.Kind in Conditional | Mixed
            then (if Review.Ambiguities > 0 then Mixed else Conditional)
            elsif Review.Ambiguities > 0
            then Ambiguous
            else Unique);
         if First /= Last then
            Replay (Answer.First);
            if Answer.Second.Exists then
               Replay (Answer.Second, Second => True);
            end if;
         end if;
         if Last.B < B'Last then
            declare
               Anchor : String renames Base (B (Last.B) + 1 .. B (Last.B + 1));
            begin
               Append (Review.First, Anchor);
               Append (Review.Second, Anchor);
            end;
         end if;
      end Collect_Span;

      procedure Start_Span (I, J : Natural) is
         Initial : constant State :=
           (I, J, (B (First.B), L (First.L), R (First.R)), 0);
      begin
         Current.Clear;
         Text.Clear;
         Trace.Clear;
         Current.Insert
           (Initial,
            Summary'(First => (0, 0, True), Paths => 1, others => <>));
      end Start_Span;
   begin
      if Base = Left or else Base = Right or else Left = Right then
         if Mode = Regions then
            if Region /= 0 then
               raise Constraint_Error with "no such region";
            end if;
            return;
         end if;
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
                 (Base,
                  Side,
                  Pairs,
                  B'Last + Text_Lines.Line_Count (Side) - 2 * Pairs'Length);
            end;
         end if;
         return;
      end if;
      if Mode = Explain and then Review = null and then Explain_Default then
         return;
      end if;
      Build (Base, Left, LG, Limit);
      Build (Base, Right, RG, Limit);
      End_L := LG.Head.Last_Index;
      End_R := RG.Head.Last_Index;
      Start_Span (0, 0);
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
         if Boundary then
            if Natural (Current.Length) /= 1 then
               raise Program_Error with "expected one state at a forced keep";
            end if;
            declare
               Key : constant State := Current.First_Key;
               LN  : constant Vertex := LG.Nodes (Key.L);
               RN  : constant Vertex := RG.Nodes (Key.R);
            begin
               Last := (Gap, LN.Y - 1, RN.Y - 1);
               Answer := Current.First_Element;
               if Review /= null then
                  if not Answer.First.Exists then
                     Review.all := (Kind => Inevitable, others => <>);
                     return;
                  end if;
                  Collect_Span (LN, RN);
               elsif Answer.Second.Exists or Answer.Bad.Exists then
                  Reported.Append (Span'(First, Last, Class (Answer)));
                  if Region = Reported.Last_Index then
                     End_L := LN.Rank;
                     End_R := RN.Rank;
                     exit;
                  end if;
               end if;
               if Gap < B'Last then
                  First := (Gap + 1, LN.Y, RN.Y);
                  Start_L := LN.Rank;
                  Start_R := RN.Rank;
                  Start_Span (Key.L, Key.R);
               end if;
            end;
         end if;
      end loop;
      if Mode = Regions then
         if Review /= null then
            return;
         elsif Region = 0 then
            Print_Regions;
            return;
         elsif Region > Reported.Last_Index then
            raise Constraint_Error with "no such region";
         end if;
      end if;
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
            Ada.Text_IO.Put_Line (Label (Class (Answer)));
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
   end Search;

   procedure Analyze
     (Base, Left, Right : String;
      Select_Path       : Selection;
      Show              : Output;
      Limit             : Positive;
      Mode              : Operation;
      Candidate         : String;
      Region            : Natural) is
   begin
      Search
        (Base,
         Left,
         Right,
         Select_Path,
         Show,
         Limit,
         Mode,
         Candidate,
         Region,
         null);
   end Analyze;

   procedure Inspect
     (Base, Left, Right, Recorded : String;
      Result                      : out Review_Result;
      Limit                       : Positive := Default_Limit)
   is
      Data  : aliased Review_Result;
      Count : constant Natural :=
        Natural'Max
          (Text_Lines.Line_Count (Base),
           Natural'Max
             (Text_Lines.Line_Count (Left), Text_Lines.Line_Count (Right)));
      Bytes : constant Natural :=
        Natural'Max (Base'Length, Natural'Max (Left'Length, Right'Length));
      --  Cut maps and match lists scale with the line count.
      task Worker
        with Storage_Size => 2**20 + 160 * Count + 8 * Bytes is
         entry Run;
      end Worker;
      task body Worker is
      begin
         accept Run do
            if Base = Left or else Base = Right or else Left = Right then
               Data.First :=
                 To_Unbounded_String (if Base = Left then Right else Left);
            else
               Search
                 (Base,
                  Left,
                  Right,
                  Report,
                  Merged,
                  Limit,
                  Regions,
                  "",
                  0,
                  Data'Access);
            end if;
            if Data.Ambiguities = 0 then
               Data.Second := Null_Unbounded_String;
            end if;
            if Data.Kind /= Inevitable then
               if Data.First = Recorded then
                  Data.Recorded := First_Example;
               elsif Data.Ambiguities > 0 and then Data.Second = Recorded then
                  Data.Recorded := Second_Example;
               elsif Data.Kind = Unique then
                  Data.Recorded := Impossible;
               else
                  --  A different recorded file may be a third clean answer.
                  begin
                     Search
                       (Base,
                        Left,
                        Right,
                        Report,
                        Merged,
                        Limit,
                        Explain,
                        Recorded,
                        0,
                        Data'Access);
                  exception
                     when Diff_Text.Limit_Error =>
                        Data.Recorded := Unknown;
                  end;
               end if;
            end if;
         end Run;
      end Worker;
   begin
      Worker.Run;
      Result := Data;
   end Inspect;
end Merge_Analysis;
