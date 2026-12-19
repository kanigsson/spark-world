package body Auth_Forms
  with SPARK_Mode
is
   function Digit (C : Character) return Natural
   is (case C is
         when '0' .. '9' => Character'Pos (C) - Character'Pos ('0'),
         when 'a' .. 'f' => Character'Pos (C) - Character'Pos ('a') + 10,
         when 'A' .. 'F' => Character'Pos (C) - Character'Pos ('A') + 10,
         when others     => 16);

   --  One decoded octet or a rejected escape. Width zero rejects.
   type Octet is record
      Byte  : Character;
      Width : Natural range 0 .. 3;
   end record;
   Error : constant Octet := (ASCII.NUL, 0);

   function Read (S : String; I : Positive) return Octet
   is (if S (I) = '&'
       then Error
       elsif S (I) = '+'
       then (' ', 1)
       elsif S (I) /= '%'
       then (S (I), 1)
       elsif I + 2 > S'Last
         or else Digit (S (I + 1)) > 15
         or else Digit (S (I + 2)) > 15
       then Error
       else (Character'Val (Digit (S (I + 1)) * 16 + Digit (S (I + 2))), 3))
   with Pre => S'First = 1 and S'Length <= 4096 and I <= S'Last;

   function Append (V : Submission; C : Character) return Submission
   is (V
       with delta
         Size     => V.Size + 1,
         Password => (V.Password with delta V.Size + 1 => C))
   with Pre => V.Size < 256;

   function Padded (Id : String) return Name
   is (Id & String'(1 .. 32 - Id'Length => ' '))
   with Pre => Id'Length in 1 .. 32 and Id'Last <= 4096;

   function Header (Data : String; Stop : Positive) return Submission
   is (Challenge => Data (6 .. 69),
       Username  => Padded (Data (76 .. Stop - 1)),
       others    => <>)
   with Pre => Data'First = 1 and Stop in 77 .. 108 and Stop <= Data'Last;

   function Password
     (S : String; I : Positive; V : Submission) return Submission
   is (if I > S'Last
       then (V with delta Valid => True)
       elsif V.Size = 256
         or else Read (S, I).Byte in ASCII.NUL | ASCII.LF | ASCII.CR
       then V
       else Password (S, I + Read (S, I).Width, Append (V, Read (S, I).Byte)))
   with
     Ghost,
     Pre                => S'First = 1 and S'Length <= 4096,
     Subprogram_Variant => (Increases => I);

   function Reference (Data : String; Login : Boolean) return Submission
   is (if Data'Last < 69
         or else Data (1 .. 5) /= "csrf="
         or else not Is_Token (Data (6 .. 69))
       then (others => <>)
       else
         (declare
            Initial : constant Submission :=
              (Challenge => Data (6 .. 69), others => <>);
          begin
            (if not Login
             then (Initial with delta Valid => Data'Last = 69)
             elsif Data'Last < 76 or else Data (70 .. 75) /= "&user="
             then Initial
             else
               (declare
                  Stop : constant Positive :=
                    Boundary (Data (76 .. Data'Last), '&');
                  Id   : constant String := Data (76 .. Stop - 1);
                begin
                  (if not Valid_Id (Id)
                     or else Stop + 10 > Data'Last
                     or else Data (Stop .. Stop + 9) /= "&password="
                   then Initial
                   else Password (Data, Stop + 10, Header (Data, Stop)))))));

   procedure Decode (Data : String; Login : Boolean; Value : out Submission) is
      I, Stop : Positive;
      Item    : Octet;
   begin
      Value := (others => <>);
      if Data'Last < 69
        or else Data (1 .. 5) /= "csrf="
        or else not Is_Token (Data (6 .. 69))
      then
         pragma Assert (Value = Reference (Data, Login));
         return;
      end if;
      Value := (Challenge => Data (6 .. 69), others => <>);
      if not Login then
         Value.Valid := Data'Last = 69;
         pragma Assert (Value = Reference (Data, Login));
         return;
      end if;
      if Data'Last < 76 or else Data (70 .. 75) /= "&user=" then
         pragma Assert (Value = Reference (Data, Login));
         return;
      end if;
      Stop := Boundary (Data (76 .. Data'Last), '&');
      if not Valid_Id (Data (76 .. Stop - 1))
        or else Stop + 10 > Data'Last
        or else Data (Stop .. Stop + 9) /= "&password="
      then
         pragma Assert (Value = Reference (Data, Login));
         return;
      end if;
      Value := Header (Data, Stop);
      I := Stop + 10;
      pragma
        Assert
          (Reference (Data, Login)
             = Password (Data, Stop + 10, Header (Data, Stop)));
      while I <= Data'Last loop
         pragma
           Loop_Invariant
             (Password (Data, I, Value) = Reference (Data, Login));
         pragma
           Loop_Invariant
             (Is_Token (Value.Challenge) and Value.Username (1) /= ' ');
         pragma Loop_Invariant (I = Stop + 10 or Value.Size > 0);
         pragma Loop_Variant (Increases => I);
         Item := Read (Data, I);
         if Value.Size = 256 or Item.Byte in ASCII.NUL | ASCII.LF | ASCII.CR
         then
            pragma Assert (Value = Reference (Data, Login));
            return;
         end if;
         pragma
           Assert
             (Password (Data, I, Value)
                = Password (Data, I + Item.Width, Append (Value, Item.Byte)));
         Value := Append (Value, Item.Byte);
         I := I + Item.Width;
      end loop;
      pragma Assert (Password (Data, I, Value) = Reference (Data, Login));
      Value.Valid := True;
      pragma Assert (Value = Reference (Data, Login));
   end Decode;
end Auth_Forms;
