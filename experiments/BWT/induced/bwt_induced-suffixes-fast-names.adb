package body BWT_Induced.Suffixes.Fast.Names
  with SPARK_Mode
is
   procedure Landmark_Spacing (Text : Numbers; Pos : Slots) is
   begin
      for I in Pos'Range loop
         for J in I + 1 .. Pos'Last loop
            pragma Loop_Invariant (Pos (I) + 1 < Pos (J));
            pragma
              Loop_Invariant
                (for all Q in I + 1 .. J => Pos (I) / 2 < Pos (Q) / 2);
         end loop;
         pragma
           Loop_Invariant
             (for all P in 1 .. I =>
                (for all Q in P + 1 .. Pos'Last => Pos (P) / 2 < Pos (Q) / 2));
      end loop;
   end Landmark_Spacing;

   function Signed_Row (List : Slots; P : Positive) return Positive is
   begin
      for I in List'Range loop
         if abs List (I) = P then
            return I;
         end if;
         pragma Loop_Invariant (for all J in 1 .. I => abs List (J) /= P);
      end loop;
      return 1;
   end Signed_Row;

   procedure Group_Relation (List : Slots; I, J : Positive) is
   begin
      if I < J then
         Group_Relation (List, I + 1, J);
      end if;
   end Group_Relation;

   procedure Map_Order
     (Text : Numbers; Pos, A, Rows : Slots; Capacity : Natural) is
   begin
      for I in Rows'Range loop
         pragma Assert (for some P of Pos => P = Rows (I));
         pragma Assert (Signed_Row (Pos, Rows (I)) = A (I));
         pragma
           Loop_Invariant
             (for all J in 1 .. I =>
                Rows (J) > 0
                and then (for some P of Pos => P = Rows (J))
                and then Signed_Row (Pos, Rows (J)) = A (J));
      end loop;
   end Map_Order;

   procedure Index_Seeds (Pos : Slots; Index : out Slots) is
   begin
      for I in Pos'Range loop
         Index (Pos (I) / 2) := I;
         pragma
           Loop_Invariant
             (for all J in 1 .. I =>
                Index (Pos (J) / 2)'Initialized
                and then Index (Pos (J) / 2) = J);
      end loop;
   end Index_Seeds;

   procedure Recover_Ranks (Pos, List, A, Rank : Slots; Capacity : Natural)
   with
     Ghost,
     Relaxed_Initialization => (A, Rank),
     Pre                    =>
       Tagged_Seeds (Pos, List, Capacity)
       and then A'First = 1
       and then A'Last = Pos'Last
       and then Rank'First = 1
       and then Rank'Last = Pos'Last
       and then (for all I in A'Range =>
                   A (I)'Initialized
                   and then A (I) in Pos'Range
                   and then Pos (A (I)) = abs List (I)
                   and then Rank (A (I))'Initialized
                   and then Rank (A (I)) = End_Of_Group (List, I)),
     Post                   =>
       Rank'Initialized
       and then (for all I in Pos'Range =>
                   Rank (I) in Pos'Range
                   and then Rank (I) = Initial_Text (Pos, List, Capacity) (I))
   is
   begin
      for I in Pos'Range loop
         declare
            R : constant Positive := Signed_Row (List, Pos (I))
            with Ghost;
         begin
            pragma Assert (Pos (A (R)) = Pos (I));
            pragma Assert (A (R) = I);
            pragma Assert (Rank (I) = End_Of_Group (List, R));
            pragma Assert (Rank (I) in Pos'Range);
         end;
         pragma
           Loop_Invariant
             (for all J in 1 .. I =>
                Rank (J)'Initialized
                and then Rank (J) in Pos'Range
                and then Rank (J) = Initial_Text (Pos, List, Capacity) (J));
      end loop;
   end Recover_Ranks;

   procedure Initial_Groups
     (Pos, List, Index : Slots;
      A, Rank          : out Slots;
      Open             : out Groups.Group_List;
      Count            : out Natural)
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Starts_Group);
      M    : constant Positive := Pos'Length;
      Last : Positive := M;

      procedure Resolve (V : Integer; P : out Positive)
      with
        Inline,
        Pre  =>
          Index'First = 1
          and then Index'Last >= 0
          and then Spaced (Pos, Index'Last)
          and then V in 1 - BWT.Max_Length .. BWT.Max_Length - 1
          and then (for some Q of Pos => Q = abs V)
          and then (for all I in Pos'Range =>
                      Index (Pos (I) / 2)'Initialized
                      and then Index (Pos (I) / 2) = I),
        Post => P in Pos'Range and then Pos (P) = abs V
      is
      begin
         P := Index (abs V / 2);
      end Resolve;

      procedure Record_Row (I, P, Bound : Positive; Rows, Ranks : in out Slots)
      with
        Inline,
        Relaxed_Initialization => (Rows, Ranks),
        Pre                    =>
          Rows'First = 1
          and then Ranks'First = 1
          and then Pos'First = 1
          and then List'First = 1
          and then List'Last < BWT.Max_Length
          and then List'Last = Rows'Last
          and then Ranks'Last = Pos'Last
          and then I in List'Range
          and then P in Pos'Range
          and then Bound = End_Of_Group (List, I)
          and then (for all V of List => V > Integer'First)
          and then Pos (P) = abs List (I)
          and then (for all J in I + 1 .. Rows'Last =>
                      Rows (J)'Initialized
                      and then Rows (J) in Pos'Range
                      and then Rows (J) /= P
                      and then Pos (Rows (J)) = abs List (J)
                      and then Ranks (Rows (J))'Initialized
                      and then Ranks (Rows (J)) = End_Of_Group (List, J)),
        Post                   =>
          (for all J in I .. Rows'Last =>
             Rows (J)'Initialized
             and then Rows (J) in Pos'Range
             and then Pos (Rows (J)) = abs List (J)
             and then Ranks (Rows (J))'Initialized
             and then Ranks (Rows (J)) = End_Of_Group (List, J))
      is
      begin
         Rows (I) := P;
         Ranks (P) := Bound;
      end Record_Row;
   begin
      Count := 0;
      for I in reverse 1 .. M loop
         declare
            V : constant Integer := List (I);
            P : Positive;
         begin
            if V < 0 then
               if Last > I + 1 then
                  pragma Assert (Last = End_Of_Group (List, I + 1));
                  Groups.Append (Open, Count, M, I + 1, Last);
               end if;
               Last := I;
            end if;
            Resolve (V, P);
            pragma Assert (for all J in I + 1 .. M => abs List (J) /= abs V);
            pragma Assert (for all J in I + 1 .. M => A (J) /= P);
            Record_Row (I, P, Last, A, Rank);
         end;
         pragma Loop_Invariant (Last = End_Of_Group (List, I));
         pragma Loop_Invariant (Groups.Descending (Open, Count, M));
         pragma Loop_Invariant (Count = 0 or else Last < Open (Count).First);
         pragma Loop_Invariant (for all G in 1 .. Count => Open (G).First > I);
         pragma
           Loop_Invariant
             (for all G in 1 .. Count => Starts_Group (List, Open (G).First));
         pragma
           Loop_Invariant
             (for all G in 1 .. Count =>
                Open (G).Last = End_Of_Group (List, Open (G).First));
         pragma
           Loop_Invariant
             (for all J in I .. M =>
                A (J)'Initialized
                and then A (J) in Pos'Range
                and then Pos (A (J)) = abs List (J)
                and then Rank (A (J))'Initialized
                and then Rank (A (J)) = End_Of_Group (List, J));
         pragma Loop_Invariant (for all J in I .. Last - 1 => List (J) >= 0);
         pragma Loop_Invariant (List (Last) < 0);
         pragma
           Loop_Invariant
             (for all J in Last + 1 .. M - 1 =>
                (if List (J) >= 0
                 then
                   (for some G in 1 .. Count =>
                      J in Open (G).First .. Open (G).Last - 1)));
      end loop;
      if Last > 1 then
         Groups.Append (Open, Count, M, 1, Last);
      end if;
      pragma
        Assert
          (for all G in 1 .. Count => Starts_Group (List, Open (G).First));
      pragma
        Assert
          (for all G in 1 .. Count =>
             (Open (G).First = 1 or else List (Open (G).First - 1) < 0)
             and then Open (G).Last = End_Of_Group (List, Open (G).First));
      Recover_Ranks (Pos, List, A, Rank, Index'Last);
   end Initial_Groups;
end BWT_Induced.Suffixes.Fast.Names;
