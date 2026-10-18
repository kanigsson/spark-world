with Ion.Binary;
with Ion.Numbers;

package body Manipulation.Runtime
  with SPARK_Mode
is
   use Ion;
   use Ion.Documents;
   use Stream_Types;
   use type Word;
   function Magnitude (N : Long_Long_Integer) return Word
   is (if N < 0 then Word (-(N + 1)) + 1 else Word (N));
   function Raw_Integer (N : Long_Long_Integer) return String is
      Raw   : String (1 .. 8) := [others => Character'Val (0)];
      W     : Word := Magnitude (N);
      First : Natural range 0 .. 8 := 8;
   begin
      while W /= 0 loop
         pragma Loop_Variant (Decreases => W);
         if First = 0 then
            return Raw;
         end if;
         Raw (First) := Character'Val (W mod 256);
         W := W / 256;
         First := First - 1;
      end loop;
      return Raw (First + 1 .. Raw'Last);
   end Raw_Integer;
   procedure Evaluate
     (P         : Program;
      Data      : String;
      D         : Document;
      Table     : Symbols.Table;
      Acc_Data  : String;
      Acc_D     : Document;
      Acc_Table : Symbols.Table;
      Result    : out Evaluation;
      Status    : out Status_Type)
   is
      procedure Fail (Message : String; Limit : Boolean := False) is
      begin
         if Status = OK then
            Result.Error :=
              L
                (Ion.Slice
                   (Message, 0, Natural'Min (Message'Length, Label_Capacity)));
            Status := (if Limit then Resource_Limit else Invalid_Data);
         end if;
      end Fail;
      function Event_Of (V : Value) return Binary.Event
      is (if V.Location = Input_Value
            and then V.Reference /= 0
            and then V.Reference <= D.Count
          then D.Nodes (V.Reference).Value
          elsif V.Location = Accumulator_Value
            and then V.Reference /= 0
            and then V.Reference <= Acc_D.Count
          then Acc_D.Nodes (V.Reference).Value
          else (others => <>));
      function Is_Null (V : Value) return Boolean
      is (V.Location = Null_Value
          or else (V.Location in Input_Value | Accumulator_Value
                   and then Event_Of (V).Is_Null));
      function Kind_Of (V : Value) return Kind
      is (case V.Location is
            when Integer_Value              => Int_Kind,
            when Boolean_Value              => Bool_Kind,
            when String_Value               => String_Kind,
            when Symbol_Value               => Symbol_Kind,
            when Null_Value | Missing_Value => Null_Kind,
            when Constructed_Value          =>
              (if V.Expression /= 0
                 and then P.Nodes (V.Expression).Kind = Record_Expr
               then Struct_Kind
               else List_Kind),
            when others                     => Event_Of (V).Value_Kind);
      procedure Follow (Path : Label; Acc : Boolean; V : out Value) is
         Current : Node_ID :=
           (if (if Acc then Acc_D.Count else D.Count) = 0 then 0 else 1);
         First   : Positive := 1;
         Last    : Natural;
         E       : Binary.Event;
      begin
         V := (others => <>);
         if Path.Length = 0 then
            if Current /= 0 then
               V :=
                 (Location  =>
                    (if Acc then Accumulator_Value else Input_Value),
                  Reference => Current,
                  others    => <>);
            end if;
            return;
         end if;
         for Step in 1 .. Label_Capacity loop
            exit when Current = 0;
            Last := First;
            while Last <= Path.Length and then Path.Data (Last) /= '.' loop
               pragma Loop_Invariant (Last <= Path.Length + 1);
               pragma Loop_Variant (Decreases => Path.Length + 1 - Last);
               Last := Last + 1;
            end loop;
            if Last = First then
               Fail ("empty field-path component");
               return;
            end if;
            E :=
              (if Acc
               then Acc_D.Nodes (Current).Value
               else D.Nodes (Current).Value);
            if E.Value_Kind /= Struct_Kind or E.Is_Null then
               Fail ("field access requires a non-null record");
               return;
            end if;
            Current :=
              (if Acc
               then
                 Documents.Field
                   (Acc_D, Acc_Table, Current, Path.Data (First .. Last - 1))
               else
                 Documents.Field
                   (D, Table, Current, Path.Data (First .. Last - 1)));
            if Last > Path.Length then
               if Current /= 0 then
                  V :=
                    (Location  =>
                       (if Acc then Accumulator_Value else Input_Value),
                     Reference => Current,
                     others    => <>);
               end if;
               return;
            end if;
            First := Last + 1;
         end loop;
      end Follow;
      function Payload (V : Value) return String
      with
        Pre =>
          Documents.Valid (D, Data'Length)
          and then Documents.Valid (Acc_D, Acc_Data'Length)
      is
         E : constant Binary.Event := Event_Of (V);
      begin
         if V.Location = Input_Value
           and V.Reference /= 0
           and V.Reference <= D.Count
         then
            return Slice (Data, E.First, E.Length);
         elsif V.Location = Accumulator_Value
           and V.Reference /= 0
           and V.Reference <= Acc_D.Count
         then
            return Slice (Acc_Data, E.First, E.Length);
         elsif V.Location = Integer_Value then
            return Raw_Integer (V.Integer_Data);
         elsif V.Expression /= 0 then
            return Image (P.Nodes (V.Expression).Text);
         end if;
         return "";
      end Payload;
      function Negative (V : Value) return Boolean
      is (if V.Location = Integer_Value
          then V.Integer_Data < 0
          else Event_Of (V).Negative);
      procedure Integer_Of (V : Value; N : out Long_Long_Integer)
      with
        Pre =>
          Documents.Valid (D, Data'Length)
          and then Documents.Valid (Acc_D, Acc_Data'Length)
      is
         W     : Word := 0;
         Limit : constant Word :=
           Word (Long_Long_Integer'Last) + (if Negative (V) then 1 else 0);
      begin
         N := 0;
         if V.Location = Integer_Value then
            N := V.Integer_Data;
            return;
         end if;
         if Kind_Of (V) /= Int_Kind or Is_Null (V) then
            Fail ("integer operation requires non-null Int");
            return;
         end if;
         for C of Payload (V) loop
            if W > (Limit - Word (Character'Pos (C))) / 256 then
               Fail ("integer arithmetic exceeds 64-bit working range", True);
               return;
            end if;
            W := W * 256 + Word (Character'Pos (C));
         end loop;
         if W > Word (Long_Long_Integer'Last) then
            N := Long_Long_Integer'First;
         elsif Negative (V) then
            N := -Long_Long_Integer (W);
         else
            N := Long_Long_Integer (W);
         end if;
      end Integer_Of;
      procedure Boolean_Of (V : Value; B : out Boolean) is
      begin
         B := False;
         if V.Location = Boolean_Value then
            B := V.Boolean_Data;
         elsif Kind_Of (V) = Bool_Kind and not Is_Null (V) then
            B := Event_Of (V).Bool;
         else
            Fail ("boolean operation requires non-null Bool");
         end if;
      end Boolean_Of;
      function Text_Of (V : Value) return String
      with
        Pre =>
          Documents.Valid (D, Data'Length)
          and then Documents.Valid (Acc_D, Acc_Data'Length)
          and then Symbols.Valid (Table)
          and then Symbols.Valid (Acc_Table)
      is
         SID : Natural;
         St  : Status_Type;
      begin
         if V.Location in Symbol_Value | String_Value then
            return Payload (V);
         elsif Kind_Of (V) = String_Kind then
            return Payload (V);
         elsif Kind_Of (V) = Symbol_Kind then
            Numbers.UInt (Payload (V), SID, St);
            if St = OK then
               if V.Location = Input_Value
                 and then Symbols.Exists (Table, SID)
                 and then Symbols.Known (Table, SID)
               then
                  return Symbols.Text (Table, SID);
               elsif V.Location = Accumulator_Value
                 and then Symbols.Exists (Acc_Table, SID)
                 and then Symbols.Known (Acc_Table, SID)
               then
                  return Symbols.Text (Acc_Table, SID);
               end if;
            end if;
         end if;
         return "";
      end Text_Of;
      function Compare_Bytes (A, B : String) return Integer
      with Post => Compare_Bytes'Result in -1 .. 1
      is
         First_A, First_B : Natural := 0;
      begin
         while First_A < A'Length and then Byte (A, First_A) = 0 loop
            pragma Loop_Variant (Decreases => A'Length - First_A);
            First_A := First_A + 1;
         end loop;
         while First_B < B'Length and then Byte (B, First_B) = 0 loop
            pragma Loop_Variant (Decreases => B'Length - First_B);
            First_B := First_B + 1;
         end loop;
         if A'Length - First_A < B'Length - First_B then
            return -1;
         elsif A'Length - First_A > B'Length - First_B then
            return 1;
         end if;
         declare
            AA : constant String := Slice (A, First_A, A'Length - First_A);
            BB : constant String := Slice (B, First_B, B'Length - First_B);
         begin
            return (if AA < BB then -1 elsif AA > BB then 1 else 0);
         end;
      end Compare_Bytes;
      function Known_Symbol (V : Value) return Boolean
      with
        Pre =>
          Documents.Valid (D, Data'Length)
          and then Documents.Valid (Acc_D, Acc_Data'Length)
          and then Symbols.Valid (Table)
          and then Symbols.Valid (Acc_Table)
      is
         SID : Natural;
         St  : Status_Type;
      begin
         if V.Location = Symbol_Value then
            return True;
         end if;
         Numbers.UInt (Payload (V), SID, St);
         return
           St = OK
           and then ((V.Location = Input_Value
                      and then Symbols.Exists (Table, SID)
                      and then Symbols.Known (Table, SID))
                     or else (V.Location = Accumulator_Value
                              and then Symbols.Exists (Acc_Table, SID)
                              and then Symbols.Known (Acc_Table, SID)));
      end Known_Symbol;
      procedure Compare (A, B : Value; Order : out Integer)
      with
        Pre =>
          Documents.Valid (D, Data'Length)
          and then Documents.Valid (Acc_D, Acc_Data'Length)
          and then Symbols.Valid (Table)
          and then Symbols.Valid (Acc_Table)
      is
         BA, BB : Boolean;
      begin
         Order := 0;
         if Is_Null (A) or Is_Null (B) then
            Order :=
              (if Is_Null (A) = Is_Null (B)
               then 0
               elsif Is_Null (A)
               then -1
               else 1);
            return;
         end if;
         if Kind_Of (A) /= Kind_Of (B) then
            Fail ("comparison operands have different types");
            return;
         end if;
         case Kind_Of (A) is
            when Int_Kind                  =>
               if Negative (A) /= Negative (B) then
                  Order := (if Negative (A) then -1 else 1);
               else
                  Order := Compare_Bytes (Payload (A), Payload (B));
                  if Negative (A) then
                     Order := -Order;
                  end if;
               end if;

            when String_Kind | Symbol_Kind =>
               if Kind_Of (A) = Symbol_Kind
                 and then (not Known_Symbol (A) or else not Known_Symbol (B))
               then
                  Fail ("comparison requires known symbol text");
                  Status := Missing_Symbol_Table;
                  return;
               end if;
               declare
                  AA : constant String := Text_Of (A);
                  BB : constant String := Text_Of (B);
               begin
                  Order := (if AA < BB then -1 elsif AA > BB then 1 else 0);
               end;

            when Bool_Kind                 =>
               Boolean_Of (A, BA);
               Boolean_Of (B, BB);
               Order := (if BA = BB then 0 elsif BA then 1 else -1);

            when others                    =>
               Fail ("unsupported comparison domain");
         end case;
      end Compare;
      procedure Eval (ID : Expr_ID; Depth : Natural; V : out Value)
      with
        Always_Terminates,
        Subprogram_Variant => (Decreases => Depth),
        Pre                =>
          Documents.Valid (D, Data'Length)
          and then Documents.Valid (Acc_D, Acc_Data'Length)
          and then Symbols.Valid (Table)
          and then Symbols.Valid (Acc_Table)
      is
         N       : Expr_Node;
         A, B    : Value;
         X, Y    : Long_Long_Integer;
         BA, BB  : Boolean;
         Order   : Integer;
         Product : Word;
         Member  : Expr_ID;
      begin
         V := (others => <>);
         if Status /= OK then
            return;
         end if;
         if Depth = 0 then
            Fail ("evaluation depth limit", True);
            return;
         end if;
         if ID = 0 or ID > P.Count then
            Fail ("invalid expression reference");
            return;
         end if;
         N := P.Nodes (ID);
         case N.Kind is
            when Field_Expr | Has_Expr            =>
               Follow (N.Text, False, V);
               if N.Kind = Has_Expr then
                  V :=
                    (Location     => Boolean_Value,
                     Boolean_Data => V.Location /= Missing_Value,
                     others       => <>);
               elsif V.Location = Missing_Value and not N.Optional_Access then
                  Fail ("missing required field " & Image (N.Text));
               end if;

            when Acc_Expr                         =>
               if N.Text.Length = 3 then
                  Follow ((others => <>), True, V);
               elsif N.Text.Length > 4 then
                  Follow (L (N.Text.Data (5 .. N.Text.Length)), True, V);
               else
                  Fail ("invalid accumulator path");
               end if;
               if V.Location = Missing_Value then
                  Fail ("missing accumulator field");
               end if;

            when Int_Literal                      =>
               V :=
                 (Location     => Integer_Value,
                  Integer_Data => N.Number,
                  others       => <>);

            when Bool_Literal                     =>
               V :=
                 (Location     => Boolean_Value,
                  Boolean_Data => N.Bool,
                  others       => <>);

            when String_Literal                   =>
               V := (Location => String_Value, Expression => ID, others => <>);

            when Symbol_Literal                   =>
               V := (Location => Symbol_Value, Expression => ID, others => <>);

            when Null_Literal                     =>
               V := (Location => Null_Value, others => <>);

            when Member_Expr                      =>
               Eval (N.Left, Depth - 1, V);

            when Record_Expr | List_Expr          =>
               Member := N.Left;
               for Step in 1 .. Max_Expressions loop
                  exit when Member = 0 or Status /= OK;
                  if Member > P.Count then
                     Fail ("invalid member reference");
                     return;
                  end if;
                  Eval (P.Nodes (Member).Left, Depth - 1, A);
                  Result.Values (Member) := A;
                  if P.Mode = Require_Operation and A.Location = Missing_Value
                  then
                     Result.Keep := False;
                  end if;
                  Member := P.Nodes (Member).Next;
               end loop;
               if Member /= 0 and Status = OK then
                  Fail ("member list limit", True);
               end if;
               V :=
                 (Location   => Constructed_Value,
                  Expression => ID,
                  others     => <>);

            when Not_Expr                         =>
               Eval (N.Left, Depth - 1, A);
               Boolean_Of (A, BA);
               V :=
                 (Location     => Boolean_Value,
                  Boolean_Data => not BA,
                  others       => <>);

            when Negate_Expr                      =>
               Eval (N.Left, Depth - 1, A);
               Integer_Of (A, X);
               if X = Long_Long_Integer'First then
                  Fail ("integer negation overflow", True);
               else
                  V :=
                    (Location     => Integer_Value,
                     Integer_Data => -X,
                     others       => <>);
               end if;

            when And_Expr | Or_Expr               =>
               Eval (N.Left, Depth - 1, A);
               Boolean_Of (A, BA);
               if (N.Kind = And_Expr and not BA) or (N.Kind = Or_Expr and BA)
               then
                  BB := BA;
               else
                  Eval (N.Right, Depth - 1, B);
                  Boolean_Of (B, BB);
               end if;
               V :=
                 (Location => Boolean_Value, Boolean_Data => BB, others => <>);

            when Add_Expr .. Modulo_Expr          =>
               Eval (N.Left, Depth - 1, A);
               Eval (N.Right, Depth - 1, B);
               Integer_Of (A, X);
               Integer_Of (B, Y);
               if Status /= OK then
                  return;
               end if;
               V.Location := Integer_Value;
               case N.Kind is
                  when Add_Expr                  =>
                     if (Y > 0 and then X > Long_Long_Integer'Last - Y)
                       or else (Y < 0 and then X < Long_Long_Integer'First - Y)
                     then
                        Fail ("integer addition overflow", True);
                     else
                        V.Integer_Data := X + Y;
                     end if;

                  when Subtract_Expr             =>
                     if (Y < 0 and then X > Long_Long_Integer'Last + Y)
                       or else (Y > 0 and then X < Long_Long_Integer'First + Y)
                     then
                        Fail ("integer subtraction overflow", True);
                     else
                        V.Integer_Data := X - Y;
                     end if;

                  when Multiply_Expr             =>
                     if Magnitude (Y) /= 0
                       and then Magnitude (X)
                                > (Word (Long_Long_Integer'Last)
                                   + (if (X < 0) /= (Y < 0) then 1 else 0))
                                  / Magnitude (Y)
                     then
                        Fail ("integer multiplication overflow", True);
                     else
                        Product := Magnitude (X) * Magnitude (Y);
                        if Product > Word (Long_Long_Integer'Last) then
                           if (X < 0) /= (Y < 0)
                             and Product = Word (Long_Long_Integer'Last) + 1
                           then
                              V.Integer_Data := Long_Long_Integer'First;
                           else
                              Fail ("integer multiplication overflow", True);
                           end if;
                        elsif (X < 0) /= (Y < 0) then
                           V.Integer_Data := -Long_Long_Integer (Product);
                        else
                           V.Integer_Data := Long_Long_Integer (Product);
                        end if;
                     end if;

                  when Divide_Expr | Modulo_Expr =>
                     if Y = 0 then
                        Fail ("division by zero");
                     elsif X = Long_Long_Integer'First and Y = -1 then
                        if N.Kind = Modulo_Expr then
                           V.Integer_Data := 0;
                        else
                           Fail ("integer division overflow", True);
                        end if;
                     elsif N.Kind = Divide_Expr then
                        V.Integer_Data := X / Y;
                     else
                        V.Integer_Data := X rem Y;
                     end if;

                  when others                    =>
                     null;
               end case;

            when Equal_Expr .. Greater_Equal_Expr =>
               Eval (N.Left, Depth - 1, A);
               Eval (N.Right, Depth - 1, B);
               if N.Kind not in Equal_Expr | Not_Equal_Expr
                 and then (Is_Null (A)
                           or Is_Null (B)
                           or Kind_Of (A)
                              not in Int_Kind | String_Kind | Symbol_Kind)
               then
                  Fail
                    ("ordered comparison requires non-null Int, String or Symbol");
                  return;
               end if;
               Compare (A, B, Order);
               V :=
                 (Location     => Boolean_Value,
                  Boolean_Data =>
                    (case N.Kind is
                       when Equal_Expr      => Order = 0,
                       when Not_Equal_Expr  => Order /= 0,
                       when Less_Expr       => Order < 0,
                       when Less_Equal_Expr => Order <= 0,
                       when Greater_Expr    => Order > 0,
                       when others          => Order >= 0),
                  others       => <>);
         end case;
         Result.Values (ID) := V;
      end Eval;
      B          : Boolean;
      Root_Value : Value;
   begin
      Result := (others => <>);
      Status := OK;
      Eval (P.Root, Max_Expression_Depth, Root_Value);
      Result.Root := Root_Value;
      if P.Mode = Where_Operation then
         Boolean_Of (Root_Value, B);
         Result.Keep := B;
      elsif P.Mode = Require_Operation then
         Result.Root :=
           (Location  => Input_Value,
            Reference => (if D.Count = 0 then 0 else 1),
            others    => <>);
      end if;
   end Evaluate;
   procedure Emit
     (P         : Program;
      Result    : Evaluation;
      Data      : String;
      D         : Document;
      Table     : Symbols.Table;
      Acc_Data  : String;
      Acc_D     : Document;
      Acc_Table : Symbols.Table;
      Buffer    : in out String;
      Builder   : in out Builders.State;
      Status    : in out Status_Type)
   is
      procedure Emit_Value (V : Value; Depth : Natural; Field : String := "")
      with
        Always_Terminates,
        Subprogram_Variant => (Decreases => Depth),
        Pre                =>
          Buffer'Last < Positive'Last
          and then Documents.Valid (D, Data'Length)
          and then Documents.Valid (Acc_D, Acc_Data'Length)
          and then Symbols.Valid (Table)
          and then Symbols.Valid (Acc_Table)
          and then Builders.Valid (Builder, Buffer'Length),
        Post               => Builders.Valid (Builder, Buffer'Length)
      is
         E      : Binary.Event;
         Member : Expr_ID;
      begin
         if Status /= OK then
            return;
         end if;
         if Depth = 0 then
            Status := Resource_Limit;
            return;
         end if;
         case V.Location is
            when Missing_Value               =>
               Status := Invalid_Data;

            when Input_Value                 =>
               Documents.Copy_Value
                 (Data, D, V.Reference, Table, Buffer, Builder, Status, Field);

            when Accumulator_Value           =>
               Documents.Copy_Value
                 (Acc_Data,
                  Acc_D,
                  V.Reference,
                  Acc_Table,
                  Buffer,
                  Builder,
                  Status,
                  Field);

            when Integer_Value               =>
               E.Value_Kind := Int_Kind;
               E.Negative := V.Integer_Data < 0;
               declare
                  Raw : constant String := Raw_Integer (V.Integer_Data);
               begin
                  E.Length := Raw'Length;
                  Builders.Event_Value
                    (Raw, E, Buffer, Builder, Status, Field);
               end;

            when Boolean_Value               =>
               Builders.Boolean_Value
                 (Buffer, Builder, V.Boolean_Data, Status, Field);

            when String_Value | Symbol_Value =>
               if V.Expression = 0 then
                  Status := Invalid_Data;
                  return;
               end if;
               if V.Location = String_Value then
                  Builders.String_Value
                    (Buffer,
                     Builder,
                     Image (P.Nodes (V.Expression).Text),
                     Status,
                     Field);
               else
                  Builders.Symbol_Value
                    (Buffer,
                     Builder,
                     Image (P.Nodes (V.Expression).Text),
                     Status,
                     Field);
               end if;

            when Null_Value                  =>
               E.Value_Kind := Null_Kind;
               E.Is_Null := True;
               Builders.Event_Value ("", E, Buffer, Builder, Status, Field);

            when Constructed_Value           =>
               if V.Expression = 0 then
                  Status := Invalid_Data;
                  return;
               end if;
               Builders.Open
                 (Buffer,
                  Builder,
                  (if P.Nodes (V.Expression).Kind = Record_Expr
                   then Struct_Kind
                   else List_Kind),
                  Status,
                  Field);
               Member := P.Nodes (V.Expression).Left;
               for Step in 1 .. Max_Expressions loop
                  pragma
                    Loop_Invariant (Builders.Valid (Builder, Buffer'Length));
                  exit when Member = 0 or Status /= OK;
                  if Result.Values (Member).Location /= Missing_Value then
                     Emit_Value
                       (Result.Values (Member),
                        Depth - 1,
                        (if P.Nodes (V.Expression).Kind = Record_Expr
                         then Image (P.Nodes (Member).Text)
                         else ""));
                  end if;
                  Member := P.Nodes (Member).Next;
               end loop;
               if Member /= 0 and Status = OK then
                  Status := Resource_Limit;
                  return;
               end if;
               Builders.Close (Buffer, Builder, Status);
         end case;
      end Emit_Value;
      V : Value := Result.Root;
   begin
      if not Result.Keep then
         return;
      end if;
      if P.Mode = Where_Operation then
         V := (Location => Input_Value, Reference => 1, others => <>);
      end if;
      Emit_Value (V, Max_Expression_Depth);
   end Emit;
end Manipulation.Runtime;
