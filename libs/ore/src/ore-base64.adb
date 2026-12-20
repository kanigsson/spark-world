package body Ore.Base64
  with SPARK_Mode
is
   function Symbol (N : Sextet) return Character
   is (case N is
         when 0 .. 25  => Character'Val (Character'Pos ('A') + N),
         when 26 .. 51 => Character'Val (Character'Pos ('a') + N - 26),
         when 52 .. 61 => Character'Val (Character'Pos ('0') + N - 52),
         when 62       => '+',
         when 63       => '/')
   with Post => (Static => Value (Symbol'Result) = N);

   function Encode (Data : String) return Quartet is
      A : constant Natural := Character'Pos (Data (Data'First));
      B : constant Natural :=
        (if Data'Length >= 2
         then Character'Pos (Data (Data'First + 1))
         else 0);
      C : constant Natural :=
        (if Data'Length = 3 then Character'Pos (Data (Data'Last)) else 0);
   begin
      return
        [Symbol (A / 4),
         Symbol (A mod 4 * 16 + B / 16),
         (if Data'Length >= 2 then Symbol (B mod 16 * 4 + C / 64) else '='),
         (if Data'Length = 3 then Symbol (C mod 64) else '=')];
   end Encode;

   function Decode (Q : Quartet; Final : Boolean := True) return String is
      S : String (1 .. 3) := (others => ASCII.NUL);
   begin
      if not Valid (Q, Final) then
         return "";
      end if;
      S (1) := Character'Val (Value (Q (1)) * 4 + Value (Q (2)) / 16);
      if Q (3) = '=' then
         return S (1 .. 1);
      end if;
      S (2) := Character'Val (Value (Q (2)) mod 16 * 16 + Value (Q (3)) / 4);
      if Q (4) = '=' then
         return S (1 .. 2);
      end if;
      S (3) := Character'Val (Value (Q (3)) mod 4 * 64 + Value (Q (4)));
      return S;
   end Decode;
end Ore.Base64;
