with Fast_Strings;
with Ore.Characters;
with Ore.Images;

package body Network_Addresses
  with SPARK_Mode
is
   use type Ore.Decimals.Read_Status;

   function Octet (S : String) return String
   is (if S'Length not in 1 .. 3
         or else (S'Length > 1 and then S (S'First) = '0')
       then ""
       else
         (declare
            D : constant Ore.Decimals.Read_Result :=
              Ore.Decimals.Read (S, 255);
          begin
            (if D.Status = Ore.Decimals.Ok and then D.Value <= 255
             then (1 => Character'Val (D.Value))
             else "")))
   with Post => Octet'Result'Length <= 1;

   function Hex_Value (S : String) return Integer
   is (if S'Length = 0
       then 0
       else
         (declare
            High : constant Integer := Hex_Value (S (S'First .. S'Last - 1));
            Low  : constant Integer := Ore.Characters.Value (S (S'Last), 16);
          begin
            (if High not in 0 .. 4095 or else Low < 0
             then -1
             else 16 * High + Low)))
   with
     Pre                => S'Length <= 4,
     Subprogram_Variant => (Decreases => S'Length),
     Post               => Hex_Value'Result in -1 .. 65535;

   function Word (S : String) return String
   is (if S'Length not in 1 .. 4
       then ""
       else
         (declare
            V : constant Integer := Hex_Value (S);
          begin
            (if V < 0
             then ""
             else
               (1 => Character'Val (V / 256),
                2 => Character'Val (V mod 256)))))
   with Post => Word'Result'Length in 0 | 2;

   --  Split one side of an optional "::". A dotted final component
   --  consumes four bytes. An empty result always means failure here.
   function Fields
     (S : String; Hex, Allow_Tail : Boolean; Space : Natural) return String
   with
     Pre                => Space <= 16 and then S'Length <= 45,
     Subprogram_Variant =>
       (Decreases => Space, Decreases => Boolean'Pos (Hex)),
     Post               =>
       Fields'Result'Length <= Space and then Fields'Result'First = 1
   is
      I     : constant Natural :=
        Fast_Strings.Find (S, (if Hex then ':' else '.'));
      Width : constant Positive := (if Hex then 2 else 1);
   begin
      if S'Length = 0 or else Space < Width then
         return "";
      elsif I = 0 then
         if Hex
           and then Allow_Tail
           and then Space >= 4
           and then Fast_Strings.Find (S, '.') /= 0
         then
            declare
               Tail : constant String := Fields (S, False, False, 4);
            begin
               return (if Tail'Length = 4 then Tail else "");
            end;
         end if;
         return (if Hex then Word (S) else Octet (S));
      elsif I = S'Last then
         return "";
      end if;
      declare
         Head : constant String :=
           (if Hex
            then Word (S (S'First .. I - 1))
            else Octet (S (S'First .. I - 1)));
         Rest : constant String :=
           Fields (S (I + 1 .. S'Last), Hex, Allow_Tail, Space - Width);
      begin
         return
           (if Head'Length /= Width or else Rest'Length = 0
            then ""
            else Head & Rest);
      end;
   end Fields;

   function Decode (Text : String) return String is
   begin
      if Text'Length not in 2 .. 45 then
         return "";
      end if;
      declare
         S   : constant String (1 .. Text'Length) := Text;
         Gap : constant Natural := Fast_Strings.Find (S, "::");
      begin
         if Gap = 0 then
            declare
               Hex  : constant Boolean := Fast_Strings.Find (S, ':') /= 0;
               N    : constant Positive := (if Hex then 16 else 4);
               Data : constant String := Fields (S, Hex, True, N);
            begin
               return (if Data'Length = N then Data else "");
            end;
         else
            declare
               L : constant String :=
                 Fields (S (1 .. Gap - 1), True, False, 14);
               R : constant String :=
                 Fields (S (Gap + 2 .. S'Last), True, True, 14);
               N : constant Natural := L'Length + R'Length;
            begin
               if (Gap > 1 and then L'Length = 0)
                 or else (Gap + 1 < S'Last and then R'Length = 0)
                 or else N > 14
               then
                  return "";
               end if;
               return L & String'(1 .. 16 - N => ASCII.NUL) & R;
            end;
         end if;
      end;
   end Decode;

   function Pair (C : Character) return String
   is (1 => Ore.Characters.Symbol (Character'Pos (C) / 16),
       2 => Ore.Characters.Symbol (Character'Pos (C) mod 16))
   with Post => Pair'Result'Length = 2;
   function Groups (Data : String; Count : Positive) return String
   is (if Count = 1
       then Pair (Data (1)) & Pair (Data (2))
       else
         Groups (Data, Count - 1)
         & ":"
         & Pair (Data (2 * Count - 1))
         & Pair (Data (2 * Count)))
   with
     Pre                =>
       Data'First = 1 and then Data'Length = 16 and then Count <= 8,
     Post               =>
       Groups'Result'Length = 5 * Count - 1 and then Groups'Result'First = 1,
     Subprogram_Variant => (Decreases => Count);

   function Image (IP : Address) return String
   is (if IP.Kind = IPv4
       then
         Ore.Images.Decimal (Character'Pos (IP.V4 (1)))
         & "."
         & Ore.Images.Decimal (Character'Pos (IP.V4 (2)))
         & "."
         & Ore.Images.Decimal (Character'Pos (IP.V4 (3)))
         & "."
         & Ore.Images.Decimal (Character'Pos (IP.V4 (4)))
       else Groups (IP.V6, 8));
end Network_Addresses;
