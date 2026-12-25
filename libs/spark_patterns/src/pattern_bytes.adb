package body Pattern_Bytes
  with SPARK_Mode
is
   procedure Add (S : in out Byte_Set; C : Character)
   with
     Inline,
     Post =>
       (Static =>
          (for all B in Character =>
             Contains (S, B) = (Contains (S'Old, B) or B = C)))
   is
   begin
      S (Part (C)) := S (Part (C)) or Mask (C);
   end Add;

   function Single (C : Character; Caseless : Boolean) return Byte_Set is
      B : Byte_Set := Empty;
   begin
      Add (B, C);
      if Caseless then
         Add (B, Latin.To_Lower (C));
         Add (B, Latin.To_Upper (C));
      end if;
      return B;
   end Single;

   type Piece is record
      After    : Natural := 0;
      Is_Name  : Boolean := False;
      Name     : Named_Set := Alnum;
      Negative : Boolean := False;
      Value    : Character := ASCII.NUL;
   end record;
   Bad : constant Piece := (others => <>);

   function Posix (Name : Named_Set) return String
   is (case Name is
         when Alnum    => "alnum",
         when Alpha    => "alpha",
         when US_ASCII => "ascii",
         when Cntrl    => "cntrl",
         when Digit    => "digit",
         when Graph    => "graph",
         when Lower    => "lower",
         when Print    => "print",
         when Punct    => "punct",
         when Spaces   => "space",
         when Upper    => "upper",
         when Xdigit   => "xdigit");

   function Item (S : String; Pos : Natural; Mode : Dialect) return Piece
   with
     Pre  => Pos < S'Length,
     Post =>
       Item'Result.After = 0
       or else (Item'Result.After > Pos and Item'Result.After <= S'Length)
   is
      C : constant Character := Byte (S, Pos);
   begin
      if C = '\' then
         if Pos + 1 = S'Length then
            return Bad;
         end if;
         declare
            B : constant Character := Byte (S, Pos + 1);
         begin
            if Mode = Perl and then B in Shortcut then
               return
                 (After    => Pos + 2,
                  Is_Name  => True,
                  Name     => Set_Name (B),
                  Negative => B in 'A' .. 'Z',
                  others   => <>);
            else
               return
                 (After  => Pos + 2,
                  Value  => (if Mode = Perl then Escape (B) else B),
                  others => <>);
            end if;
         end;
      elsif Mode = Perl
        and then C = '['
        and then Pos + 1 < S'Length
        and then Byte (S, Pos + 1) = ':'
      then
         declare
            Neg   : constant Boolean :=
              Pos + 2 < S'Length and then Byte (S, Pos + 2) = '^';
            Start : constant Natural := Pos + 2 + Boolean'Pos (Neg);
            K     : Natural := Start;
         begin
            while K < S'Length and then Byte (S, K) /= ':' loop
               pragma Loop_Invariant (K in Start .. S'Length);
               pragma Loop_Variant (Increases => K);
               K := K + 1;
            end loop;
            if K >= S'Length
              or else K + 1 = S'Length
              or else Byte (S, K + 1) /= ']'
            then
               return Bad;
            end if;
            for N in Named_Set loop
               if S (S'First + Start .. S'First + (K - 1)) = Posix (N)
                 or else (N = Alnum
                          and then S (S'First + Start .. S'First + (K - 1))
                                   = "word")
               then
                  return
                    (After    => K + 2,
                     Is_Name  => True,
                     Name     => N,
                     Negative => Neg,
                     others   => <>);
               end if;
            end loop;
            return Bad;
         end;
      end if;
      return (After => Pos + 1, Value => C, others => <>);
   end Item;

   --  Regexp folds the pattern before interpreting a range. Regpat
   --  expands each set to include both cases, then complements it.
   function Expand
     (Raw : Byte_Set; Mode : Dialect; Caseless : Boolean) return Byte_Set
   with
     Post =>
       (Static =>
          (for all B in Character =>
             Contains (Expand'Result, B)
             = (if not Caseless
                then Contains (Raw, B)
                elsif Mode /= Perl
                then Contains (Raw, Latin.To_Lower (B))
                else
                  Contains (Raw, B)
                  or Contains (Raw, Latin.To_Lower (B))
                  or Contains (Raw, Latin.To_Upper (B)))))
   is
      Result : Byte_Set := Empty;
   begin
      if not Caseless then
         return Raw;
      end if;
      for B in Character loop
         if Contains (Raw, Latin.To_Lower (B))
           or else (Mode = Perl
                    and then (Contains (Raw, B)
                              or Contains (Raw, Latin.To_Upper (B))))
         then
            Add (Result, B);
         end if;
         pragma
           Loop_Invariant
             (Static =>
                (for all C in Character =>
                   Contains (Result, C)
                   = (C <= B
                      and then (Contains (Raw, Latin.To_Lower (C))
                                or else (Mode = Perl
                                         and then (Contains (Raw, C)
                                                   or Contains
                                                        (Raw,
                                                         Latin.To_Upper
                                                           (C))))))));
      end loop;
      return Result;
   end Expand;

   procedure Include_Name
     (Raw : in out Byte_Set; Name : Named_Set; Neg : Boolean)
   with
     Post =>
       (Static =>
          (for all B in Character =>
             Contains (Raw, B)
             = (Contains (Raw'Old, B) or (Member (Name, B) /= Neg))))
   is
   begin
      for C in Character loop
         if Member (Name, C) /= Neg then
            Add (Raw, C);
         end if;
         pragma
           Loop_Invariant
             (Static =>
                (for all B in Character =>
                   Contains (Raw, B)
                   = (Contains (Raw'Loop_Entry, B)
                      or (B <= C and (Member (Name, B) /= Neg)))));
      end loop;
   end Include_Name;

   --  Fill whole bytes at once, masking just the two boundary bytes.
   function Lower (C : Character) return Byte_Value
   is (Mask (C) - 1)
   with
     Inline,
     Post =>
       (Static =>
          (for all B in Character =>
             ((Lower'Result and Mask (B)) /= 0)
             = (Character'Pos (B) mod 8 < Character'Pos (C) mod 8)));

   procedure Include_Range (Raw : in out Byte_Set; Lo, Hi : Character)
   with
     Post =>
       (Static =>
          (for all B in Character =>
             Contains (Raw, B) = (Contains (Raw'Old, B) or B in Lo .. Hi)))
   is
      L     : constant Block := Part (Lo);
      R     : constant Block := Part (Hi);
      First : constant Byte_Value := not Lower (Lo);
      Last  : constant Byte_Value := Lower (Hi) or Mask (Hi);
   begin
      if Lo > Hi then
         return;
      elsif L = R then
         Raw (L) := Raw (L) or (First and Last);
      else
         Raw (L) := Raw (L) or First;
         Raw (R) := Raw (R) or Last;
         Raw (L + 1 .. R - 1) := [others => Byte_Value'Last];
      end if;
   end Include_Range;

   function Negative (S : String; Pos : Natural) return Boolean
   is (Pos + 1 < S'Length and then Byte (S, Pos + 1) = '^')
   with Pre => Pos < S'Length, Inline;

   function First (S : String; Pos : Natural) return Natural
   is (Pos + 1 + Boolean'Pos (Negative (S, Pos)))
   with
     Pre  => Pos < S'Length,
     Post => First'Result in Pos + 1 .. S'Length,
     Inline;

   function Dash (S : String; Pos : Natural) return Boolean
   is (Pos < S'Length
       and then Byte (S, Pos) = '-'
       and then Pos + 1 < S'Length
       and then Byte (S, Pos + 1) /= ']')
   with Inline;

   type Kind is (Malformed, Closing, Singleton, Interval, Named, Before_Name);
   type Term is record
      Form   : Kind;
      After  : Natural := 0;
      Lo, Hi : Character := ASCII.NUL;
      Name   : Named_Set := Alnum;
      Neg    : Boolean := False;
   end record;
   Failure : constant Term := (Malformed, others => <>);

   --  A leading ']' or '-' is literal. Treat a dash before a named
   --  class as a literal too, unlike a dash before a range endpoint.
   function Next
     (S                                 : String;
      K                                 : Natural;
      Mode                              : Dialect;
      Caseless, Leading, Previous_Range : Boolean) return Term
   with
     Inline,
     Pre  => K <= S'Length,
     Post =>
       (if Next'Result.Form = Malformed
        then Next'Result.After = 0
        else
          Next'Result.After in K + 1 .. S'Length
          and then (if Next'Result.Form = Closing
                    then Next'Result.After = K + 1 and then Byte (S, K) = ']'))
   is
      Fold_Range : constant Boolean := Mode /= Perl and Caseless;
   begin
      if K = S'Length then
         return Failure;
      elsif Byte (S, K) = ']' and then not Leading then
         return (Closing, K + 1, others => <>);
      elsif Mode /= Perl and then Previous_Range and then Dash (S, K) then
         return Failure;
      end if;

      declare
         Left : constant Piece := Item (S, K, Mode);
         Lo   : constant Character := Fold (Left.Value, Fold_Range);
      begin
         if Left.After = 0 then
            return Failure;
         elsif Left.Is_Name then
            return
              (Named,
               Left.After,
               Name   => Left.Name,
               Neg    => Left.Negative,
               others => <>);
         elsif (Leading and then Byte (S, K) in ']' | '-')
           or else not Dash (S, Left.After)
         then
            return (Singleton, Left.After, Lo, others => <>);
         end if;
         declare
            Right : constant Piece := Item (S, Left.After + 1, Mode);
            Hi    : constant Character := Fold (Right.Value, Fold_Range);
         begin
            if Right.After = 0 then
               return Failure;
            elsif Right.Is_Name then
               return
                 (Before_Name,
                  Right.After,
                  Lo,
                  Hi,
                  Right.Name,
                  Right.Negative);
            elsif Hi < Lo and Mode = Perl then
               return Failure;
            else
               return (Interval, Right.After, Lo, Hi, others => <>);
            end if;
         end;
      end;
   end Next;

   function Has (T : Term; C : Character) return Boolean
   is (case T.Form is
         when Singleton   => T.Lo = C,
         when Interval    => C in T.Lo .. T.Hi,
         when Named       => Member (T.Name, C) /= T.Neg,
         when Before_Name => C in T.Lo | '-' or (Member (T.Name, C) /= T.Neg),
         when others      => False)
   with Ghost => Static;

   --  Class semantics use a disjunction over the terms of the source.
   --  There is no bitmap in this specification.
   function End_Of
     (S                                 : String;
      K                                 : Natural;
      Mode                              : Dialect;
      Caseless, Leading, Previous_Range : Boolean) return Natural
   is (declare
         T : constant Term :=
           Next (S, K, Mode, Caseless, Leading, Previous_Range);
       begin
         (if T.Form in Closing | Malformed
          then T.After
          else End_Of (S, T.After, Mode, Caseless, False, T.Form = Interval)))
   with
     Ghost              => Static,
     Pre                => K <= S'Length,
     Subprogram_Variant => (Decreases => S'Length - K);

   function Lists
     (S                                 : String;
      K                                 : Natural;
      Mode                              : Dialect;
      Caseless, Leading, Previous_Range : Boolean;
      C                                 : Character) return Boolean
   is (declare
         T : constant Term :=
           Next (S, K, Mode, Caseless, Leading, Previous_Range);
       begin
         T.Form not in Closing | Malformed
         and then (Has (T, C)
                   or else Lists
                             (S,
                              T.After,
                              Mode,
                              Caseless,
                              False,
                              T.Form = Interval,
                              C)))
   with
     Ghost              => Static,
     Pre                => K <= S'Length,
     Subprogram_Variant => (Decreases => S'Length - K);

   function Finish
     (S : String; Pos : Natural; Mode : Dialect; Caseless : Boolean)
      return Natural
   is (End_Of (S, First (S, Pos), Mode, Caseless, True, False));

   function In_Class
     (S        : String;
      Pos      : Natural;
      Mode     : Dialect;
      Caseless : Boolean;
      C        : Character) return Boolean
   is (declare
         K : constant Natural := First (S, Pos);
       begin
         Finish (S, Pos, Mode, Caseless) /= 0
         and then (Negative (S, Pos)
                   /= (if not Caseless
                       then Lists (S, K, Mode, Caseless, True, False, C)
                       else
                         Lists
                           (S,
                            K,
                            Mode,
                            Caseless,
                            True,
                            False,
                            Latin.To_Lower (C))
                         or else (Mode = Perl
                                  and then (Lists
                                              (S,
                                               K,
                                               Mode,
                                               Caseless,
                                               True,
                                               False,
                                               C)
                                            or else Lists
                                                      (S,
                                                       K,
                                                       Mode,
                                                       Caseless,
                                                       True,
                                                       False,
                                                       Latin.To_Upper
                                                         (C)))))));

   procedure Include_Term (Raw : in out Byte_Set; T : Term)
   with
     Inline,
     Pre  => T.Form not in Closing | Malformed,
     Post =>
       (Static =>
          (for all B in Character =>
             Contains (Raw, B) = (Contains (Raw'Old, B) or Has (T, B))))
   is
   begin
      case T.Form is
         when Singleton           =>
            Add (Raw, T.Lo);

         when Interval            =>
            Include_Range (Raw, T.Lo, T.Hi);

         when Named | Before_Name =>
            if T.Form = Before_Name then
               Add (Raw, T.Lo);
               Add (Raw, '-');
            end if;
            Include_Name (Raw, T.Name, T.Neg);

         when others              =>
            null;
      end case;
   end Include_Term;

   function Read
     (S : String; Pos : Natural; Mode : Dialect; Caseless : Boolean)
      return Bracket
   is
      Start          : constant Natural := First (S, Pos);
      K              : Natural := Start;
      Raw            : Byte_Set := Empty;
      Previous_Range : Boolean := False;
   begin
      loop
         pragma Loop_Invariant (K in Start .. S'Length);
         pragma
           Loop_Invariant
             (Static =>
                Finish (S, Pos, Mode, Caseless)
                = End_Of (S, K, Mode, Caseless, K = Start, Previous_Range));
         pragma
           Loop_Invariant
             (Static =>
                (for all C in Character =>
                   Lists (S, Start, Mode, Caseless, True, False, C)
                   = (Contains (Raw, C)
                      or Lists
                           (S,
                            K,
                            Mode,
                            Caseless,
                            K = Start,
                            Previous_Range,
                            C))));
         pragma Loop_Variant (Increases => K);
         declare
            T : constant Term :=
              Next (S, K, Mode, Caseless, K = Start, Previous_Range);
         begin
            if T.Form = Malformed then
               return Invalid;
            elsif T.Form = Closing then
               declare
                  Set : constant Byte_Set := Expand (Raw, Mode, Caseless);
               begin
                  return
                    (T.After, (if Negative (S, Pos) then not Set else Set));
               end;
            end if;
            Include_Term (Raw, T);
            K := T.After;
            Previous_Range := T.Form = Interval;
         end;
      end loop;
   end Read;
end Pattern_Bytes;
