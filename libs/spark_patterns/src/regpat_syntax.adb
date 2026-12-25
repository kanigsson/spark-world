package body Regpat_Syntax
  with SPARK_Mode
is
   type Numeral is record
      After : Natural;
      Value : Copies;
   end record;
   function Number (S : String; Start, After : Natural) return Copies
   is (if Start = After
       then 0
       else
         Natural'Min
           (Unlimited,
            10
            * Number (S, Start, After - 1)
            + (Character'Pos (Byte (S, After - 1)) - Character'Pos ('0'))))
   with
     Ghost              => Static,
     Pre                =>
       Start <= After
       and then After <= S'Length
       and then (for all J in Start .. After - 1 => Byte (S, J) in '0' .. '9'),
     Subprogram_Variant => (Decreases => After);

   --  Saturation keeps arbitrarily long runs of digits safe. A saturated
   --  value is an error only if this is in fact a complete quantifier.
   function Decimal (S : String; Start : Natural) return Numeral
   with
     Pre  => Start < S'Length and then Byte (S, Start) in '0' .. '9',
     Post =>
       Decimal'Result.After in Start + 1 .. S'Length
       and then (Decimal'Result.After = S'Length
                 or else Byte (S, Decimal'Result.After) not in '0' .. '9');
   pragma
     Postcondition
       (Static =>
          (for all J in Start .. Decimal'Result.After - 1 =>
             Byte (S, J) in '0' .. '9')
          and then Decimal'Result.Value
                   = Number (S, Start, Decimal'Result.After));

   function Decimal (S : String; Start : Natural) return Numeral is
      K : Natural := Start;
      V : Copies := 0;
   begin
      loop
         pragma Loop_Invariant (K in Start .. S'Length - 1);
         pragma
           Loop_Invariant
             (Static =>
                (for all J in Start .. K => Byte (S, J) in '0' .. '9'));
         pragma Loop_Invariant (Static => V = Number (S, Start, K));
         pragma Loop_Variant (Increases => K);
         V :=
           Natural'Min
             (Unlimited,
              V * 10 + Character'Pos (Byte (S, K)) - Character'Pos ('0'));
         K := K + 1;
         exit when K = S'Length or else Byte (S, K) not in '0' .. '9';
      end loop;
      return (K, V);
   end Decimal;

   type Suffix is record
      After  : Natural;
      Repeat : Multiplier;
      Error  : Boolean;
   end record;

   --  Interpret the optional '?' only after fixing both endpoints.
   --  A bare '?' therefore has interval [0, 1], and '??' has the same
   --  interval with the other search order.
   function With_Preference (S : String; K, Low, High : Natural) return Suffix
   is (if K < S'Length and then Byte (S, K) = '?'
       then (K + 1, (Low, High, True), False)
       else (K, (Low, High, False), False))
   with
     Ghost => Static,
     Pre   =>
       K <= S'Length
       and Low <= Max_Repeat
       and Low <= High
       and High <= Unlimited,
     Post  =>
       With_Preference'Result.Repeat.Low = Low
       and With_Preference'Result.Repeat.High = High;

   --  Incomplete braces are literal text. Only a complete spelling is
   --  subject to the numeric bound check. Decimal's value is the decimal
   --  value of the digit sequence, saturated one past the largest bound.
   function Braces
     (S         : String;
      Start     : Natural;
      Low, High : Copies;
      K         : Natural;
      Open_End  : Boolean) return Suffix
   is (if K = S'Length or else Byte (S, K) /= '}'
       then (Start, Once, False)
       elsif Low > High or High > Max_Repeat
       then (K + 1, Once, True)
       else
         With_Preference
           (S, K + 1, Low, (if Open_End then Unlimited else High)))
   with Ghost => Static, Pre => K <= S'Length;

   function Bounds (S : String; Start : Natural) return Suffix
   is (if Start = S'Length
       then (Start, Once, False)
       else
         (case Byte (S, Start) is
            when '*'    => With_Preference (S, Start + 1, 0, Unlimited),
            when '+'    => With_Preference (S, Start + 1, 1, Unlimited),
            when '?'    => With_Preference (S, Start + 1, 0, 1),
            when '{'    =>
              (if Start + 1 = S'Length
                 or else Byte (S, Start + 1) not in '0' .. '9'
               then (Start, Once, False)
               else
                 (declare
                    L : constant Numeral := Decimal (S, Start + 1);
                    K : constant Natural := L.After;
                  begin
                    (if K = S'Length or else Byte (S, K) /= ','
                     then Braces (S, Start, L.Value, L.Value, K, False)
                     elsif K + 1 = S'Length
                       or else Byte (S, K + 1) not in '0' .. '9'
                     then Braces (S, Start, L.Value, L.Value, K + 1, True)
                     else
                       (declare
                          H : constant Numeral := Decimal (S, K + 1);
                        begin
                          Braces
                            (S, Start, L.Value, H.Value, H.After, False))))),
            when others => (Start, Once, False)))
   with Ghost => Static, Pre => Start <= S'Length;

   function Quantifier (S : String; Start : Natural) return Suffix
   with
     Pre  => Start <= S'Length,
     Post =>
       Quantifier'Result.After in Start .. S'Length
       and then (Quantifier'Result.Error
                 or else Quantifier'Result.Repeat.Low
                         <= Quantifier'Result.Repeat.High);
   pragma Postcondition (Static => Quantifier'Result = Bounds (S, Start));

   function Quantifier (S : String; Start : Natural) return Suffix is
      Absent : constant Suffix := (Start, Once, False);
      K      : Natural := Start;
      Q      : Multiplier;
   begin
      if K = S'Length then
         return Absent;
      end if;
      case Byte (S, K) is
         when '*' | '+' | '?' =>
            Q.Low := Boolean'Pos (Byte (S, K) = '+');
            Q.High := (if Byte (S, K) = '?' then 1 else Unlimited);
            K := K + 1;

         when '{'             =>
            if K + 1 = S'Length or else Byte (S, K + 1) not in '0' .. '9' then
               return Absent;
            end if;
            declare
               Lo        : constant Numeral := Decimal (S, K + 1);
               Hi        : Numeral := Lo;
               Unbounded : Boolean := False;
            begin
               K := Lo.After;
               if K < S'Length and then Byte (S, K) = ',' then
                  K := K + 1;
                  if K < S'Length and then Byte (S, K) in '0' .. '9' then
                     Hi := Decimal (S, K);
                     K := Hi.After;
                  else
                     Unbounded := True;
                  end if;
               end if;
               if K = S'Length or else Byte (S, K) /= '}' then
                  return Absent;
               end if;
               K := K + 1;
               if Lo.Value > Hi.Value or else Hi.Value > Max_Repeat then
                  return (K, Once, True);
               end if;
               Q :=
                 (Lo.Value,
                  (if Unbounded then Unlimited else Hi.Value),
                  False);
            end;

         when others          =>
            return Absent;
      end case;
      if K < S'Length and then Byte (S, K) = '?' then
         Q.Lazy := True;
         K := K + 1;
      end if;
      return (K, Q, False);
   end Quantifier;

   function Escaped_Op (C : Character) return Opcode
   is (case C is
         when 's'        => Space,
         when 'S'        => Not_Space,
         when 'd'        => Digit,
         when 'D'        => Not_Digit,
         when 'w'        => Word,
         when 'W'        => Not_Word,
         when 'b'        => Boundary,
         when 'B'        => Not_Boundary,
         when 'A'        => Begin_Data,
         when 'G'        => End_Data,
         when '0' .. '9' => Reference,
         when others     => Literal);

   function Scan
     (Pattern : String; Caseless : Boolean; C : Cursor) return Lexeme
   is
      K       : Natural := C.Offset + 1;
      Ch      : constant Character := Byte (Pattern, C.Offset);
      Invalid : constant Lexeme :=
        ((others => <>),
         (Offset => K, Steps => C.Steps + 1, Error => True, others => <>));
      T       : Token;
      R       : Cursor := C;
   begin
      if Simple (Pattern, C) then
         return (((Literal, Fold (Ch, Caseless), Once), Empty), Direct (C));
      end if;
      case Ch is
         when '*' | '+' | '?' | ASCII.NUL =>
            return Invalid;

         when '|'                         =>
            T.Head.Op := Bar;
            R.Alternation := True;

         when '('                         =>
            T.Head.Op := Open;
            R.Depth := R.Depth + 1;
            if K < Pattern'Length and then Byte (Pattern, K) = '?' then
               if K + 1 = Pattern'Length or else Byte (Pattern, K + 1) /= ':'
               then
                  return Invalid;
               end if;
               K := K + 2;
            else
               if R.Count = Max_Groups then
                  return Invalid;
               end if;
               R.Count := R.Count + 1;
               T.Head.Arg := Character'Val (R.Count);
            end if;

         when ')'                         =>
            if R.Depth = 0 then
               return Invalid;
            end if;
            T.Head.Op := Close;
            R.Depth := R.Depth - 1;

         when '^'                         =>
            T.Head.Op := Begin_Line;

         when '$'                         =>
            T.Head.Op := End_Line;

         when '.'                         =>
            T.Head.Op := Dot;

         when '['                         =>
            declare
               B : constant Bracket :=
                 Read (Pattern, C.Offset, Perl, Caseless);
            begin
               if B.After = 0 then
                  return Invalid;
               end if;
               K := B.After;
               T.Head.Op := Class;
               T.Bytes := B.Bytes;
            end;

         when '\'                         =>
            if K = Pattern'Length or else Byte (Pattern, K) = ASCII.NUL then
               return Invalid;
            end if;
            declare
               B : constant Character := Byte (Pattern, K);
            begin
               T.Head.Op := Escaped_Op (B);
               if B in '0' .. '9' then
                  declare
                     N : constant Numeral := Decimal (Pattern, K);
                  begin
                     if N.Value not in 1 .. Max_Groups then
                        return Invalid;
                     end if;
                     T.Head.Arg := Character'Val (N.Value);
                     K := N.After;
                  end;
               else
                  if T.Head.Op = Literal then
                     T.Head.Arg := Fold (Escape (B), Caseless);
                  end if;
                  K := K + 1;
               end if;
            end;

         when others                      =>
            if Ch = '{'
              and then Quantifier (Pattern, C.Offset).After /= C.Offset
            then
               return Invalid;
            end if;
            T.Head.Arg := Fold (Ch, Caseless);
      end case;

      if T.Head.Op not in Bar | Open and then K < Pattern'Length then
         declare
            Q : constant Suffix := Quantifier (Pattern, K);
         begin
            if Q.Error then
               return Invalid;
            end if;
            T.Head.Repeat := Q.Repeat;
            pragma
              Assert (Static => T.Head.Repeat = Bounds (Pattern, K).Repeat);
            K := Q.After;
         end;
      end if;
      if R.Used > Max_Code - Cost (T.Head) then
         return Invalid;
      end if;
      R.Used := R.Used + Cost (T.Head);
      R.Peak := Natural'Max (R.Peak, R.Depth);
      R.Offset := K;
      R.Steps := C.Steps + 1;
      return (T, R);
   end Scan;

end Regpat_Syntax;
