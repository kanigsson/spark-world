package body Tui.UTF8
  with SPARK_Mode => On
is

   procedure Check_1 (P : Natural)
   with
     Ghost,
     Pre  => P <= 127,
     Post =>
       Sequence_Length (Tui.Byte (P), 0, 0, 0, 1) = 1
       and then Value (Tui.Byte (P), 0, 0, 0, 1) = P
   is
   begin
      null;
   end Check_1;

   procedure Check_2 (P : Natural)
   with
     Ghost,
     Pre  => P in 128 .. 2047,
     Post =>
       Sequence_Length
         (Tui.Byte (16#C0# + P / 64), Tui.Byte (16#80# + P mod 64), 0, 0, 2)
       = 2
       and then Value
                  (Tui.Byte (16#C0# + P / 64),
                   Tui.Byte (16#80# + P mod 64),
                   0,
                   0,
                   2)
                = P
   is
   begin
      pragma Assert (P = (P / 64) * 64 + P mod 64);
      pragma Assert (P / 64 = (P / 4096) * 64 + (P / 64) mod 64);
      pragma Assert (P / 4096 = (P / 262144) * 64 + (P / 4096) mod 64);
      pragma
        Assert
          (Scalar_2 (Tui.Byte (16#C0# + P / 64), Tui.Byte (16#80# + P mod 64))
             = P);
   end Check_2;

   procedure Check_3 (P : Natural)
   with
     Ghost,
     Pre  => P in 2048 .. 65535 and then P not in 16#D800# .. 16#DFFF#,
     Post =>
       Sequence_Length
         (Tui.Byte (16#E0# + P / 4096),
          Tui.Byte (16#80# + (P / 64) mod 64),
          Tui.Byte (16#80# + P mod 64),
          0,
          3)
       = 3
       and then Value
                  (Tui.Byte (16#E0# + P / 4096),
                   Tui.Byte (16#80# + (P / 64) mod 64),
                   Tui.Byte (16#80# + P mod 64),
                   0,
                   3)
                = P
   is
   begin
      pragma Assert (P = (P / 64) * 64 + P mod 64);
      pragma Assert (P / 64 = (P / 4096) * 64 + (P / 64) mod 64);
      pragma Assert (P / 4096 = (P / 262144) * 64 + (P / 4096) mod 64);
      pragma
        Assert
          (Scalar_3
             (Tui.Byte (16#E0# + P / 4096),
              Tui.Byte (16#80# + (P / 64) mod 64),
              Tui.Byte (16#80# + P mod 64))
             = P);
   end Check_3;

   procedure Check_4 (P : Natural)
   with
     Ghost,
     Pre  => P in 65536 .. 1114111,
     Post =>
       Sequence_Length
         (Tui.Byte (16#F0# + P / 262144),
          Tui.Byte (16#80# + (P / 4096) mod 64),
          Tui.Byte (16#80# + (P / 64) mod 64),
          Tui.Byte (16#80# + P mod 64),
          4)
       = 4
       and then Value
                  (Tui.Byte (16#F0# + P / 262144),
                   Tui.Byte (16#80# + (P / 4096) mod 64),
                   Tui.Byte (16#80# + (P / 64) mod 64),
                   Tui.Byte (16#80# + P mod 64),
                   4)
                = P
   is
   begin
      pragma Assert (P = (P / 64) * 64 + P mod 64);
      pragma Assert (P / 64 = (P / 4096) * 64 + (P / 64) mod 64);
      pragma Assert (P / 4096 = (P / 262144) * 64 + (P / 4096) mod 64);
      pragma
        Assert
          (Scalar_4
             (Tui.Byte (16#F0# + P / 262144),
              Tui.Byte (16#80# + (P / 4096) mod 64),
              Tui.Byte (16#80# + (P / 64) mod 64),
              Tui.Byte (16#80# + P mod 64))
             = P);
   end Check_4;

   --  Isolate string construction from the scalar arithmetic proof. Callers
   --  see the four exact octets without expanding aggregates under the codec.
   function Packed (B0, B1, B2, B3 : Tui.Byte; N : Positive) return String
   with
     Pre  => N <= 4,
     Post =>
       Packed'Result'First = 1
       and then Packed'Result'Last = N
       and then String_Byte (Packed'Result, 1) = B0
       and then String_Byte (Packed'Result, 2) = (if N >= 2 then B1 else 0)
       and then String_Byte (Packed'Result, 3) = (if N >= 3 then B2 else 0)
       and then String_Byte (Packed'Result, 4) = (if N >= 4 then B3 else 0)
   is
      function C (B : Tui.Byte) return Character
      is (Character'Val (B));
   begin
      case N is
         when 1      =>
            return (1 => C (B0));

         when 2      =>
            return (C (B0), C (B1));

         when 3      =>
            return (C (B0), C (B1), C (B2));

         when others =>
            return (C (B0), C (B1), C (B2), C (B3));
      end case;
   end Packed;

   function Encode (G : Wide_Wide_Character) return String is
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Value);
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Sequence_Length);
      P : constant Natural := Normalized (G);
   begin
      if P < 128 then
         Check_1 (P);
         return Packed (Tui.Byte (P), 0, 0, 0, 1);
      elsif P < 2048 then
         Check_2 (P);
         return
           Packed
             (Tui.Byte (192 + P / 64), Tui.Byte (128 + P mod 64), 0, 0, 2);
      elsif P < 65536 then
         Check_3 (P);
         return
           Packed
             (Tui.Byte (224 + P / 4096),
              Tui.Byte (128 + (P / 64) mod 64),
              Tui.Byte (128 + P mod 64),
              0,
              3);
      else
         Check_4 (P);
         return
           Packed
             (Tui.Byte (240 + P / 262144),
              Tui.Byte (128 + (P / 4096) mod 64),
              Tui.Byte (128 + (P / 64) mod 64),
              Tui.Byte (128 + P mod 64),
              4);
      end if;
   end Encode;

   ------------
   -- Decode --
   ------------

   procedure Decode
     (B0, B1, B2, B3 : Tui.Byte;
      Avail          : Positive;
      CP             : out Tui.Code_Point;
      Len            : out Positive)
   is
      --  The length classifier already settles well-formedness; the branches
      --  below only extract the scalar value, reusing the very arithmetic the
      --  classifier checked, so the prover sees each result inside its range.
      L : constant Natural := Sequence_Length (B0, B1, B2, B3, Avail);
   begin
      if L = 0 then
         CP := Replacement;
         Len := 1;
      else
         Len := L;
         case L is
            when 1      =>
               CP := Natural (B0);

            when 2      =>
               CP := Scalar_2 (B0, B1);

            when 3      =>
               CP := Scalar_3 (B0, B1, B2);

            when others =>
               CP := Scalar_4 (B0, B1, B2, B3);  --  L = 4
         end case;
      end if;
   end Decode;

end Tui.UTF8;
