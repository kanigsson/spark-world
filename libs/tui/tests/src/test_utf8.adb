with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Tui.UTF8;
with Tui.Input;
with Test_Checks; use Test_Checks;

procedure Test_UTF8 is
   procedure Compare (P : Natural) is
      G         : constant Wide_Wide_Character := Wide_Wide_Character'Val (P);
      N         : constant Natural :=
        (if P > 16#10_FFFF# or else P in 16#D800# .. 16#DFFF#
         then 16#FFFD#
         else P);
      Encoded   : constant String := Tui.UTF8.Encode (G);
      Reference : constant String :=
        (if N = 16#FFFE#
         then
           Character'Val (16#EF#)
           & Character'Val (16#BF#)
           & Character'Val (16#BE#)
         elsif N = 16#FFFF#
         then
           Character'Val (16#EF#)
           & Character'Val (16#BF#)
           & Character'Val (16#BF#)
         else
           Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode
             ((1 => Wide_Wide_Character'Val (N))));
      --  Ada's standard codec rejects the two BMP noncharacters as BOM
      --  conflicts. RFC 3629 permits their scalar encodings, checked above.
      Code      : Tui.Code_Point;
      Len       : Positive;
      Decoder   : Tui.Input.Decoder;
      Event     : Tui.Input.Key_Event;
      Available : Boolean;
      use type Tui.Input.Key_Kind;
   begin
      Check (Encoded = Reference, "independent runtime encoder");
      Tui.UTF8.Decode
        (Tui.UTF8.String_Byte (Encoded, 1),
         Tui.UTF8.String_Byte (Encoded, 2),
         Tui.UTF8.String_Byte (Encoded, 3),
         Tui.UTF8.String_Byte (Encoded, 4),
         Encoded'Length,
         Code,
         Len);
      Check
        (Code = N and then Len = Encoded'Length, "strict decode roundtrip");
      for I in Reference'Range loop
         Tui.Input.Feed
           (Decoder,
            Tui.Byte (Character'Pos (Reference (I))),
            Event,
            Available);
         if I < Reference'Last then
            Check (not Available, "partial multibyte key");
         elsif N >= 128 then
            Check
              (Available
               and then Event.Kind = Tui.Input.Char
               and then Event.Code = N
               and then not Tui.Input.Is_Pending (Decoder),
               "independent runtime scalar reaches keyboard event");
         end if;
      end loop;
   end Compare;
begin
   Start ("test_utf8");
   for P in 0 .. 16#10_FFFF# loop
      Compare (P);
   end loop;
   Compare (16#11_0000#);
   Compare (16#7FFF_FFFF#);
   Report;
end Test_UTF8;
