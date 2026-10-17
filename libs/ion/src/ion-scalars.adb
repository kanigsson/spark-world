with Ion.Numbers;
with Unicode_Text.UTF_8;

package body Ion.Scalars
  with SPARK_Mode
is
   function Days (Year, Month : Positive) return Positive is
   begin
      case Month is
         when 2              =>
            return
              (if Year mod 4 = 0 and (Year mod 100 /= 0 or Year mod 400 = 0)
               then 29
               else 28);

         when 4 | 6 | 9 | 11 =>
            return 30;

         when others         =>
            return 31;
      end case;
   end Days;
   procedure Skip_Var
     (Data : String; Pos : in out Natural; Status : out Status_Type)
   is
      B : Octet;
   begin
      Status := Invalid_Data;
      while Pos < Data'Length loop
         pragma Loop_Invariant (Pos <= Data'Length);
         pragma Loop_Invariant (Pos >= Pos'Loop_Entry);
         pragma Loop_Variant (Decreases => Data'Length - Pos);
         B := Byte (Data, Pos);
         Pos := Pos + 1;
         if B >= 128 then
            Status := OK;
            return;
         end if;
      end loop;
   end Skip_Var;
   procedure Read_Timestamp
     (Data : String; Item : out Timestamp; Status : out Status_Type)
   is
      P     : Natural := 0;
      N     : Natural;
      Neg   : Boolean;
      Coeff : String (1 .. 32_768);
      Count : Natural;
   begin
      Item := (others => <>);
      Numbers.Var_Int (Data, P, N, Neg, Status);
      if Status /= OK then
         return;
      end if;
      if N > 1439 then
         Status := Invalid_Data;
         return;
      end if;
      Item.Unknown_Offset := Neg and N = 0;
      Item.Offset := (if Neg then -Integer (N) else Integer (N));
      Numbers.Var_UInt (Data, P, N, Status);
      if Status /= OK then
         return;
      end if;
      if N not in 1 .. 9999 then
         Status := Invalid_Data;
         return;
      end if;
      Item.Year := N;
      if P < Data'Length then
         Numbers.Var_UInt (Data, P, N, Status);
         if Status /= OK then
            return;
         end if;
         if N not in 1 .. 12 then
            Status := Invalid_Data;
            return;
         end if;
         Item.Month := N;
         Item.Precision := 1;
      end if;
      if P < Data'Length then
         Numbers.Var_UInt (Data, P, N, Status);
         if Status /= OK then
            return;
         end if;
         if N not in 1 .. Days (Item.Year, Item.Month) then
            Status := Invalid_Data;
            return;
         end if;
         Item.Day := N;
         Item.Precision := 2;
      end if;
      if P < Data'Length then
         Numbers.Var_UInt (Data, P, N, Status);
         if Status /= OK then
            return;
         end if;
         if N > 23 then
            Status := Invalid_Data;
            return;
         end if;
         Item.Hour := N;
         Numbers.Var_UInt (Data, P, N, Status);
         if Status /= OK then
            return;
         end if;
         if N > 59 then
            Status := Invalid_Data;
            return;
         end if;
         Item.Minute := N;
         Item.Precision := 3;
      end if;
      if Item.Precision < 3 then
         Item.Unknown_Offset := True;
         Item.Offset := 0;
      end if;
      if P < Data'Length then
         Numbers.Var_UInt (Data, P, N, Status);
         if Status /= OK then
            return;
         end if;
         if N > 59 then
            Status := Invalid_Data;
            return;
         end if;
         Item.Second := N;
         Item.Precision := 4;
      end if;
      if P < Data'Length then
         Numbers.Var_Int (Data, P, N, Neg, Status);
         if Status /= OK then
            return;
         end if;
         Item.Fraction_Pos := P;
         Numbers.Image
           (Slice (Data, P, Data'Length - P), 8, True, Coeff, Count, Status);
         if Status /= OK then
            return;
         end if;
         if P < Data'Length
           and then Byte (Data, P) >= 128
           and then not (Count = 1 and then Coeff (1) = '0')
         then
            Status := Invalid_Data;
            return;
         end if;
         if Count = 1 and then Coeff (1) = '0' then
            if Neg and N > 0 then
               Item.Fraction_Scale := N;
               Item.Precision := 5;
            end if;
         elsif not Neg or Count > N then
            Status := Invalid_Data;
            return;
         else
            Item.Fraction_Scale := N;
            Item.Precision := 5;
         end if;
      end if;
      Status := OK;
   end Read_Timestamp;
   procedure Validate
     (Value_Kind : Kind;
      Data       : String;
      Negative   : Boolean;
      Status     : out Status_Type)
   is
      P       : Natural := 0;
      Nonzero : Boolean := False;
      T       : Timestamp;
   begin
      Status := OK;
      case Value_Kind is
         when String_Kind    =>
            if not Unicode_Text.UTF_8.Is_Valid_UTF_8 (Data) then
               Status := Invalid_UTF8;
            end if;

         when Int_Kind       =>
            for C of Data loop
               Nonzero := Nonzero or Character'Pos (C) /= 0;
            end loop;
            if Negative and not Nonzero then
               Status := Invalid_Data;
            end if;

         when Decimal_Kind   =>
            if Data'Length > 0 then
               Skip_Var (Data, P, Status);
            end if;

         when Timestamp_Kind =>
            Read_Timestamp (Data, T, Status);
            if Status = Need_Input then
               Status := Invalid_Data;
            end if;

         when Float_Kind     =>
            if Data'Length not in 0 | 4 | 8 then
               Status := Invalid_Data;
            end if;

         when others         =>
            null;
      end case;
   end Validate;
end Ion.Scalars;
