with Pattern_Bytes.Runs;
with Spark_Regpat.Literals;
with Spark_Regpat.Requirements;
with Spark_Regpat.Rules;
with Spark_Regpat.Segments;
with Spark_Regpat.Guards;    use Spark_Regpat.Guards;
with Regpat_Syntax;          use Regpat_Syntax;
with Pattern_Bytes;
with Spark_Regpat.Prefixes;  use Spark_Regpat.Prefixes;
with Spark_Regpat.Codec;
with Spark_Regpat.Paths;     use Spark_Regpat.Paths;
with Spark_Regpat.Atoms;     use Spark_Regpat.Atoms;
with Spark_Regpat.Search;
with Spark_Regpat.Semantics; use Spark_Regpat.Semantics;

package body Spark_Regpat.Scan
  with SPARK_Mode
is
   procedure Extract
     (Data : String; Base : Natural; S : State; Matches : out Match_Array)
   with
     Post =>
       (Static =>
          (for all I in Matches'Range =>
             Matches (I) = Project (Data, Base, Success (S)) (I)))
   is
   begin
      Matches :=
        [for I in Matches'Range =>
           (if I = 0
            then Location (Data, (Base, S.Here.Pos))
            else Location (Data, Saved (S, I)))];
   end Extract;

   procedure Skip
     (P : Pattern_Matcher; Data : String; W : Span; Base : Natural; F : Filter)
   with
     Ghost => Static,
     Pre   =>
       Within (Data, W, Base)
       and then Base <= Last_Start (Data, W)
       and then F = Prepare (P)
       and then not Possible (P, Data, W, Base, F),
     Post  => Try_From (P, Data, W, Base) = Try_From (P, Data, W, Base + 1)
   is
   begin
      Reject_At (P, Data, W, Initial (P, Base));
   end Skip;

   procedure Skip_Remainder
     (P : Pattern_Matcher; Data : String; W : Span; Base : Natural; F : Filter)
   with
     Ghost => Static,
     Pre   =>
       Within (Data, W, Base)
       and then Base in 1 .. Last_Start (Data, W)
       and then F = Prepare (P)
       and then F.Mode = Guards.Required
       and then (F.H.Op = Begin_Data
                 or (F.H.Op = Begin_Line
                     and (P.Flags and Multiple_Lines) = 0)),
     Post  =>
       Try_From (P, Data, W, Base)
       = Try_From (P, Data, W, Last_Start (Data, W) + 1)
   is
   begin
      for I in Base .. Last_Start (Data, W) loop
         Skip (P, Data, W, I, F);
         pragma
           Loop_Invariant
             (Try_From (P, Data, W, Base) = Try_From (P, Data, W, I + 1));
      end loop;
   end Skip_Remainder;

   --  A required leading atom is a necessary condition at every start.
   --  Specialize the common case to a byte scan outside the VM.
   function Seek
     (P : Pattern_Matcher; Data : String; W : Span; Base : Natural; F : Filter)
      return Natural
   with
     Inline,
     Pre  => Within (Data, W, Base) and Base <= Last_Start (Data, W),
     Post => Seek'Result in Base .. Last_Start (Data, W) + 1;
   pragma Precondition (Static => F = Prepare (P));
   pragma
     Postcondition
       (Static =>
          Try_From (P, Data, W, Base) = Try_From (P, Data, W, Seek'Result));

   function Seek
     (P : Pattern_Matcher; Data : String; W : Span; Base : Natural; F : Filter)
      return Natural
   is
      I    : Natural := Base;
      Last : constant Natural := Last_Start (Data, W);
   begin
      if F.Mode = Unrestricted then
         return Base;
      elsif F.Mode = Guards.Required
        and then (F.H.Op = Begin_Data
                  or else (F.H.Op = Begin_Line
                           and then (P.Flags and Multiple_Lines) = 0))
      then
         if Base = 0 then
            return Base;
         end if;
         Skip_Remainder (P, Data, W, Base, F);
         return Last + 1;
      elsif F.Mode = Letters then
         for J in Base .. W.Hi - 1 loop
            pragma
              Loop_Invariant
                (Static =>
                   Try_From (P, Data, W, Base) = Try_From (P, Data, W, J));
            if Pattern_Bytes.Contains (F.Set, Pattern_Bytes.Byte (Data, J))
            then
               return J;
            end if;
            Skip (P, Data, W, J, F);
         end loop;
      elsif F.H.Op = Literal and then not Caseless (P.Flags) then
         I := Pattern_Bytes.Runs.First (Data, Base, W.Hi, F.H.Arg);
         for J in Base .. I - 1 loop
            Skip (P, Data, W, J, F);
            pragma
              Loop_Invariant
                (Static =>
                   Try_From (P, Data, W, Base) = Try_From (P, Data, W, J + 1));
         end loop;
         pragma
           Assert
             (Static =>
                Try_From (P, Data, W, Base) = Try_From (P, Data, W, I));
         if I = W.Hi and then I = Last then
            Skip (P, Data, W, I, F);
            return I + 1;
         end if;
         return I;
      elsif F.H.Op = Class and then F.PC + Cost (F.H) <= Natural (P.Size) then
         declare
            First : constant Positive := F.PC + Header_Size (F.H) + 1;
         begin
            for J in Base .. W.Hi - 1 loop
               pragma
                 Loop_Invariant
                   (Static =>
                      Try_From (P, Data, W, Base) = Try_From (P, Data, W, J));
               if Codec.Bitmap (P.Code, First, Pattern_Bytes.Byte (Data, J))
               then
                  return J;
               end if;
               Skip (P, Data, W, J, F);
            end loop;
         end;
      else
         while I <= Last and then not Possible (P, Data, W, I, F) loop
            pragma Loop_Variant (Increases => I);
            pragma Loop_Invariant (I in Base .. Last);
            pragma
              Loop_Invariant
                (Static =>
                   Try_From (P, Data, W, Base) = Try_From (P, Data, W, I));
            Skip (P, Data, W, I, F);
            I := I + 1;
         end loop;
         return I;
      end if;
      if Last = W.Hi then
         Skip (P, Data, W, Last, F);
      end if;
      return Last + 1;
   end Seek;

   function Candidate_Start
     (P    : Pattern_Matcher;
      Data : String;
      W    : Span;
      Base : Natural;
      F    : Filter;
      N    : Address) return Natural
   with
     Inline,
     Pre  => Within (Data, W, Base) and Base <= Last_Start (Data, W),
     Post => Candidate_Start'Result in Base .. Last_Start (Data, W) + 1;
   pragma
     Precondition
       (Static =>
          F = Prepare (P)
          and then (if N > 1
                    then
                      not Caseless (P.Flags)
                      and then Straight (P)
                      and then Literals.Prefix (P, N)));
   pragma
     Postcondition
       (Static =>
          Try_From (P, Data, W, Base)
          = Try_From (P, Data, W, Candidate_Start'Result));

   function Candidate_Start
     (P    : Pattern_Matcher;
      Data : String;
      W    : Span;
      Base : Natural;
      F    : Filter;
      N    : Address) return Natural
   is
      I : constant Natural := Seek (P, Data, W, Base, F);
   begin
      if N > 1 and then I <= Last_Start (Data, W) then
         return Literals.Seek (P, Data, W, I, N);
      end if;
      return I;
   end Candidate_Start;

   --  Walk an initial chain of atoms without allocating the register
   --  and continuation arrays. A speculative success is conclusive.
   --  If the preferred path stalls, resume at the first open choice.
   procedure Attempt
     (P          : Pattern_Matcher;
      Data       : String;
      W          : Span;
      Base       : Natural;
      One_Branch : Boolean;
      Found      : out Boolean;
      M          : in out Match_Array)
   with
     Pre  => Within (Data, W, Base),
     Post =>
       (Static =>
          (declare
             V : constant Verdict := Solve (P, Data, W, Initial (P, Base));
           begin
             Found = V.Found
             and then (if Found
                       then
                         (for all I in M'Range =>
                            M (I) = Project (Data, Base, V) (I))
                       else M = M'Old)));
   pragma Precondition (Static => One_Branch = Straight (P));

   procedure Attempt
     (P          : Pattern_Matcher;
      Data       : String;
      W          : Span;
      Base       : Natural;
      One_Branch : Boolean;
      Found      : out Boolean;
      M          : in out Match_Array)
   is
      PC        : Address := 0;
      Pos       : Natural := Base;
      Start_PC  : Address := 0;
      Start_Pos : Natural := Base;
      Certain   : Boolean := True;
   begin
      if One_Branch then
         Open_Chain (P, Data, W, Base);
         while PC < P.Used loop
            pragma Loop_Variant (Increases => PC);
            pragma
              Loop_Invariant
                (PC < P.Used
                   and Within (Data, W, Pos)
                   and Within (Data, W, Start_Pos));
            pragma
              Loop_Invariant
                (Static =>
                   Same
                     (From_PC (P, Data, W, 0, Base),
                      From_PC (P, Data, W, Start_PC, Start_Pos)));
            pragma
              Loop_Invariant
                (Static =>
                   Refines
                     (P,
                      Data,
                      W,
                      From_PC (P, Data, W, 0, Base),
                      PC,
                      (True, Pos, Certain)));
            if Codec.Read (P.Code, PC + 1) >= 32 then
               Consume (P, Data, W, PC, Pos);
               if not Literal_Hit (P, Data, W, PC, Pos) then
                  exit when not Certain;
                  Found := False;
                  return;
               end if;
               Pos := Pos + 1;
               PC := PC + 1;
            elsif Codec.Read (P.Code, PC + 1) in Codec.Assertion_Tag
              and then (P.Flags and Multiple_Lines) = 0
            then
               Check_Anchor (P, Data, W, PC, Pos);
               if not Anchor (P, Data, PC, Pos) then
                  exit when not Certain;
                  Found := False;
                  return;
               end if;
               PC := PC + 1;
            else
               declare
                  H     : constant Instruction := Codec.Decode (P.Code, PC);
                  After : constant Address := Segments.Next (PC, P.Used, H);
                  C     : Candidate;
               begin
                  exit when not Rules.Ordinary (H);
                  C := Advance (P, Data, W, PC, Pos, H, After);
                  if not C.Live then
                     exit when not Certain;
                     Found := False;
                     return;
                  end if;
                  if Certain and then not C.Certain then
                     Start_PC := PC;
                     Start_Pos := Pos;
                     Certain := False;
                  end if;
                  PC := After;
                  Pos := C.Position;
               end;
            end if;
         end loop;
         if PC = P.Used then
            End_Chain (P, Data, W, Pos);
            Found := True;
            M :=
              [for I in M'Range =>
                 (if I = 0 then Location (Data, (Base, Pos)) else No_Match)];
            return;
         elsif not Certain then
            PC := Start_PC;
            Pos := Start_Pos;
         end if;
      end if;
      declare
         K : constant Form := (if One_Branch then Chain else Branch);
         S : State (P.Peak, P.Count) :=
           (P.Peak, P.Count, Start (K, PC, P.Used, Pos), others => <>);
      begin
         if One_Branch then
            Lemma_Same (S, New_Path (P, PC, Pos));
         else
            Lemma_Same (S, Initial (P, Base));
         end if;
         Search.Execute (P, Data, W, S, Found);
         if Found then
            Extract (Data, Base, S, M);
         end if;
      end;
   end Attempt;

   procedure Run
     (P          : Pattern_Matcher;
      Data       : String;
      Matches    : out Match_Array;
      Data_First : Integer;
      Data_Last  : Positive)
   is
      W     : constant Span := Window (Data, Data_First, Data_Last);
      Base  : Natural := W.Lo;
      Found : Boolean;
      Limit : Natural;
   begin
      Matches := [others => No_Match];
      if not Enabled (P) or else Base > Last_Start (Data, W) then
         return;
      end if;
      declare
         Simple : constant Boolean := Straight (P);
         First  : constant Filter := Leading (P, Simple);
         N      : constant Address :=
           (if W.Hi - Base >= 256
              and then Simple
              and then not Caseless (P.Flags)
              and then Codec.Read (P.Code, 1) >= 32
            then Literals.Length (P)
            else 0);
      begin
         Base := Candidate_Start (P, Data, W, Base, First, N);
         if Base > Last_Start (Data, W) then
            return;
         end if;
         --  Only pay for a suffix test after finding a possible start.
         Limit := Last_Start (Data, W) + 1;
         if P.Peak /= 0
           and then Simple
           and then (P.Alternation or else W.Hi - Base > 8)
         then
            Limit := Requirements.Bound (P, Data, W);
         end if;
         while Base < Limit and then Base <= Last_Start (Data, W) loop
            pragma Loop_Variant (Increases => Base);
            pragma Loop_Invariant (Base >= W.Lo);
            pragma
              Loop_Invariant
                (Static =>
                   (for all I in Matches'Range => Matches (I) = No_Match));
            pragma
              Loop_Invariant
                (Static =>
                   Try_From (P, Data, W, W.Lo) = Try_From (P, Data, W, Base));
            Attempt (P, Data, W, Base, Simple, Found, Matches);
            if Found then
               return;
            end if;
            Base := Base + 1;
            exit when Base >= Limit or else Base > Last_Start (Data, W);
            Base := Candidate_Start (P, Data, W, Base, First, N);
         end loop;
      end;
   end Run;
end Spark_Regpat.Scan;
