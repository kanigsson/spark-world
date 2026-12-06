with BWT_Induced.Suffixes.Fast.Collections;
with BWT_Induced.Suffixes.Fast.Names.Indexing;
with BWT_Induced.Suffixes.Fast.Finite;
with BWT_Induced.Suffixes.Fast.Naming;
with BWT_Induced.Suffixes.Fast.Queue_Setup;
with BWT_Induced.Suffixes.Fast.Queue_Step;
with BWT_Induced.Suffixes.Fast.Partial;
with BWT_Induced.Suffixes.Fast.Landmark_Order;
with BWT_Induced.Suffixes.Fast.Order;
with BWT_Induced.Suffixes.Fast.Induction;
with BWT_Induced.Suffixes.Fast.Tags;
with BWT_Induced.Suffixes.Fast.Restore_Model;
with BWT_Induced.Suffixes.Fast.Rounds;
with BWT_Induced.Suffixes.Fast.Prefixes;
with BWT_Induced.Suffixes.Fast.Names;
with BWT_Induced.Suffixes.Fast.Groups;
with BWT_Induced.Suffixes.Fast.Classification;

package body BWT_Induced.Suffixes.Fast
  with SPARK_Mode
is
   use Finite;
   type Short_Symbol is range 0 .. 65535 with Size => 16;
   type Short_Text is array (Positive range <>) of Short_Symbol;
   package Number_Data is new Classification (Integer, Slots);
   package Byte_Data is new Classification (Character, String);
   package Short_Data is new Classification (Short_Symbol, Short_Text);

   type Storage_Mode is (Local, Supplied, Without_Landmarks);

   procedure Sort_Names
     (T    : Slots;
      K    : Positive;
      SA   : out Slots;
      Mode : Storage_Mode;
      Done : out Boolean)
   with
     Always_Terminates,
     Pre                =>
       Number_Data.Admissible (T, K)
       and then Mode /= Supplied
       and then (Mode = Local or else K <= 256)
       and then SA'First = 1
       and then SA'Length = T'Length,
     Post               =>
       (Done or else Mode = Without_Landmarks)
       and then (if Done
                 then
                   Sorted (Number_Data.Keys (T), SA)
                   and then (for all P of SA => P in T'Range)),
     Subprogram_Variant => (Decreases => T'Length, Decreases => 2);

   procedure Sort_And_Map
     (Reduced  : Slots;
      Classes  : Positive;
      Pos      : Slots;
      Capacity : Natural;
      Scratch  : out Slots;
      Rows     : in out Slots;
      Mode     : Storage_Mode;
      Done     : out Boolean)
   with
     Always_Terminates,
     Pre                =>
       Number_Data.Admissible (Reduced, Classes)
       and then Mode /= Supplied
       and then (Mode = Local or else Classes <= 256)
       and then Names.Spaced (Pos, Capacity)
       and then Reduced'Length = Pos'Length
       and then Scratch'First = 1
       and then Scratch'Last = Pos'Last
       and then Rows'First = 1
       and then Rows'Last = Pos'Last,
     Post               =>
       (Done or else Mode = Without_Landmarks)
       and then (if Done
                 then
                   Names.Mapped_Sorted
                     (Number_Data.Keys (Reduced), Pos, Rows, Capacity)
                 else Rows = Rows'Old),
     Subprogram_Variant => (Decreases => Reduced'Length, Decreases => 3)
   is
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Finite.Sorted);
   begin
      Sort_Names (Reduced, Classes, Scratch, Mode, Done);
      if Done then
         Names.Indexing.Gather (Pos, Scratch, Rows);
         Names.Map_Order
           (Number_Data.Keys (Reduced), Pos, Scratch, Rows, Capacity);
      end if;
   end Sort_And_Map;

   --  Double the known prefixes only in groups which still contain ties.
   --  Each group's rank is its last slot, so singleton groups can disappear
   --  from the work list without changing the ranks of any other groups.
   procedure Refine
     (Pos             : Slots;
      Index           : out Slots;
      Ordered         : in out Slots;
      A, Rank, Key    : out Slots;
      Open, Following : out Groups.Group_List)
   with
     Always_Terminates,
     Relaxed_Initialization => (Index, Key, Open, Following),
     Pre                    =>
       Index'First = 1
       and then Index'Last >= 0
       and then Names.Tagged_Seeds (Pos, Ordered, Index'Last)
       and then A'First = 1
       and then A'Last = Pos'Last
       and then Rank'First = 1
       and then Rank'Last = Pos'Last
       and then Key'First = 1
       and then Key'Last = Pos'Last
       and then Open'First = 1
       and then Open'Last = Pos'Last / 2
       and then Following'First = 1
       and then Following'Last = Pos'Last / 2,
     Post                   =>
       Names.Mapped_Sorted
         (Names.Initial_Text (Pos, Ordered'Old, Index'Last),
          Pos,
          Ordered,
          Index'Last)
   is
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Prefixes.Ranked);
      Text  : constant Numbers := Names.Initial_Text (Pos, Ordered, Index'Last)
      with Ghost;
      M     : constant Natural := Pos'Length;
      Count : Natural := 0;
      Span  : Positive := 1;
   begin
      Names.Index_Seeds (Pos, Index);
      Names.Initial_Groups (Pos, Ordered, Index, A, Rank, Open, Count);
      Rounds.Initial (Pos, Ordered, A, Rank, Index'Last, Open, Count);
      loop
         pragma Loop_Invariant (Rounds.Active (A, Rank, Open, Count));
         pragma Loop_Invariant (Prefixes.Ranked (Text, Rank, Span));
         pragma Loop_Variant (Increases => Span);
         exit when Count = 0;
         declare
            Before : constant Slots := Rank
            with Ghost;
         begin
            Rounds.Ties_Short (Text, A, Rank, Open, Count, Span);
            Rounds.Step (A, Rank, Open, Count, Span, Key, Following);
            Rounds.Extend (Text, Before, Rank, Span);
         end;
         Span := Span * 2;
      end loop;
      Rounds.Done (Text, A, Rank, Open, Span);
      for I in 1 .. M loop
         Ordered (I) := Pos (A (I));
         pragma
           Loop_Invariant (for all J in 1 .. I => Ordered (J) = Pos (A (J)));
      end loop;
      Names.Map_Order (Text, Pos, A, Ordered, Index'Last);
   end Refine;

   generic
      type Symbol is (<>);
      type Symbols is array (Positive range <>) of Symbol;
      with package Data is new Classification (Symbol, Symbols);
   package Alphabet_Sort is
      use Data;
      procedure Sort
        (T                                : Symbols;
         K                                : Positive;
         SA                               : out Slots;
         Landmarks_Buffer, Ordered_Buffer : in out Slots;
         Store                            : in out Ranking_Storage;
         Mode                             : Storage_Mode;
         Done                             : out Boolean)
      with
        Always_Terminates,
        Pre                    =>
          Admissible (T, K)
          and then (Mode = Local or else K <= 256)
          and then (Mode /= Supplied
                    or else (Landmarks_Buffer'First = 1
                             and then Landmarks_Buffer'Last >= T'Length / 2
                             and then Ordered_Buffer'First = 1
                             and then Ordered_Buffer'Last >= T'Length / 2
                             and then Store.Half >= T'Length / 2
                             and then Store.Quarter >= T'Length / 4))
          and then SA'First = 1
          and then SA'Length = T'Length,
        Relaxed_Initialization => SA,
        Post                   =>
          SA'Initialized
          and then (Done or else Mode = Without_Landmarks)
          and then (if Done then Sorted (Keys (T), SA)),
        Subprogram_Variant     => (Decreases => T'Length, Decreases => 1);

      procedure Sort (T : Symbols; K : Positive; SA : out Slots)
      with
        Always_Terminates,
        Pre  =>
          Admissible (T, K)
          and then SA'First = 1
          and then SA'Length = T'Length,
        Post => Sorted (Keys (T), SA);

      procedure Documents
        (S : String; Stops : Boundaries; Docs : Natural; T : out Symbols)
      with
        Relaxed_Initialization => T,
        Pre                    =>
          Supported (S, Stops)
          and then Stops'Length = S'Length
          and then Docs = Ends_Through (Stops, Stops'Length)
          and then Symbol'Pos (Symbol'First) <= 0
          and then Symbol'Pos (Symbol'Last) >= Docs + 255
          and then T'First = 1
          and then T'Length = S'Length,
        Post                   =>
          T'Initialized
          and then Admissible (T, Docs + 256)
          and then (for all I in S'Range =>
                      Symbol'Pos (T (I)) + 1 = Compact (S, Stops, Docs, I));
   end Alphabet_Sort;

   package body Alphabet_Sort is
      procedure Documents
        (S : String; Stops : Boundaries; Docs : Natural; T : out Symbols)
      is
         D : Natural := 0;
      begin
         for I in S'Range loop
            Count_Order (Stops, I, Stops'Length);
            if Stops (I) then
               T (I) := Symbol'Val (D);
               D := D + 1;
            else
               T (I) := Symbol'Val (Docs + Character'Pos (S (I)));
            end if;
            pragma Loop_Invariant (D = Ends_Through (Stops, I));
            pragma
              Loop_Invariant
                (for all J in 1 .. I =>
                   T (J)'Initialized
                   and then Symbol'Pos (T (J)) in 0 .. Docs + 255
                   and then Symbol'Pos (T (J)) + 1
                            = Compact (S, Stops, Docs, J));
         end loop;
      end Documents;
      procedure Sort
        (T                                : Symbols;
         K                                : Positive;
         SA                               : out Slots;
         Landmarks_Buffer, Ordered_Buffer : in out Slots;
         Store                            : in out Ranking_Storage;
         Mode                             : Storage_Mode;
         Done                             : out Boolean)
      is
         N          : constant Natural := T'Length;
         subtype Alphabet is Natural range 0 .. K - 1;
         subtype Buckets is Bins (Alphabet);
         Hist       : Histogram (Alphabet);
         Head, Tail : Buckets;
         M          : Natural := 0;
         function Code (P : Positive) return Natural
         is (Symbol'Pos (T (P)))
         with
           Inline,
           Pre  => P in T'Range and then Symbol'Pos (T (P)) in Alphabet,
           Post => Code'Result in Alphabet;

         procedure Order_LMS (Pos : Slots; SA : out Slots)
         with
           Always_Terminates,
           Pre                    =>
             Admissible (T, K)
             and then N >= 2
             and then M in 1 .. N / 2
             and then Pos'Length = M
             and then (Mode /= Supplied
                       or else (Ordered_Buffer'First = 1
                                and then Ordered_Buffer'Last >= M
                                and then Store.Half >= M
                                and then Store.Quarter >= M / 2))
             and then Landmarks (Keys (T), Pos)
             and then SA'First = 1
             and then SA'Last = N
             and then Exact_Counts (Keys (T), Hist)
             and then (for all C in Alphabet =>
                         Tail (C) = Through (Keys (T), 1, C + 1)),
           Relaxed_Initialization => SA,
           Post                   =>
             SA'Initialized and then Order.Seeded (Keys (T), SA),
           Subprogram_Variant     => (Decreases => T'Length, Decreases => 0)
         is
            pragma
              Annotate
                (GNATprove,
                 Hide_Info,
                 "Expression_Function_Body",
                 Order.Seeded);
            pragma
              Annotate
                (GNATprove,
                 Hide_Info,
                 "Expression_Function_Body",
                 Landmark_Order.Sorted);
            pragma
              Annotate
                (GNATprove,
                 Hide_Info,
                 "Expression_Function_Body",
                 Naming.Signed_List);
            pragma
              Annotate
                (GNATprove,
                 Hide_Info,
                 "Expression_Function_Body",
                 Fast.Queue_Setup.M.Ready);
            pragma
              Annotate
                (GNATprove,
                 Hide_Info,
                 "Expression_Function_Body",
                 Fast.Queue_Setup.M.Tables);
            pragma
              Annotate
                (GNATprove,
                 Hide_Info,
                 "Expression_Function_Body",
                 Fast.Queue_Setup.Reversed_Through);
            package Init renames Fast.Queue_Setup;
            package QM renames Init.M;
            package QS renames Fast.Queue_Step;
            package QB renames Init.B;
            First                          : constant Positive := Pos (1);
            W                              : constant QM.Witness :=
              QM.Model (Keys (T), Pos)
            with Ghost;
            subtype Queue_Cursors is Data.Cursors (Alphabet, Boolean);
            Write, End_At, Stamp           : Queue_Cursors;
            Left_Total, Right_Total, Group : Natural := 0;
            Right_Base                     : Natural;

            --  Once the landmark prefix has been copied out, the suffix
            --  array can hold the half-position index and recursive order.
            subtype Half_Index is Slots (1 .. N / 2);
            procedure Rank_Landmarks
              (Ordered : in out Slots; Index : out Half_Index)
            with
              Always_Terminates,
              Relaxed_Initialization => Index,
              Pre                    =>
                Admissible (T, K)
                and then Landmarks (Keys (T), Pos)
                and then Pos'Length > 0
                and then Pos'Length <= N / 2
                and then (Mode /= Supplied
                          or else (Store.Half >= Pos'Length
                                   and then Store.Quarter >= Pos'Length / 2))
                and then Naming.Signed_List
                           (Keys (T), Pos, W.Seeds.Rows, Ordered),
              Post                   =>
                Landmark_Order.Sorted (Keys (T), Pos, Ordered),
              Subprogram_Variant     =>
                (Decreases => Pos'Length, Decreases => 4)
            is
               pragma
                 Annotate
                   (GNATprove,
                    Hide_Info,
                    "Expression_Function_Body",
                    Names.Tagged_Seeds);
               pragma
                 Annotate
                   (GNATprove,
                    Hide_Info,
                    "Expression_Function_Body",
                    Names.Mapped_Sorted);

               pragma
                 Annotate
                   (GNATprove,
                    Hide_Info,
                    "Expression_Function_Body",
                    Order.Names_Blocks);
               pragma
                 Annotate
                   (GNATprove,
                    Hide_Info,
                    "Expression_Function_Body",
                    Landmark_Order.Sorted);
               Text    : constant Numbers := Keys (T)
               with Ghost;
               Rows    : constant Positions := W.Seeds.Rows
               with Ghost;
               Classes : Natural;
            begin
               Names.Landmark_Spacing (Text, Pos);
               Naming.Check_Tags (Text, Pos, Rows, Ordered);
               Naming.Half_Indices (Text, Pos, Rows, Ordered);
               Names.Indexing.Index_Classes (Ordered, Index, Classes);
               --  Repetitive sources often reduce to a word without any
               --  interior landmarks. Finish that word by induction using
               --  the existing rank buffers and a bounded bucket alphabet.
               if Mode = Supplied
                 and then Classes < Pos'Length / 3
                 and then Classes <= 256
               then
                  declare
                     Reduced      : Slots renames Store.Keys (Pos'Range);
                     Sorted_Names : Slots renames Store.Positions (Pos'Range);
                     Complete     : Boolean;
                  begin
                     Naming.Indexed (Text, Pos, Rows, Ordered, Index, Classes);
                     for J in Pos'Range loop
                        Reduced (J) := Index (Pos (J) / 2);
                        pragma
                          Loop_Invariant
                            (for all I in 1 .. J =>
                               Reduced (I)'Initialized
                               and then Reduced (I) = Index (Pos (I) / 2));
                     end loop;
                     Naming.Blocks
                       (Text,
                        Number_Data.Keys (Reduced),
                        Pos,
                        Rows,
                        Ordered,
                        False);
                     Sort_And_Map
                       (Reduced,
                        Classes,
                        Pos,
                        N / 2,
                        Sorted_Names,
                        Ordered,
                        Without_Landmarks,
                        Complete);
                     if Complete then
                        Landmark_Order.From_Names
                          (Text, Number_Data.Keys (Reduced), Pos, Ordered);
                        return;
                     end if;
                     Naming.Check_Tags (Text, Pos, Rows, Ordered);
                  end;
               end if;
               if Classes = Pos'Length then
                  declare
                     Old_List : constant Slots := Ordered
                     with Ghost;
                  begin
                     Names.Indexing.Take_Absolute (Ordered);
                     Naming.Unique (Text, Pos, Rows, Old_List, Ordered);
                  end;
               elsif Mode = Supplied or else Classes >= Pos'Length / 3 then
                  declare
                     Reduced : constant Numbers :=
                       Names.Initial_Text (Pos, Ordered, N / 2)
                     with Ghost;
                  begin
                     Naming.Initial_Blocks (Text, Pos, Rows, Ordered);
                     if Mode = Supplied then
                        Refine
                          (Pos,
                           Index,
                           Ordered,
                           Store.Positions (Pos'Range),
                           Store.Ranks (Pos'Range),
                           Store.Keys (Pos'Range),
                           Store.Open (1 .. Pos'Length / 2),
                           Store.Following (1 .. Pos'Length / 2));
                     else
                        declare
                           A, Rank, Key    : Slots (Pos'Range)
                           with Relaxed_Initialization;
                           Open, Following :
                             Groups.Group_List (1 .. Pos'Length / 2)
                           with Relaxed_Initialization;
                        begin
                           Refine
                             (Pos,
                              Index,
                              Ordered,
                              A,
                              Rank,
                              Key,
                              Open,
                              Following);
                        end;
                     end if;
                     Landmark_Order.From_Names (Text, Reduced, Pos, Ordered);
                  end;
               else
                  Naming.Indexed (Text, Pos, Rows, Ordered, Index, Classes);
                  declare
                     Reduced  : constant Slots :=
                       [for J in Pos'Range => Index (Pos (J) / 2)];
                     Complete : Boolean;
                  begin
                     Naming.Blocks
                       (Text,
                        Number_Data.Keys (Reduced),
                        Pos,
                        Rows,
                        Ordered,
                        False);
                     Sort_And_Map
                       (Reduced,
                        Classes,
                        Pos,
                        N / 2,
                        Index (Pos'Range),
                        Ordered,
                        Local,
                        Complete);
                     Landmark_Order.From_Names
                       (Text, Number_Data.Keys (Reduced), Pos, Ordered);
                  end;
               end if;
            end Rank_Landmarks;

            procedure Flag_Seed (C : Natural; Last_Seed : Integer)
            with
              Pre  =>
                Admissible (T, K)
                and then QM.Valid (Keys (T), First, W)
                and then C in Alphabet
                and then Init.Marked_Through (W, SA, C)
                and then Last_Seed
                         = Partial.End_L
                             (Keys (T), First, C + 1, Induction.Forward)
                and then Hist (C) (False, True)
                         = Occ (Keys (T), First + 1, C + 1, False, True),
              Post => Init.Marked_Through (W, SA, C + 1)
            is
            begin
               Init.Flag_Before (Keys (T), First, W, SA, C + 1);
               declare
                  Before : constant Slots := SA
                  with Ghost, Relaxed_Initialization;
               begin
                  if Hist (C) (False, True) > 0 then
                     SA (Last_Seed + 1) := -SA (Last_Seed + 1);
                  end if;
                  Init.Flag_After (Keys (T), First, W, Before, SA, C + 1);
               end;
            end Flag_Seed;

            procedure Prime
            with
              Pre  =>
                Admissible (T, K)
                and then QS.Active (Keys (T), First, W, True, 0)
                and then SA'First = 1
                and then SA'Last = N
                and then N >= 2
                and then QM.Ready (W, SA, True, 0)
                and then QM.Tables (Keys (T), First, W, Write, Stamp, True, 0),
              Post =>
                QM.Ready (W, SA, True, 1)
                and then QM.Tables (Keys (T), First, W, Write, Stamp, True, 1)
            is
               pragma
                 Annotate
                   (GNATprove,
                    Hide_Info,
                    "Expression_Function_Body",
                    QM.Tables);
               pragma
                 Annotate
                   (GNATprove,
                    Hide_Info,
                    "Expression_Function_Body",
                    QM.Ready);
               Before    : constant Slots := SA
               with Ghost, Relaxed_Initialization;
               Old_B     : constant Queue_Cursors := Write
               with Ghost;
               Old_Stamp : constant Queue_Cursors := Stamp
               with Ghost;
               Op        : constant QS.Insertion :=
                 QS.Event (Keys (T), First, W, True, 0)
               with Ghost;
               C         : constant Natural := Code (N);
               L         : constant Boolean := T (N - 1) >= T (N);
            begin
               QS.Prepare (Keys (T), First, W, Write, Stamp, True, 0);
               pragma
                 Assert
                   (Op.P = N
                      and then Op.C = C
                      and then Op.Side = L
                      and then Op.Word = -N);
               SA (Write (C, L)) := -N;
               Write (C, L) := Write (C, L) + 1;
               QS.Advance
                 (Keys (T),
                  First,
                  W,
                  Old_B,
                  Old_Stamp,
                  Write,
                  Stamp,
                  Before,
                  SA,
                  True,
                  0);
            end Prime;

            procedure Flip_Bucket (C : Natural)
            with
              Pre  =>
                Admissible (T, K)
                and then QM.Valid (Keys (T), First, W)
                and then C in Alphabet
                and then Right_Base = QM.Offset (W, Induction.Backward)
                and then Write (C, False)
                         = QM.Cursor
                             (Keys (T),
                              First,
                              W.R,
                              Induction.Backward,
                              True,
                              W.Left + 1,
                              Right_Base,
                              C + 1)
                and then Hist (C) (True, False)
                         = Occ (Keys (T), First + 1, C + 1, True, False)
                and then Init.Reversed_Through (W, SA, C),
              Post => Init.Reversed_Through (W, SA, C + 1)
            is
            begin
               QB.Left_Filled (Keys (T), First, W, C + 1);
               QB.Ranges (Keys (T), First, W, Induction.Backward, C + 1);
               Init.Before_Flip (Keys (T), First, W, SA, C + 1);
               declare
                  Before : constant Slots := SA
                  with Ghost, Relaxed_Initialization;
                  Lo     : constant Integer :=
                    Write (C, False) - Hist (C) (True, False);
                  Hi     : constant Integer := Write (C, False) - 1;
               begin
                  pragma
                    Assert
                      (Lo
                         = Right_Base
                           + Partial.Remaining
                               (Keys (T), First, 1, C, Induction.Backward)
                           + 1
                         and then Hi
                                  = Right_Base
                                    + Partial.End_L
                                        (Keys (T),
                                         First,
                                         C + 1,
                                         Induction.Backward));
                  Names.Indexing.Flip_Ends (SA (Lo .. Hi));
                  Init.After_Flip (Keys (T), First, W, Before, SA, C + 1);
               end;
            end Flip_Bucket;

            procedure Scan_Row
              (Forward : Boolean;
               Time    : Positive;
               Base    : Natural;
               B       : in out Queue_Cursors)
            with
              Inline,
              Pre  =>
                Admissible (T, K)
                and then QS.Active (Keys (T), First, W, Forward, Time)
                and then SA'First = 1
                and then SA'Last = N
                and then Base = QM.Offset (W, QM.Q.Stream_For (Forward))
                and then QM.Ready (W, SA, Forward, Time)
                and then QM.Tables
                           (Keys (T), First, W, B, Stamp, Forward, Time)
                and then Group
                         = QM.Clock
                             (Keys (T),
                              First,
                              W,
                              Forward,
                              (if Forward then Time - 1 else Time + 1)),
              Post =>
                QM.Ready (W, SA, Forward, QM.S.Next_Time (Time, Forward))
                and then QM.Tables
                           (Keys (T),
                            First,
                            W,
                            B,
                            Stamp,
                            Forward,
                            QM.S.Next_Time (Time, Forward))
                and then Group = QM.Clock (Keys (T), First, W, Forward, Time)
            is
               pragma
                 Annotate
                   (GNATprove,
                    Hide_Info,
                    "Expression_Function_Body",
                    QM.Tables);
               pragma
                 Annotate
                   (GNATprove,
                    Hide_Info,
                    "Expression_Function_Body",
                    QM.Ready);
               Text      : constant Numbers := Keys (T)
               with Ghost;
               Before    : constant Slots := SA
               with Ghost, Relaxed_Initialization;
               Old_B     : constant Queue_Cursors := B
               with Ghost;
               Old_Stamp : constant Queue_Cursors := Stamp
               with Ghost;
               Op        : constant QS.Insertion :=
                 QS.Event (Text, First, W, Forward, Time)
               with Ghost;
            begin
               QM.Read_Row (Text, First, W, SA, Forward, Time);
               QS.Prepare (Text, First, W, B, Stamp, Forward, Time);
               pragma Assert (Op.Slot = B (Op.C, Op.Side));
               declare
                  V     : constant Integer := SA (Base + Time);
                  P     : constant Positive := abs V - 1;
                  C     : constant Natural := Code (P);
                  Side  : constant Boolean :=
                    (if Forward
                     then T (P - 1) >= T (P)
                     else T (P - 1) > T (P));
                  Value : Integer;
               begin
                  pragma Assert (P = Op.P);
                  pragma Assert (C = Op.C);
                  pragma Assert (Side = Op.Side);
                  Group := Group + Boolean'Pos (V < 0);
                  Value := (if Stamp (C, Side) /= Group then -P else P);
                  Stamp (C, Side) := Group;
                  SA (B (C, Side)) := Value;
                  B (C, Side) := B (C, Side) + (if Forward then 1 else -1);
                  pragma Assert (Value = Op.Word);
               end;
               QS.Advance
                 (Text,
                  First,
                  W,
                  Old_B,
                  Old_Stamp,
                  B,
                  Stamp,
                  Before,
                  SA,
                  Forward,
                  Time);
            end Scan_Row;
            procedure Set_Up
            with
              Pre  =>
                Admissible (T, K)
                and then N >= 2
                and then M in 1 .. N / 2
                and then Pos'Length = M
                and then Landmarks (Keys (T), Pos)
                and then First = Pos (1)
                and then SA'First = 1
                and then SA'Last = N
                and then Exact_Counts (Keys (T), Hist)
                and then QM.Valid (Keys (T), First, W)
                and then W.M = M,
              Post =>
                Exact_Counts (Keys (T), Hist, First + 1)
                and then Left_Total = W.Left
                and then Right_Total = W.Right
                and then Right_Base = QM.Offset (W, Induction.Backward)
                and then QM.Ready (W, SA, True, 0)
                and then QM.Tables (Keys (T), First, W, Write, Stamp, True, 0)
                and then Init.Edges (Keys (T), First, W, End_At, False, K)
            is
               pragma
                 Annotate
                   (GNATprove,
                    Hide_Info,
                    "Expression_Function_Body",
                    QM.Ready);
               pragma
                 Annotate
                   (GNATprove,
                    Hide_Info,
                    "Expression_Function_Body",
                    QM.Tables);
               pragma
                 Annotate
                   (GNATprove,
                    Hide_Info,
                    "Expression_Function_Body",
                    Init.Marked_Through);
               Seed_End : Buckets;
            begin
               Trim (T, First, Hist);
               Open_Queues
                 (T,
                  First,
                  Hist,
                  Write,
                  End_At,
                  Seed_End,
                  Left_Total,
                  Right_Total);
               Right_Base := Natural'Max (M, Left_Total);
               pragma Assert (Seeds (Keys (T), First + 1) = M - 1);
               pragma Assert (Right_Base + Right_Total <= N);
               Names.Landmark_Spacing (Keys (T), Pos);
               Place_Seeds (T, Pos, Seed_End, SA);
               Init.Extent (Keys (T), First, K, W);
               Init.Initial_Places (Keys (T), Pos, W, SA);
               for C in 0 .. K loop
                  pragma Loop_Invariant (Init.Marked_Through (W, SA, C));
                  pragma
                    Loop_Invariant
                      (for all J in Alphabet =>
                         Write (J, True)
                         = Partial.Remaining
                             (Keys (T), First, 1, J, Induction.Forward)
                           + 1
                         and then End_At (J, True)
                                  = Partial.Remaining
                                      (Keys (T),
                                       First,
                                       1,
                                       J + 1,
                                       Induction.Landmarks)
                         and then Write (J, False)
                                  = (if J < C then Right_Base else 0)
                                    + Partial.Remaining
                                        (Keys (T),
                                         First,
                                         1,
                                         J,
                                         Induction.Backward)
                                    + 1
                         and then End_At (J, False)
                                  = (if J < C then Right_Base else 0)
                                    + Partial.Remaining
                                        (Keys (T),
                                         First,
                                         1,
                                         J + 1,
                                         Induction.Backward));
                  exit when C = K;
                  Flag_Seed (C, Seed_End (C));
                  Write (C, False) := Write (C, False) + Right_Base;
                  End_At (C, False) := End_At (C, False) + Right_Base;
               end loop;
               pragma Assert (Init.Edges (Keys (T), First, W, Write, True, K));
               pragma
                 Assert (Init.Edges (Keys (T), First, W, End_At, False, K));
               Stamp := [others => [others => 0]];
               Init.Initial_Tables (Keys (T), First, W, Write, Stamp, True, K);
               Init.Start (Keys (T), First, K, W, SA);
            end Set_Up;
         begin
            Set_Up;
            Init.Empty_Clocks (Keys (T), First, W);
            Prime;
            for R in 1 .. Left_Total + 1 loop
               pragma Loop_Invariant (QM.Ready (W, SA, True, R));
               pragma
                 Loop_Invariant
                   (QM.Tables (Keys (T), First, W, Write, Stamp, True, R));
               pragma
                 Loop_Invariant
                   (Group = QM.Clock (Keys (T), First, W, True, R - 1));
               exit when R > Left_Total;
               Scan_Row (True, R, 0, Write);
            end loop;
            Init.Completed_Heads (Keys (T), First, W, Write, Stamp);
            Init.Before_Reverse (Keys (T), First, W, SA);
            for C in 0 .. K loop
               pragma Loop_Invariant (Init.Reversed_Through (W, SA, C));
               exit when C = K;
               Flip_Bucket (C);
            end loop;
            Stamp := [others => [others => 0]];
            Group := 0;
            Init.Start_Reverse (Keys (T), First, K, W, SA);
            Init.Initial_Tables (Keys (T), First, W, End_At, Stamp, False, K);
            for R in reverse 0 .. Right_Total loop
               pragma Loop_Invariant (QM.Ready (W, SA, False, R));
               pragma
                 Loop_Invariant
                   (QM.Tables (Keys (T), First, W, End_At, Stamp, False, R));
               pragma
                 Loop_Invariant
                   (Group = QM.Clock (Keys (T), First, W, False, R + 1));
               exit when R = 0;
               Scan_Row (False, R, Right_Base, End_At);
            end loop;
            Init.Named (Keys (T), Pos, W, SA);
            if Mode = Supplied then
               Ordered_Buffer (1 .. M) := SA (1 .. M);
               Rank_Landmarks (Ordered_Buffer (1 .. M), SA (1 .. N / 2));
               Reseed (T, Pos, Ordered_Buffer (1 .. M), Hist, Tail, SA);
            else
               declare
                  Ordered : Slots (Pos'Range) := SA (1 .. M);
               begin
                  Rank_Landmarks (Ordered, SA (1 .. N / 2));
                  Reseed (T, Pos, Ordered, Hist, Tail, SA);
               end;
            end if;
         end Order_LMS;

         procedure Restore (SA : in out Slots)
         with
           Always_Terminates,
           Pre  =>
             Admissible (T, K)
             and then N >= 2
             and then Order.Seeded (Keys (T), SA)
             and then (for all C in Alphabet =>
                         Head (C) = Through (Keys (T), 1, C) + 1
                         and then Tail (C) = Through (Keys (T), 1, C + 1)),
           Post => Induction.At_Ranks (Keys (T), SA)
         is
            package Proof renames Restore_Model;
            W : constant Proof.Witness := Proof.Model (Keys (T), SA)
            with Ghost;
         begin
            Proof.Start (Keys (T), W, SA, Head);
            declare
               Old_SA   : constant Slots := SA
               with Ghost;
               Old_Head : constant Buckets := Head
               with Ghost;
               C        : constant Natural := Code (N);
            begin
               Proof.Prepare (Keys (T), W, SA, Head, True, 0);
               pragma Assert (Keys (T) (N) = C + 1);
               SA (Head (C)) := Tags.Store (N, T (N - 1) < T (N));
               Head (C) := Head (C) + 1;
               Proof.Advance
                 (Keys (T), W, Old_SA, SA, Old_Head, Head, True, 0);
            end;
            for I in SA'Range loop
               pragma
                 Loop_Invariant
                   (Proof.In_State (Keys (T), W, SA, Head, True, I));
               declare
                  Old_SA   : constant Slots := SA
                  with Ghost;
                  Old_Head : constant Buckets := Head
                  with Ghost;
                  V        : constant Integer := SA (I);
               begin
                  Proof.Prepare (Keys (T), W, SA, Head, True, I);
                  SA (I) := Tags.Toggle (V);
                  if V in 2 .. Tags.Flag - 1 then
                     declare
                        P : constant Positive := V - 1;
                        C : constant Natural := Code (P);
                     begin
                        pragma
                          Assert
                            (P = Proof.Emit (Keys (T), W, True, I)
                               and then Keys (T) (P) = C + 1);
                        SA (Head (C)) :=
                          Tags.Store (P, T (Positive'Max (1, P - 1)) < T (P));
                        Head (C) := Head (C) + 1;
                     end;
                  end if;
                  Proof.Advance
                    (Keys (T), W, Old_SA, SA, Old_Head, Head, True, I);
               end;
            end loop;
            Proof.Turn (Keys (T), W, SA, Head, Tail);
            for I in reverse SA'Range loop
               pragma
                 Loop_Invariant
                   (Proof.In_State (Keys (T), W, SA, Tail, False, I));
               declare
                  Old_SA   : constant Slots := SA
                  with Ghost;
                  Old_Tail : constant Buckets := Tail
                  with Ghost;
                  V        : constant Integer := SA (I);
               begin
                  Proof.Prepare (Keys (T), W, SA, Tail, False, I);
                  SA (I) := Tags.Payload (V);
                  if V in 2 .. Tags.Flag - 1 then
                     declare
                        P : constant Positive := V - 1;
                        C : constant Natural := Code (P);
                     begin
                        pragma
                          Assert
                            (P = Proof.Emit (Keys (T), W, False, I)
                               and then Keys (T) (P) = C + 1);
                        SA (Tail (C)) :=
                          Tags.Store (P, T (Positive'Max (1, P - 1)) > T (P));
                        Tail (C) := Tail (C) - 1;
                     end;
                  end if;
                  Proof.Advance
                    (Keys (T), W, Old_SA, SA, Old_Tail, Tail, False, I);
               end;
            end loop;
            Proof.Finish (Keys (T), W, SA, Tail);
         end Restore;
      begin
         Done := True;
         if N <= 1 then
            SA := [others => 1];
            return;
         end if;
         Scan (T, K, Hist, SA, M);
         if Mode = Without_Landmarks and then M > 0 then
            --  This attempt has no input-sized scratch and must not recurse.
            SA := [others => 1];
            Done := False;
            return;
         end if;
         Bucket_Bounds (T, Hist, Head, Tail);
         if M > 0 and then Mode = Supplied then
            Landmarks_Buffer (1 .. M) := SA (N - M + 1 .. N);
            pragma Assert (Landmarks (Keys (T), Landmarks_Buffer (1 .. M)));
            Names.Landmark_Spacing (Keys (T), Landmarks_Buffer (1 .. M));
            Order_LMS (Landmarks_Buffer (1 .. M), SA);
         elsif M > 0 then
            declare
               Size : constant Natural := M;
               Pos  : constant Slots (1 .. Size) := SA (N - M + 1 .. N);
            begin
               pragma Assert (Landmarks (Keys (T), Pos));
               BWT_Induced.Suffixes.Fast.Names.Landmark_Spacing
                 (Keys (T), Pos);
               Order_LMS (Pos, SA);
            end;
         else
            SA := [others => 0];
         end if;
         pragma Assert (Order.Seeded (Keys (T), SA));
         Restore (SA);
         Induction.Complete_Order (Keys (T), SA);
      end Sort;

      procedure Sort (T : Symbols; K : Positive; SA : out Slots) is
         Empty_Landmarks, Empty_Ordered : Slots (1 .. 0) := [];
         No_Ranking                     : Ranking_Storage (0, 0);
         Done                           : Boolean;
      begin
         Sort
           (T, K, SA, Empty_Landmarks, Empty_Ordered, No_Ranking, Local, Done);
      end Sort;
   end Alphabet_Sort;
   package Integers is new Alphabet_Sort (Integer, Slots, Number_Data);
   package Bytes is new Alphabet_Sort (Character, String, Byte_Data);
   package Shorts is new Alphabet_Sort (Short_Symbol, Short_Text, Short_Data);

   procedure Sort_Names
     (T    : Slots;
      K    : Positive;
      SA   : out Slots;
      Mode : Storage_Mode;
      Done : out Boolean)
   is
      No_Ranking                     : Ranking_Storage (0, 0);
      Empty_Landmarks, Empty_Ordered : Slots (1 .. 0) := [];
   begin
      Integers.Sort
        (T, K, SA, Empty_Landmarks, Empty_Ordered, No_Ranking, Mode, Done);
   end Sort_Names;

   procedure Construct_Into
     (S : String; Work : in out Workspace; Result : out Positions)
   is
      SA   : Slots renames Work.Rows (1 .. S'Length);
      Done : Boolean;
   begin
      Bytes.Sort
        (S,
         256,
         SA,
         Work.Landmarks,
         Work.Ordered,
         Work.Ranking,
         Supplied,
         Done);
      Result := [others => 1];
      for I in Result'Range loop
         Result (I) := SA (I);
         pragma Loop_Invariant (for all J in 1 .. I => Result (J) = SA (J));
      end loop;
      Decode (S, No_Boundaries, 0, Byte_Data.Keys (S), SA, Result);
   end Construct_Into;

   function Construct (S : String; Stops : Boundaries) return Positions is
      Docs : Natural := 0;
   begin
      for I in Stops'Range loop
         Docs := Docs + Boolean'Pos (Stops (I));
         pragma Loop_Invariant (Docs = Ends_Through (Stops, I));
      end loop;
      --  Each document end adds a symbol to the alphabet. Once these
      --  occupy a fifth of the input, the queue tables dominate SA-IS.
      if Docs > 0 and then 5 * Docs >= S'Length then
         return Collections.Construct (S, Stops, Docs);
      end if;
      declare
         SA   : Slots (S'Range);
         Text : Numbers (S'Range)
         with Ghost;
      begin
         if Stops'Length = 0 then
            Bytes.Sort (S, 256, SA);
            Text := Byte_Data.Keys (S);
         else
            if Docs <= 65536 - 256 then
               declare
                  T : Short_Text (S'Range);
               begin
                  Shorts.Documents (S, Stops, Docs, T);
                  Shorts.Sort (T, Docs + 256, SA);
                  Text := Short_Data.Keys (T);
               end;
            else
               declare
                  T : Slots (S'Range);
               begin
                  Integers.Documents (S, Stops, Docs, T);
                  Integers.Sort (T, Docs + 256, SA);
                  Text := Number_Data.Keys (T);
               end;
            end if;
         end if;
         declare
            Result : constant Positions := [for I in SA'Range => SA (I)];
         begin
            Decode (S, Stops, Docs, Text, SA, Result);
            return Result;
         end;
      end;
   end Construct;
end BWT_Induced.Suffixes.Fast;
