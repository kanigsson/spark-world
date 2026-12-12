package body SAT.DIMACS
  with SPARK_Mode
is
   subtype Number is Natural range 0 .. Max_Variables;
   subtype Signed is Integer range -Max_Variables .. Max_Variables;

   function Horizontal (C : Character) return Boolean
   is (C in ' ' | ASCII.HT);
   function EOL (C : Character) return Boolean
   is (C in ASCII.CR | ASCII.LF);

   --  Fold the prefix character by character. A comment starts at
   --  the first non-blank on a line. Token is an absorbing state.
   type Line_State is (Inside_Line, Line_Start, Comment, Token);
   function Scan (State : Line_State; C : Character) return Line_State
   is (if State = Token
       then Token
       elsif EOL (C)
       then Line_Start
       elsif State = Comment or else Horizontal (C)
       then State
       elsif State = Line_Start and then C = 'c'
       then Comment
       else Token);

   function Scanned (Prefix : String) return Line_State
   is (if Prefix'Length = 0
       then (if Prefix'First = 1 then Line_Start else Inside_Line)
       else
         Scan
           (Scanned (Prefix (Prefix'First .. Prefix'Last - 1)),
            Prefix (Prefix'Last)))
   with
     Ghost,
     Subprogram_Variant => (Decreases => Prefix'Length),
     Pre                => Prefix'First >= 1;

   --  From is the beginning of the file or immediately after a token.
   function Skip (Text : String; From : Positive) return Positive
   with
     Pre  =>
       Text'First = 1
       and Text'Last in 0 .. Positive'Last - 1
       and From - 1 <= Text'Last,
     Post =>
       Skip'Result in From .. Text'Last + 1
       and then Scanned (Text (From .. Skip'Result - 1)) /= Token
       and then (if Skip'Result <= Text'Last
                 then Scanned (Text (From .. Skip'Result)) = Token)
   is
      State : Line_State := (if From = 1 then Line_Start else Inside_Line);
   begin
      for I in From .. Text'Last loop
         State := Scan (State, Text (I));
         if State = Token then
            return I;
         end if;
         pragma
           Loop_Invariant
             (State /= Token and State = Scanned (Text (From .. I)));
      end loop;
      return Text'Last + 1;
   end Skip;

   function Spaces (Text : String; From : Positive) return Positive
   with
     Pre  =>
       Text'First = 1
       and Text'Last in 0 .. Positive'Last - 1
       and From - 1 <= Text'Last,
     Post =>
       Spaces'Result in From .. Text'Last + 1
       and then (for all I in From .. Spaces'Result - 1 =>
                   Horizontal (Text (I)))
       and then (Spaces'Result > Text'Last
                 or else not Horizontal (Text (Spaces'Result)))
   is
   begin
      for I in From .. Text'Last loop
         if not Horizontal (Text (I)) then
            return I;
         end if;
         pragma
           Loop_Invariant (for all J in From .. I => Horizontal (Text (J)));
      end loop;
      return Text'Last + 1;
   end Spaces;

   --  Fold a decimal prefix in base ten, saturating at the first value
   --  outside the supported range.
   subtype Magnitude is Natural range 0 .. Max_Variables + 1;
   function Decimal (Text : String) return Magnitude
   is (if Text'Length = 0
       then 0
       else
         Magnitude'Min
           (Max_Variables + 1,
            10
            * Decimal (Text (Text'First .. Text'Last - 1))
            + Character'Pos (Text (Text'Last))
            - Character'Pos ('0')))
   with
     Ghost,
     Subprogram_Variant => (Decreases => Text'Length),
     Pre                => (for all C of Text => C in '0' .. '9');

   type Numeral is record
      Status : Parse_Status;
      Value  : Number;
      Next   : Positive;
   end record;
   function Read (Text : String; From : Positive) return Numeral
   with
     Pre  =>
       Text'First = 1
       and Text'Last in 0 .. Positive'Last - 1
       and From - 1 <= Text'Last,
     Post =>
       Read'Result.Next in From .. Text'Last + 1
       and then (if Read'Result.Status = Invalid_Input
                 then (From > Text'Last or else Text (From) not in '0' .. '9')
                 else
                   Read'Result.Next > From
                   and then (for all I in From .. Read'Result.Next - 1 =>
                               Text (I) in '0' .. '9')
                   and then (if Read'Result.Status = Capacity_Exceeded
                             then
                               Decimal (Text (From .. Read'Result.Next - 1))
                               > Max_Variables
                             else
                               Decimal (Text (From .. Read'Result.Next - 1))
                               = Read'Result.Value
                               and then (Read'Result.Next > Text'Last
                                         or else Text (Read'Result.Next)
                                                 not in '0' .. '9')))
   is
      N : Number := 0;
      P : Positive := From;
   begin
      if P > Text'Last or else Text (P) not in '0' .. '9' then
         return (Invalid_Input, 0, P);
      end if;
      while P <= Text'Last and then Text (P) in '0' .. '9' loop
         pragma Loop_Invariant (P >= From);
         pragma
           Loop_Invariant
             (for all I in From .. P - 1 => Text (I) in '0' .. '9');
         pragma Loop_Invariant (N = Decimal (Text (From .. P - 1)));
         pragma Loop_Variant (Increases => P);
         declare
            V : constant Natural :=
              10 * N + Character'Pos (Text (P)) - Character'Pos ('0');
         begin
            if V > Max_Variables then
               return (Capacity_Exceeded, 0, P + 1);
            end if;
            N := V;
         end;
         P := P + 1;
      end loop;
      return (Success, N, P);
   end Read;

   type Header is record
      Status             : Parse_Status;
      Variables, Clauses : Number;
      Next               : Positive;
   end record;

   function Read_Header (Text : String) return Header
   with
     Pre  => Text'First = 1 and Text'Last in 0 .. Positive'Last - 1,
     Post => Read_Header'Result.Next <= Text'Last + 1
   is
      P    : Positive := Skip (Text, 1);
      V, C : Numeral;
      Bad  : constant Header := (Invalid_Input, 0, 0, 1);
   begin
      if P >= Text'Last
        or else Text (P) /= 'p'
        or else not Horizontal (Text (P + 1))
      then
         return Bad;
      end if;
      P := Spaces (Text, P + 1);
      if P > Text'Last - 3
        or else Text (P .. P + 2) /= "cnf"
        or else not Horizontal (Text (P + 3))
      then
         return Bad;
      end if;
      V := Read (Text, Spaces (Text, P + 3));
      if V.Status /= Success then
         return (V.Status, 0, 0, 1);
      elsif V.Next > Text'Last or else not Horizontal (Text (V.Next)) then
         return Bad;
      end if;
      C := Read (Text, Spaces (Text, V.Next));
      if C.Status /= Success then
         return (C.Status, 0, 0, 1);
      end if;
      P := Spaces (Text, C.Next);
      if P <= Text'Last and then not EOL (Text (P)) then
         return Bad;
      end if;
      return (Success, V.Value, C.Value, P);
   end Read_Header;

   --  The reference scanner records only the most recent token and
   --  cumulative counts. It never inspects either output buffer.
   type Cursor is record
      Pos     : Positive;
      L, C    : Number;
      Value   : Signed;
      Stopped : Boolean;
      Status  : Parse_Status;
   end record;

   function Advance
     (Text                        : String;
      H                           : Header;
      S                           : Cursor;
      Literal_Space, Clause_Space : Natural) return Cursor
   with
     Pre  =>
       Text'First = 1
       and Text'Last in 0 .. Positive'Last - 1
       and S.Pos - 1 <= Text'Last,
     Post =>
       Advance'Result.Pos <= Text'Last + 1
       and then (if not Advance'Result.Stopped
                 then
                   Advance'Result.Pos > S.Pos
                   and then abs Advance'Result.Value <= H.Variables
                   and then (if Advance'Result.Value = 0
                             then
                               Advance'Result.C = S.C + 1
                               and Advance'Result.C <= Clause_Space
                               and Advance'Result.L = S.L
                             else
                               Advance'Result.L = S.L + 1
                               and Advance'Result.L <= Literal_Space
                               and Advance'Result.C = S.C)
                 else
                   Advance'Result.L = S.L
                   and Advance'Result.C = S.C
                   and (if Advance'Result.Status = Success
                        then
                          H.Status = Success
                          and S.Value = 0
                          and S.C = H.Clauses))
   is
      function Stop (Reason : Parse_Status) return Cursor
      is ((S with delta Stopped => True, Status => Reason));
      P        : Positive;
      Negative : Boolean;
      N        : Numeral;
   begin
      if H.Status /= Success then
         return Stop (H.Status);
      elsif H.Clauses > Clause_Space then
         return Stop (Capacity_Exceeded);
      end if;
      P := Skip (Text, S.Pos);
      if P > Text'Last then
         return
           Stop
             (if S.C = H.Clauses and S.Value = 0
              then Success
              else Invalid_Input);
      elsif S.C >= H.Clauses then
         return Stop (Invalid_Input);
      end if;
      Negative := Text (P) = '-';
      N := Read (Text, (if Negative then P + 1 else P));
      if N.Status /= Success then
         return Stop (N.Status);
      elsif N.Next <= Text'Last
        and then not Horizontal (Text (N.Next))
        and then not EOL (Text (N.Next))
      then
         return Stop (Invalid_Input);
      elsif N.Value > H.Variables or else (Negative and N.Value = 0) then
         return Stop (Invalid_Input);
      elsif N.Value = 0 then
         return (N.Next, S.L, S.C + 1, 0, False, Success);
      elsif S.L >= Literal_Space or S.L = Max_Literals then
         return Stop (Capacity_Exceeded);
      else
         return
           (N.Next,
            S.L + 1,
            S.C,
            (if Negative then -N.Value else N.Value),
            False,
            Success);
      end if;
   end Advance;

   function Initial (H : Header) return Cursor
   is ((H.Next, 0, 0, 0, False, Success));

   --  The I-th step is determined by the input, independently of the
   --  parser's writes. Each nonzero consumes one literal slot, each
   --  zero consumes one clause slot, including for empty clauses.
   function After
     (Text : String; H : Header; LS, CS, K : Natural) return Cursor
   is (if K = 0
       then Initial (H)
       else Advance (Text, H, After (Text, H, LS, CS, K - 1), LS, CS))
   with
     Ghost,
     Subprogram_Variant => (Decreases => K),
     Pre                =>
       Text'First = 1
       and Text'Last in 0 .. Positive'Last - 1
       and H.Next - 1 <= Text'Last,
     Post               => After'Result.Pos <= Text'Last + 1;

   function Recorded
     (S : Cursor; Literals : Literal_Array; Ends : End_Array; L, C : Natural)
      return Boolean
   is (not S.Stopped
       and then S.L <= L
       and then S.C <= C
       and then (if S.Value = 0
                 then S.C in Ends'Range and then Ends (S.C) = S.L
                 else S.L in Literals'Range and then Literals (S.L) = S.Value))
   with Ghost;

   function Describes
     (Text                                   : String;
      Literals                               : Literal_Array;
      Ends                                   : End_Array;
      Variables, Literal_Count, Clause_Count : Natural;
      Status                                 : Parse_Status) return Boolean
   is (Literal_Count <= Max_Literals
       and then Clause_Count <= Max_Clauses
       and then (declare
                   H     : constant Header := Read_Header (Text);
                   K     : constant Natural := Literal_Count + Clause_Count;
                   Final : constant Cursor :=
                     After (Text, H, Literals'Last, Ends'Last, K + 1);
                 begin
                   H.Variables = Variables
                   and Final.Stopped
                   and Final.Status = Status
                   and Final.L = Literal_Count
                   and Final.C = Clause_Count
                   and (if Status = Success
                        then H.Status = Success and H.Clauses = Clause_Count)
                   and (for all I in 1 .. K =>
                          Recorded
                            (After (Text, H, Literals'Last, Ends'Last, I),
                             Literals,
                             Ends,
                             Literal_Count,
                             Clause_Count))));

   procedure Parse
     (Text                                   : String;
      Literals                               : out Literal_Array;
      Ends                                   : out End_Array;
      Variables, Literal_Count, Clause_Count : out Natural;
      Status                                 : out Parse_Status)
   is
      H : constant Header := Read_Header (Text);
      S : Cursor := Initial (H);
      T : Cursor;
   begin
      Literals := (others => 1);
      Ends := (others => 0);
      Variables := H.Variables;
      loop
         pragma Loop_Invariant (S.Pos <= Text'Last + 1);
         pragma Loop_Invariant (S.L <= Literals'Last and S.C <= Ends'Last);
         pragma
           Loop_Invariant
             (for all I in 1 .. S.L => abs Literals (I) <= Variables);
         pragma
           Loop_Invariant
             (for all I in 1 .. S.C =>
                Ends (I) <= S.L and (if I > 1 then Ends (I - 1) <= Ends (I)));
         pragma
           Loop_Invariant
             (if S.Value = 0
                then (if S.C = 0 then S.L = 0 else Ends (S.C) = S.L));
         pragma
           Loop_Invariant
             (S = After (Text, H, Literals'Last, Ends'Last, S.L + S.C));
         pragma
           Loop_Invariant
             (for all I in 1 .. S.L + S.C =>
                Recorded
                  (After (Text, H, Literals'Last, Ends'Last, I),
                   Literals,
                   Ends,
                   S.L,
                   S.C));
         pragma Loop_Variant (Increases => S.Pos);

         T := Advance (Text, H, S, Literals'Last, Ends'Last);
         exit when T.Stopped;
         if T.Value = 0 then
            Ends (T.C) := T.L;
         else
            Literals (T.L) := T.Value;
         end if;
         S := T;
      end loop;
      Literal_Count := S.L;
      Clause_Count := S.C;
      Status := T.Status;
   end Parse;
end SAT.DIMACS;
