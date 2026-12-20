--  RFC 4648 standard alphabet. Each Character carries one raw byte.

package Ore.Base64
  with Pure, SPARK_Mode, Always_Terminates
is
   subtype Quartet is String (1 .. 4);
   subtype Sextet is Natural range 0 .. 63;
   subtype Code is Integer range -1 .. 63;

   --  Padding and non-alphabet characters have no sextet.
   function Value (C : Character) return Code
   is (case C is
         when 'A' .. 'Z' => Character'Pos (C) - Character'Pos ('A'),
         when 'a' .. 'z' => Character'Pos (C) - Character'Pos ('a') + 26,
         when '0' .. '9' => Character'Pos (C) - Character'Pos ('0') + 52,
         when '+'        => 62,
         when '/'        => 63,
         when others     => -1);

   function Encode (Data : String) return Quartet
   with
     Pre  => Data'Length in 1 .. 3,
     Post =>
       (Static =>
          (declare
             A : constant Natural := Character'Pos (Data (Data'First));
             B : constant Natural :=
               (if Data'Length >= 2
                then Character'Pos (Data (Data'First + 1))
                else 0);
             C : constant Natural :=
               (if Data'Length = 3
                then Character'Pos (Data (Data'Last))
                else 0);
             Q : constant Quartet := Encode'Result;
           begin
             Value (Q (1)) = A / 4
             and then Value (Q (2)) = A mod 4 * 16 + B / 16
             and then (if Data'Length = 1
                       then Q (3) = '='
                       else Value (Q (3)) = B mod 16 * 4 + C / 64)
             and then (if Data'Length < 3
                       then Q (4) = '='
                       else Value (Q (4)) = C mod 64)));

   --  Only the final group may contain padding. Unused bits must be zero.
   function Valid (Q : Quartet; Final : Boolean) return Boolean
   is (Value (Q (1)) >= 0
       and then Value (Q (2)) >= 0
       and then (if Q (3) = '='
                 then
                   Final and then Q (4) = '=' and then Value (Q (2)) mod 16 = 0
                 else
                   Value (Q (3)) >= 0
                   and then (if Q (4) = '='
                             then Final and then Value (Q (3)) mod 4 = 0
                             else Value (Q (4)) >= 0)));

   --  An empty result unambiguously reports a malformed quartet.
   function Decode (Q : Quartet; Final : Boolean := True) return String
   with
     Post =>
       (Static =>
          (declare
             S : constant String := Decode'Result;
           begin
             S'First = 1
             and then (if not Valid (Q, Final)
                       then S'Length = 0
                       else
                         S'Length
                         = (if Q (3) = '='
                            then 1
                            elsif Q (4) = '='
                            then 2
                            else 3)
                         and then Character'Pos (S (1))
                                  = Value (Q (1)) * 4 + Value (Q (2)) / 16
                         and then (if S'Length >= 2
                                   then
                                     Character'Pos (S (2))
                                     = Value (Q (2))
                                       mod 16
                                       * 16
                                       + Value (Q (3)) / 4)
                         and then (if S'Length = 3
                                   then
                                     Character'Pos (S (3))
                                     = Value (Q (3))
                                       mod 4
                                       * 64
                                       + Value (Q (4))))));
end Ore.Base64;
