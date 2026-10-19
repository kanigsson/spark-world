with Command_Protocol;
with Stream_Types;
with Unicode_Text.UTF_8;

package body System_Records
  with SPARK_Mode
is
   use Ion.Builders;
   use type Word;
   function Record_Name (M : Mode) return String
   is (case M is
         when Environment_Text => "environment_variable_v1",
         when Environment_Raw  => "environment_variable_raw_v1",
         when Process_Basic    => "process_v1",
         when Process_Args     => "process_with_args_v1");
   procedure Unsigned
     (Data : String; Value : out Word; Status : out Status_Type)
   is
      Digit : Word;
   begin
      Value := 0;
      Status := Invalid_Data;
      if Data'Length = 0 then
         return;
      end if;
      for C of Data loop
         if C not in '0' .. '9' then
            return;
         end if;
         Digit := Word (Character'Pos (C) - Character'Pos ('0'));
         if Value > (Word'Last - Digit) / 10 then
            return;
         end if;
         Value := Value * 10 + Digit;
      end loop;
      Status := OK;
   end Unsigned;
   function Space (C : Character) return Boolean
   is (C in ' ' | Character'Val (9) | Character'Val (10) | Character'Val (13));
   procedure Parse_Stat
     (Data : String; Item : out Process_Info; Status : out Status_Type)
   is
      Opening, Closing, Pos, Last : Natural := 0;
      Found_Open, Found_Close     : Boolean := False;
      Value                       : Word;
   begin
      Item := (others => <>);
      Status := Invalid_Data;
      if Data'Length < 6 then
         return;
      end if;
      for J in 0 .. Data'Length - 1 loop
         if not Found_Open and Byte (Data, J) = Character'Pos ('(') then
            Opening := J;
            Found_Open := True;
         end if;
         if Byte (Data, J) = Character'Pos (')') then
            Closing := J;
            Found_Close := True;
         end if;
      end loop;
      if not Found_Open
        or else not Found_Close
        or else Opening = 0
        or else Closing <= Opening
        or else Data'Length - Closing < 4
      then
         return;
      end if;
      if Byte (Data, Opening - 1) /= Character'Pos (' ')
        or Byte (Data, Closing + 1) /= Character'Pos (' ')
        or Byte (Data, Closing + 3) /= Character'Pos (' ')
      then
         return;
      end if;
      Unsigned (Slice (Data, 0, Opening - 1), Item.PID, Status);
      if Status /= OK or Item.PID = 0 then
         Status := Invalid_Data;
         return;
      end if;
      Item.Name_First := Opening + 1;
      Item.Name_Length := Closing - Opening - 1;
      Item.State := Character'Val (Byte (Data, Closing + 2));
      if Item.State not in 'A' .. 'Z' | 'a' .. 'z' then
         Status := Invalid_Data;
         return;
      end if;
      Pos := Closing + 4;
      for Field in 4 .. 24 loop
         pragma
           Loop_Invariant (Pos <= Data'Length and Fits (Item, Data'Length));
         while Pos < Data'Length
           and then Space (Character'Val (Byte (Data, Pos)))
         loop
            pragma Loop_Invariant (Pos <= Data'Length);
            pragma Loop_Variant (Decreases => Data'Length - Pos);
            Pos := Pos + 1;
         end loop;
         Last := Pos;
         while Last < Data'Length
           and then not Space (Character'Val (Byte (Data, Last)))
         loop
            pragma Loop_Invariant (Last <= Data'Length and Pos <= Last);
            pragma Loop_Variant (Decreases => Data'Length - Last);
            Last := Last + 1;
         end loop;
         if Field in 4 | 14 | 15 | 20 | 22 | 23 | 24 then
            Unsigned (Slice (Data, Pos, Last - Pos), Value, Status);
         else
            if Pos < Last and then Byte (Data, Pos) = Character'Pos ('-') then
               Pos := Pos + 1;
            end if;
            Unsigned (Slice (Data, Pos, Last - Pos), Value, Status);
         end if;
         if Status /= OK then
            return;
         end if;
         case Field is
            when 4      =>
               Item.PPID := Value;

            when 14     =>
               Item.User_Ticks := Value;

            when 15     =>
               Item.System_Ticks := Value;

            when 20     =>
               Item.Threads := Value;

            when 22     =>
               Item.Start_Ticks := Value;

            when 23     =>
               Item.Virtual_Bytes := Value;

            when 24     =>
               Item.Resident_Pages := Value;

            when others =>
               null;
         end case;
         Pos := Last;
      end loop;
   end Parse_Stat;
   procedure Encode_Environment
     (Name, Value : String;
      Raw         : Boolean;
      Buffer      : in out String;
      P           : in out State;
      Status      : in out Status_Type) is
   begin
      if Status /= OK then
         return;
      end if;
      if not Raw
        and then (not Unicode_Text.UTF_8.Is_Valid_UTF_8 (Name)
                  or else not Unicode_Text.UTF_8.Is_Valid_UTF_8 (Value))
      then
         Status := Invalid_Data;
         return;
      end if;
      Open
        (Buffer,
         P,
         Struct_Kind,
         Status,
         Annotation_1 =>
           Record_Name (if Raw then Environment_Raw else Environment_Text));
      if Raw then
         Blob_Value (Buffer, P, Name, Status, "name");
         Blob_Value (Buffer, P, Value, Status, "value");
      else
         String_Value (Buffer, P, Name, Status, "name");
         String_Value (Buffer, P, Value, Status, "value");
      end if;
      Close (Buffer, P, Status);
   end Encode_Environment;
   procedure Encode_Process
     (Data                     : String;
      Item                     : Process_Info;
      Page_Size                : Word;
      UID_Known                : Boolean;
      UID                      : Word;
      Include_Args, Args_Known : Boolean;
      Args                     : String;
      Buffer                   : in out String;
      P                        : in out State;
      Status                   : in out Status_Type)
   is
      Pos, Last : Natural := 0;
   begin
      if Status /= OK then
         return;
      end if;
      if Page_Size = 0 or else Item.Resident_Pages > Word'Last / Page_Size then
         Status := Resource_Limit;
         return;
      end if;
      Open
        (Buffer,
         P,
         Struct_Kind,
         Status,
         Annotation_1 =>
           Record_Name (if Include_Args then Process_Args else Process_Basic));
      Unsigned_Value (Buffer, P, Item.PID, Status, "pid");
      Unsigned_Value (Buffer, P, Item.PPID, Status, "ppid");
      Blob_Value
        (Buffer,
         P,
         Slice (Data, Item.Name_First, Item.Name_Length),
         Status,
         "name_raw");
      if Unicode_Text.UTF_8.Is_Valid_UTF_8
           (Slice (Data, Item.Name_First, Item.Name_Length))
      then
         String_Value
           (Buffer,
            P,
            Slice (Data, Item.Name_First, Item.Name_Length),
            Status,
            "name");
      end if;
      Symbol_Value (Buffer, P, String'(1 => Item.State), Status, "state");
      if UID_Known then
         Unsigned_Value (Buffer, P, UID, Status, "uid");
      end if;
      Unsigned_Value (Buffer, P, Item.Threads, Status, "threads");
      Unsigned_Value (Buffer, P, Item.User_Ticks, Status, "user_ticks");
      Unsigned_Value (Buffer, P, Item.System_Ticks, Status, "system_ticks");
      Unsigned_Value (Buffer, P, Item.Start_Ticks, Status, "start_ticks");
      Unsigned_Value (Buffer, P, Item.Virtual_Bytes, Status, "virtual_bytes");
      Unsigned_Value
        (Buffer, P, Item.Resident_Pages, Status, "resident_pages");
      Unsigned_Value (Buffer, P, Page_Size, Status, "page_size");
      Unsigned_Value
        (Buffer, P, Item.Resident_Pages * Page_Size, Status, "resident_bytes");
      if Include_Args and Args_Known then
         Open (Buffer, P, List_Kind, Status, "args");
         for Step in 1 .. Max_Arguments loop
            pragma
              Loop_Invariant (Pos <= Args'Length and Valid (P, Buffer'Length));
            exit when Pos = Args'Length or Status /= OK;
            Last := Pos;
            while Last < Args'Length and then Byte (Args, Last) /= 0 loop
               pragma Loop_Invariant (Last <= Args'Length and Pos <= Last);
               pragma Loop_Variant (Decreases => Args'Length - Last);
               Last := Last + 1;
            end loop;
            Open (Buffer, P, Struct_Kind, Status);
            Blob_Value
              (Buffer, P, Slice (Args, Pos, Last - Pos), Status, "raw");
            if Unicode_Text.UTF_8.Is_Valid_UTF_8
                 (Slice (Args, Pos, Last - Pos))
            then
               String_Value
                 (Buffer, P, Slice (Args, Pos, Last - Pos), Status, "text");
            end if;
            Close (Buffer, P, Status);
            Pos := (if Last < Args'Length then Last + 1 else Last);
         end loop;
         if Pos < Args'Length and Status = OK then
            Status := Resource_Limit;
         end if;
         Close (Buffer, P, Status);
      end if;
      Close (Buffer, P, Status);
   end Encode_Process;

   type Field_Info is record
      Name     : Command_Protocol.Text;
      Kind     : Stream_Types.Type_Kind;
      Optional : Boolean := False;
   end record;
   type Field_Array is array (Positive range <>) of Field_Info;
   function Fields (M : Mode) return Field_Array is
      use Command_Protocol;
      use Stream_Types;
   begin
      if Is_Environment (M) then
         return
           [(T ("name"),
             (if M = Environment_Raw then Blob_Type else String_Type),
             False),
            (T ("value"),
             (if M = Environment_Raw then Blob_Type else String_Type),
             False)];
      else
         return
           [(T ("pid"), Int_Type, False),
            (T ("ppid"), Int_Type, False),
            (T ("name_raw"), Blob_Type, False),
            (T ("name"), String_Type, True),
            (T ("state"), Symbol_Type, False),
            (T ("uid"), Int_Type, True),
            (T ("threads"), Int_Type, False),
            (T ("user_ticks"), Int_Type, False),
            (T ("system_ticks"), Int_Type, False),
            (T ("start_ticks"), Int_Type, False),
            (T ("virtual_bytes"), Int_Type, False),
            (T ("resident_pages"), Int_Type, False),
            (T ("page_size"), Int_Type, False),
            (T ("resident_bytes"), Int_Type, False),
            (T ("args"), List_Type, True)];
      end if;
   end Fields;
   procedure Describe
     (M      : Mode;
      Buffer : in out String;
      P      : in out State;
      Status : in out Status_Type)
   is
      use Command_Protocol;
      use Stream_Types;
      A                   : Arena;
      S                   : Scheme;
      Value, Arg, Element : Type_ID := 0;
      Specs               : constant Field_Array := Fields (M);
      function Type_Name (K : Type_Kind) return String
      is (case K is
            when Int_Type    => "int",
            when Blob_Type   => "blob",
            when String_Type => "string",
            when List_Type   => "process_args_list_v1",
            when others      => "symbol");
   begin
      New_Type (A, Record_Type, S.Output, Status);
      if M = Process_Args then
         New_Type (A, Record_Type, Arg, Status);
         New_Type (A, Blob_Type, Value, Status);
         Add_Field (A, Arg, "raw", Value, Status);
         New_Type (A, String_Type, Value, Status);
         Add_Field (A, Arg, "text", Value, Status, Optional);
         New_Type (A, List_Type, Element, Status, Child => Arg);
      end if;
      for F of Specs loop
         exit when Status /= OK;
         if F.Kind /= List_Type or M = Process_Args then
            if F.Kind = List_Type then
               Value := Element;
            else
               New_Type (A, F.Kind, Value, Status);
            end if;
            Add_Field
              (A,
               S.Output,
               Image (F.Name),
               Value,
               Status,
               (if F.Optional then Optional else Required));
         end if;
      end loop;
      Begin_Typed_Contract
        (Command_Name (M), False, False, True, A, S, Buffer, P, Status);
      if M = Process_Args then
         Begin_Type ("process_arg_v1", "struct", Buffer, P, Status);
         Begin_Fields (Buffer, P, Status);
         Field ("raw", "blob", Buffer, P, Status);
         Field ("text", "string", Buffer, P, Status, Optional => True);
         Close (Buffer, P, Status);
         Close (Buffer, P, Status);
         Begin_Type ("process_args_list_v1", "list", Buffer, P, Status);
         Symbol_Value (Buffer, P, "process_arg_v1", Status, "element");
         Close (Buffer, P, Status);
      end if;
      Begin_Type
        (Record_Name (M),
         "struct",
         Buffer,
         P,
         Status,
         Annotation => Record_Name (M));
      Begin_Fields (Buffer, P, Status);
      for F of Specs loop
         pragma Loop_Invariant (Valid (P, Buffer'Length));
         if F.Kind /= List_Type or M = Process_Args then
            Field
              (Image (F.Name),
               Type_Name (F.Kind),
               Buffer,
               P,
               Status,
               Optional    => F.Optional,
               Nonnegative => F.Kind = Int_Type);
         end if;
      end loop;
      Close (Buffer, P, Status);
      Close (Buffer, P, Status);
      Stream_Type ("output", Record_Name (M), Buffer, P, Status);
      End_Contract (Buffer, P, Status);
   end Describe;
end System_Records;
