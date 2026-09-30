with Git_Changes.Core.Validation;

package body Git_Changes.Core.Blame
  with SPARK_Mode
is

   procedure Parse_Header
     (Line     : String;
      Id_Last  : out Natural;
      Original : out Natural;
      Final    : out Natural;
      Valid    : out Boolean)
   is
      Pos : Natural;

      --  One space, then a decimal field that ends at a space or at the end
      --  of the line.
      procedure Field (Value : out Natural; OK : out Boolean)
      with
        Pre  =>
          Line'Last < Positive'Last
          and then Pos >= Line'First
          and then Pos - 1 <= Line'Last,
        Post => Pos >= Line'First and then Pos - 1 <= Line'Last
      is
         First : Positive;
      begin
         Value := 0;
         OK := False;
         if Pos > Line'Last or else Line (Pos) /= ' ' then
            return;
         end if;
         Pos := Pos + 1;
         First := Pos;
         while Pos <= Line'Last and then Line (Pos) /= ' ' loop
            pragma Loop_Invariant (Pos >= First);
            pragma Loop_Variant (Increases => Pos);
            Pos := Pos + 1;
         end loop;
         Git_Changes.Core.Validation.Parse_Natural
           (Line (First .. Pos - 1), Value, OK);
      end Field;

      Group : Natural;
      OK    : Boolean;
   begin
      Id_Last := 0;
      Original := 0;
      Final := 0;
      Valid := False;
      if Line'Length < 40 or else Line'Last = Positive'Last then
         return;
      end if;
      Pos := Line'First;
      while Pos <= Line'Last and then Line (Pos) /= ' ' loop
         pragma Loop_Invariant (Pos in Line'Range);
         pragma Loop_Variant (Increases => Pos);
         Pos := Pos + 1;
      end loop;
      if Pos = Line'First
        or else not Git_Changes.Core.Validation.Is_Hex_Object_Id
                      (Line (Line'First .. Pos - 1))
      then
         return;
      end if;
      Id_Last := Pos - 1;

      Field (Original, OK);
      if not OK or else Original = 0 then
         return;
      end if;
      Field (Final, OK);
      if not OK or else Final = 0 then
         return;
      end if;
      if Pos <= Line'Last then
         Field (Group, OK);
         if not OK or else Group = 0 or else Pos <= Line'Last then
            return;
         end if;
      end if;
      Valid := True;
   end Parse_Header;

end Git_Changes.Core.Blame;
