with Ion.Buffers;

package body Ion.Numbers
  with SPARK_Mode
is
   procedure Read_Var
     (Data         : String;
      Pos          : in out Natural;
      Signed_First : Boolean;
      Value        : out Natural;
      Negative     : out Boolean;
      Status       : out Status_Type)
   with
     Pre  => Pos <= Data'Length,
     Post =>
       Pos <= Data'Length
       and then Pos >= Pos'Old
       and then (if Status = OK then Pos > Pos'Old)
   is
      B, Digit : Octet;
      First    : Boolean := True;
   begin
      Value := 0;
      Negative := False;
      Status := Need_Input;
      while Pos < Data'Length loop
         pragma Loop_Invariant (Pos <= Data'Length);
         pragma Loop_Invariant (Pos >= Pos'Loop_Entry);
         pragma Loop_Variant (Decreases => Data'Length - Pos);
         B := Byte (Data, Pos);
         Pos := Pos + 1;
         if First and Signed_First then
            Negative := (B / 64) mod 2 = 1;
            Digit := B mod 64;
         else
            Digit := B mod 128;
         end if;
         if Value > (Natural'Last - Digit) / 128 then
            Status := Resource_Limit;
            return;
         end if;
         Value := Value * 128 + Digit;
         if B >= 128 then
            Status := OK;
            return;
         end if;
         First := False;
      end loop;
   end Read_Var;
   procedure Var_UInt
     (Data   : String;
      Pos    : in out Natural;
      Value  : out Natural;
      Status : out Status_Type)
   is
      Negative : Boolean;
   begin
      Read_Var (Data, Pos, False, Value, Negative, Status);
   end Var_UInt;
   procedure Var_Int
     (Data     : String;
      Pos      : in out Natural;
      Value    : out Natural;
      Negative : out Boolean;
      Status   : out Status_Type) is
   begin
      Read_Var (Data, Pos, True, Value, Negative, Status);
   end Var_Int;
   procedure UInt
     (Data : String; Value : out Natural; Status : out Status_Type)
   is
      B : Octet;
   begin
      Value := 0;
      Status := OK;
      for C of Data loop
         B := Character'Pos (C);
         if Value > (Natural'Last - B) / 256 then
            Status := Resource_Limit;
            return;
         end if;
         Value := Value * 256 + B;
      end loop;
   end UInt;
   procedure Write_Var_UInt
     (Value  : Natural;
      Buffer : in out String;
      Used   : in out Natural;
      Status : in out Status_Type)
   is
      Temp : String (1 .. 5) := [others => Character'Val (0)];
      N    : Natural := Value;
      P    : Positive := 5;
   begin
      Temp (P) := Character'Val (128 + N mod 128);
      N := N / 128;
      while N > 0 loop
         pragma Loop_Invariant (P in 2 .. 5);
         pragma Loop_Variant (Decreases => N);
         P := P - 1;
         Temp (P) := Character'Val (N mod 128);
         N := N / 128;
         exit when P = 1;
      end loop;
      Buffers.Append (Buffer, Used, Temp (P .. 5), Status);
   end Write_Var_UInt;
   procedure Multiply
     (Decimal_Buffer : in out String;
      Used           : in out Natural;
      Factor         : Positive;
      Addend         : Natural;
      Status         : in out Status_Type)
   is
      Carry : Natural := Addend;
      N     : Natural;
   begin
      if Status /= OK then
         return;
      end if;
      for J in 0 .. Used - 1 loop
         pragma Loop_Invariant (Carry <= 255);
         N :=
           (Character'Pos (Decimal_Buffer (Decimal_Buffer'First + J)) mod 10)
           * Factor
           + Carry;
         Decimal_Buffer (Decimal_Buffer'First + J) := Character'Val (N mod 10);
         Carry := N / 10;
      end loop;
      while Carry > 0 loop
         pragma Loop_Invariant (Used <= Decimal_Buffer'Length);
         pragma Loop_Variant (Decreases => Carry);
         if Used = Decimal_Buffer'Length then
            Status := Resource_Limit;
            return;
         end if;
         Decimal_Buffer (Decimal_Buffer'First + Used) :=
           Character'Val (Carry mod 10);
         Used := Used + 1;
         Carry := Carry / 10;
      end loop;
   end Multiply;
   procedure Image
     (Data         : String;
      Group_Bits   : Positive;
      Signed_First : Boolean;
      Buffer       : out String;
      Used         : out Natural;
      Status       : out Status_Type)
   is
      B : Natural;
      N : Natural;
   begin
      Buffer := [others => Character'Val (0)];
      Used := 0;
      Status := OK;
      for J in Data'Range loop
         pragma Loop_Invariant (Used <= Buffer'Length);
         B := Character'Pos (Data (J));
         if J = Data'First and Signed_First then
            B := B mod (if Group_Bits = 8 then 128 else 64);
         else
            B := B mod (if Group_Bits = 7 then 128 else 256);
         end if;
         Multiply
           (Buffer, Used, (if Group_Bits = 7 then 128 else 256), B, Status);
         if Status /= OK then
            return;
         end if;
      end loop;
      if Used = 0 then
         if Buffer'Length = 0 then
            Status := Resource_Limit;
            return;
         end if;
         Used := 1;
      end if;
      for J in 0 .. Used / 2 - 1 loop
         N := Character'Pos (Buffer (Buffer'First + J));
         Buffer (Buffer'First + J) := Buffer (Buffer'First + (Used - 1 - J));
         Buffer (Buffer'First + (Used - 1 - J)) := Character'Val (N);
      end loop;
      for J in 0 .. Used - 1 loop
         Buffer (Buffer'First + J) :=
           Character'Val
             (48 + Character'Pos (Buffer (Buffer'First + J)) mod 10);
      end loop;
   end Image;
end Ion.Numbers;
