package body Editing
  with SPARK_Mode
is
   function Slice (B : Text; From, Stop : Position) return Wide_Wide_String
   is (B.Data (From .. Stop - 1));

   function Element (B : Text; P : Positive) return Wide_Wide_Character
   is (B.Data (P));

   procedure Load (B : out Text; Value : Wide_Wide_String) is
   begin
      B := Empty;
      B.Data (1 .. Value'Length) := Value;
   end Load;

   procedure Set_Element
     (B : in out Text; P : Positive; C : Wide_Wide_Character) is
   begin
      B.Data (P) := C;
   end Set_Element;

   function Line_Of (B : Text; P : Position) return Position is
      Line : Position := 1;
   begin
      for I in 1 .. P - 1 loop
         if Element (B, I) = LF then
            Line := Line + 1;
         end if;
         pragma Loop_Invariant (Line <= I + 1);
         pragma Loop_Invariant (Static => Line = 1 + Breaks (B, I));
      end loop;
      return Line;
   end Line_Of;

   procedure Append
     (Target     : in out Text;
      Offset     : Length;
      B          : Text;
      N          : Length;
      From, Stop : Position;
      Item       : Wide_Wide_String;
      Written    : Length)
   is
      Mid : constant Length := Written - Item'Length;
   begin
      Target.Data (Offset + 1 .. Mid) := B.Data (1 .. N) (From .. Stop - 1);
      Target.Data (Mid + 1 .. Written) := Item;
   end Append;

   procedure Replace
     (Buffer          : in out Text;
      N               : in out Length;
      From, Until_Pos : Position;
      Item            : Wide_Wide_String;
      Accepted        : out Boolean)
   is
      Keep : constant Length := N - (Until_Pos - From);
   begin
      Accepted := Item'Length <= Max - Keep;
      if Accepted then
         Buffer.Data (From + Item'Length .. Keep + Item'Length) :=
           Buffer.Data (Until_Pos .. N);
         Buffer.Data (From .. From - 1 + Item'Length) := Item;
         N := Keep + Item'Length;
      end if;
   end Replace;

   function Start (B : Text; P : Position) return Position is
      Q : Position := P;
   begin
      while Q > 1 and then Element (B, Q - 1) /= LF loop
         Q := Q - 1;
         pragma Loop_Variant (Decreases => Q);
         pragma
           Loop_Invariant
             (Runtime => Q < P,
              Static => (for all I in Q .. P - 1 => Element (B, I) /= LF));
      end loop;
      return Q;
   end Start;

   function Finish (B : Text; N : Length; P : Position) return Position is
      Q : Position := P;
   begin
      while Q <= N and then Element (B, Q) /= LF loop
         Q := Q + 1;
         pragma Loop_Variant (Increases => Q);
         pragma
           Loop_Invariant
             (Runtime => Q in P + 1 .. N + 1,
              Static => (for all I in P .. Q - 1 => Element (B, I) /= LF));
      end loop;
      return Q;
   end Finish;

   function Forward
     (B : Text; N : Length; P : Position; Class : Category) return Position
   is
      Q : Position := P;
   begin
      while Q <= N and then Kind (Element (B, Q)) = Class loop
         Q := Q + 1;
         pragma Loop_Invariant (Q in P .. N + 1);
         pragma
           Loop_Invariant
             (Static =>
                (for all I in P .. Q - 1 => Kind (Element (B, I)) = Class));
         pragma Loop_Variant (Increases => Q);
      end loop;
      return Q;
   end Forward;

   function Back (B : Text; P : Position; Class : Category) return Position is
      Q : Position := P;
   begin
      while Q > 1 and then Kind (Element (B, Q - 1)) = Class loop
         Q := Q - 1;
         pragma Loop_Invariant (Q <= P);
         pragma
           Loop_Invariant
             (Static =>
                (for all I in Q .. P - 1 => Kind (Element (B, I)) = Class));
         pragma Loop_Variant (Decreases => Q);
      end loop;
      return Q;
   end Back;

   procedure Move
     (B      : Text;
      N      : Length;
      S      : in out Selection;
      Goal   : in out Position;
      How    : Motion;
      Extend : Boolean;
      Count  : Positive)
   is

      O     : constant Selection := Origin (B, N, S, How, Extend);
      P     : Position := O.Head;
      Prior : Position;
      Fixed : Boolean := False;
   begin
      for I in 1 .. Count loop
         --  Once an intermediate step leaves P unchanged, later
         --  intermediate steps cannot move it either. Avoid rescanning
         --  a long last line for each remaining count.
         if not Fixed or I = Count then
            Prior := P;
            P := Advance (B, N, P, Goal, How, I = 1, I = Count);
            Fixed := I > 1 and I < Count and P = Prior;
         end if;
         pragma
           Loop_Invariant
             (Static =>
                (if Fixed
                 then
                   P <= N + 1
                   and then P = Advance (B, N, P, Goal, How, False, False)));
         pragma Loop_Invariant (P <= N + 1);
         pragma
           Loop_Invariant
             (Static => P = Walk (B, N, O.Head, Goal, How, Count, I));
      end loop;
      S := Endpoints (N, O.Anchor, P, How, Extend);
      if How not in Up | Down then
         Goal := S.Head - Start (B, S.Head) + 1;
      end if;
   end Move;
end Editing;
