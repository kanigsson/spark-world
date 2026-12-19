package body Auth_Forms
  with SPARK_Mode
is
   function Digit (C : Character) return Natural
   is (case C is
         when '0' .. '9' => Character'Pos (C) - Character'Pos ('0'),
         when 'a' .. 'f' => Character'Pos (C) - Character'Pos ('a') + 10,
         when 'A' .. 'F' => Character'Pos (C) - Character'Pos ('A') + 10,
         when others     => 16);

   procedure Decode (Data : String; Login : Boolean; Value : out Submission) is
      I, Stop : Positive;
      C       : Character;
      Hi, Lo  : Natural;
   begin
      Value := (others => <>);
      if Data'Last < 69
        or else Data (1 .. 5) /= "csrf="
        or else not Is_Token (Data (6 .. 69))
      then
         return;
      end if;
      Value.Challenge := Data (6 .. 69);
      if not Login then
         Value.Valid := Data'Last = 69;
         return;
      end if;
      if Data'Last < 76 or else Data (70 .. 75) /= "&user=" then
         return;
      end if;
      Stop := Boundary (Data (76 .. Data'Last), '&');
      if not Valid_Id (Data (76 .. Stop - 1))
        or else Stop + 10 > Data'Last
        or else Data (Stop .. Stop + 9) /= "&password="
      then
         return;
      end if;
      Value.Username (1 .. Stop - 76) := Data (76 .. Stop - 1);
      I := Stop + 10;
      while I <= Data'Last loop
         if Value.Size = 256 or else Data (I) = '&' then
            return;
         end if;
         C := Data (I);
         if C = '%' then
            if I + 2 > Data'Last then
               return;
            end if;
            Hi := Digit (Data (I + 1));
            Lo := Digit (Data (I + 2));
            if Hi > 15 or Lo > 15 then
               return;
            end if;
            C := Character'Val (Hi * 16 + Lo);
            I := I + 2;
         elsif C = '+' then
            C := ' ';
         end if;
         if C in ASCII.NUL | ASCII.LF | ASCII.CR then
            return;
         end if;
         Value.Size := Value.Size + 1;
         Value.Password (Value.Size) := C;
         I := I + 1;
         pragma Loop_Invariant (Value.Size > 0);
         pragma Loop_Variant (Increases => I);
      end loop;
      Value.Valid := True;
   end Decode;
end Auth_Forms;
