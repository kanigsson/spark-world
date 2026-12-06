with Text_Lines;        use Text_Lines;
with Unified_Inversion; use Unified_Inversion;

package body Unified_Diff_Output
  with SPARK_Mode
is
   Empty_Patch : constant String := "";
   Names       : constant String :=
     "--- old" & ASCII.LF & "+++ new" & ASCII.LF;

   function Replacement (Old, Target : String; A, B : Boundaries) return String
   with
     Pre  =>
       File_OK (Old)
       and then File_OK (Target)
       and then Indexed (Old, A)
       and then Indexed (Target, B)
       and then (A'Last > 0 or B'Last > 0),
     Post => Reconstructs (Old, Target, Replacement'Result)
   is
      Minus     : constant Span := (0, A'Last);
      Plus      : constant Span := (0, B'Last);
      H         : constant String := Image (Minus, Plus);
      subtype Header_End is Offset range 0 .. 128;
      Begin_Old : constant Header_End := Names'Length + H'Length + 1;
      Begin_New : constant Offset := Begin_Old + Wire_End (Old, A, A'Last);
      function Removed (I : Natural) return Cursor
      is ((Source    => A (I),
           Patch     => Begin_Old + Wire_End (Old, A, I),
           Old_Lines => I,
           New_Lines => 0,
           Gap       => 0,
           Old_Left  => A'Last - I,
           New_Left  => B'Last,
           Sealed    => False))
      with
        Ghost,
        Pre  =>
          File_OK (Old)
          and then Indexed (Old, A)
          and then I in A'Range
          and then B'Last in 0 .. Max_File
          and then Begin_Old <= 128,
        Post => Fits (Removed'Result, Old'Length, Max_Input);

      function Added (I : Natural) return Cursor
      is ((Source    => Old'Length,
           Patch     => Begin_New + Wire_End (Target, B, I),
           Old_Lines => A'Last,
           New_Lines => I,
           Gap       => 0,
           Old_Left  => 0,
           New_Left  => B'Last - I,
           Sealed    => (I = B'Last and then Incomplete (Target))))
      with
        Ghost,
        Pre  =>
          File_OK (Target)
          and then Indexed (Target, B)
          and then I in B'Range
          and then Old'Length <= Max_File
          and then A'Last in 0 .. Old'Length
          and then Begin_New <= 128 + 2 * Max_File + Marker'Length + 1,
        Post => Fits (Added'Result, Old'Length, Max_Input);

      procedure Verify (Wire : String)
      with
        Ghost,
        Pre  =>
          File_OK (Old)
          and then File_OK (Target)
          and then Indexed (Old, A)
          and then Indexed (Target, B)
          and then (A'Last > 0 or B'Last > 0)
          and then Minus = (0, A'Last)
          and then Plus = (0, B'Last)
          and then H = Image (Minus, Plus)
          and then H'First = 1
          and then Begin_Old = Names'Length + H'Length + 1
          and then Begin_New = Begin_Old + Wire_End (Old, A, A'Last)
          and then Wire'First = 1
          and then Wire'Last = Begin_New + Wire_End (Target, B, B'Last)
          and then Starts (Wire, 0, "--- ")
          and then Starts (Wire, 8, "+++ ")
          and then Wire (1 .. Names'Length) = Names
          and then Wire (Names'Length + 1 .. Begin_Old - 1) = H
          and then Wire (Begin_Old) = ASCII.LF
          and then Encoded (Wire (Begin_Old + 1 .. Begin_New), Old, A, '-')
          and then Encoded (Wire (Begin_New + 1 .. Wire'Last), Target, B, '+')
          and then not Has_Nul (Wire),
        Post => Reconstructs (Old, Target, Wire)
      is
         After_Names : constant Cursor :=
           (Start with delta Patch => Names'Length);
      begin
         Find_End (Wire, 0, 8);
         Find_End (Wire, 8, Names'Length);
         Open_File (Old, Wire, 8, Names'Length);
         Range_Step (Old, Wire, After_Names, Minus, Plus, Begin_Old);
         pragma
           Assert
             (Step (Old, Wire, After_Names) = (Consume, Removed (0), 1, 0));
         pragma Assert (Added (B'Last).Patch = Wire'Last);
         Terminal (Old, Wire, Added (B'Last));
         End_Proof (Old, Wire, Target, Added (B'Last));
         for I in reverse 1 .. B'Last loop
            pragma
              Loop_Invariant (Describes (Old, Wire, Target, Added (I), B (I)));
            declare
               P    : constant Cursor := Added (I - 1);
               Q    : constant Cursor := Added (I);
               Line : constant String := Row (Target, B, I);
            begin
               Read_Row (Wire, Target, B, '+', Begin_New, Wire'Last, I);
               pragma Assert (Q.Patch <= Wire'Last);
               pragma
                 Assert
                   (Wire (P.Patch + 1 .. Q.Patch) = Record_Image ('+', Line));
               if I < B'Last then
                  Read_Row (Wire, Target, B, '+', Begin_New, Wire'Last, I + 1);
                  pragma Assert (Wire (Q.Patch + 1) = '+');
               end if;
               Body_Step (Old, Wire, Line, P, '+', Old'Length, Q.Patch);
               pragma
                 Assert
                   (Following (P, '+', Old'Length, Q.Patch, Incomplete (Line))
                      = Q);
               pragma
                 Assert
                   (Step (Old, Wire, P).Kind = Copy_Patch
                      and then Width (Step (Old, Wire, P)) = Line'Length);
               pragma
                 Assert
                   (Target (B (I - 1) + 1 .. B (I))
                      = Wire (P.Patch + 2 .. P.Patch + 1 + Line'Length));
               Prepend_Proof (Old, Wire, Target, P, B (I - 1));
            end;
         end loop;
         pragma Assert (Removed (A'Last) = Added (0));
         for I in reverse 1 .. A'Last loop
            pragma
              Loop_Invariant (Describes (Old, Wire, Target, Removed (I), 0));
            declare
               P    : constant Cursor := Removed (I - 1);
               Q    : constant Cursor := Removed (I);
               Line : constant String := Row (Old, A, I);
            begin
               Read_Row (Wire, Old, A, '-', Begin_Old, Begin_New, I);
               pragma Assert (Q.Patch <= Begin_New);
               pragma
                 Assert
                   (Wire (P.Patch + 1 .. Q.Patch) = Record_Image ('-', Line));
               if I < A'Last then
                  Read_Row (Wire, Old, A, '-', Begin_Old, Begin_New, I + 1);
                  pragma Assert (Wire (Q.Patch + 1) = '-');
               elsif B'Last > 0 then
                  Read_Row (Wire, Target, B, '+', Begin_New, Wire'Last, 1);
                  pragma Assert (Wire (Q.Patch + 1) = '+');
               end if;
               Body_Step (Old, Wire, Line, P, '-', Q.Source, Q.Patch);
               pragma
                 Assert
                   (Following (P, '-', Q.Source, Q.Patch, Incomplete (Line))
                      = Q);
               pragma Assert (Step (Old, Wire, P) = (Consume, Q, 1, 0));
               Prepend_Silent (Old, Wire, Target, P, Q);
            end;
         end loop;
         pragma Assert (Describes (Old, Wire, Target, Removed (0), 0));
         Prepend_Silent (Old, Wire, Target, After_Names, Removed (0));
         Prepend_Silent (Old, Wire, Target, Start, After_Names);
      end Verify;
   begin
      return
         Wire : String (1 .. Begin_New + Wire_End (Target, B, B'Last)) :=
           [others => ' ']
      do
         Wire (1 .. Names'Length) := Names;
         Wire (Names'Length + 1 .. Begin_Old - 1) := H;
         Wire (Begin_Old) := ASCII.LF;
         Write (Old, A, '-', Wire (Begin_Old + 1 .. Begin_New));
         Write (Target, B, '+', Wire (Begin_New + 1 .. Wire'Last));
         Verify (Wire);
      end return;
   end Replacement;

   function Render (Old, Target, Proposal : String) return String is
   begin
      if Matches (Old, Proposal, Target) then
         pragma Assert (Reconstructs (Old, Target, Proposal));
         return Proposal;
      elsif Old'Length = 0 and Target'Length = 0 then
         Terminal (Old, Empty_Patch, Start);
         End_Proof (Old, Empty_Patch, Target, Start);
         pragma Assert (Reconstructs (Old, Target, Empty_Patch));
         return Empty_Patch;
      end if;
      return Replacement (Old, Target, Index (Old), Index (Target));
   end Render;
   procedure Lemma_Roundtrip (Old, Target, Proposal : String) is
      Wire   : constant String := Render (Old, Target, Proposal);
      Buffer : String (1 .. Old'Length + Wire'Length);
      Result : Outcome;
   begin
      Apply (Old, Wire, Buffer, Result);
      pragma Assert (Result = (True, Target'Length));
      for I in Target'Range loop
         pragma Assert (Buffer (I) = Byte_At (Old, Wire, Start, I));
         pragma
           Loop_Invariant (for all J in 1 .. I => Buffer (J) = Target (J));
      end loop;
      pragma Assert (Buffer (1 .. Result.Length) = Target);
   end Lemma_Roundtrip;
end Unified_Diff_Output;
