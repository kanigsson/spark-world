with Ion.Numbers;

package body Ion.Reader
  with SPARK_Mode
is
   use type Binary.Event_Kind;
   function Named
     (T : Symbols.Table; SID : Symbol_ID; Name : String) return Boolean
   is (Symbols.Exists (T, SID)
       and then Symbols.Known (T, SID)
       and then Symbols.Text (T, SID) = Name)
   with Pre => Symbols.Valid (T);

   procedure Check_Symbols
     (Data   : String;
      E      : Binary.Event;
      T      : Symbols.Table;
      Status : out Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       Symbols.Valid (T)
       and then E.First <= Data'Length
       and then E.Length <= Data'Length - E.First
   is
      SID : Natural;
   begin
      Status := OK;
      if E.Event_Type in Binary.Version | Binary.Container_End then
         return;
      end if;
      if E.Has_Field and not Symbols.Exists (T, E.Field) then
         Status := Invalid_Data;
         return;
      end if;
      for J in 1 .. E.Annotation_Count loop
         if not Symbols.Exists (T, E.Annotations (J)) then
            Status := Invalid_Data;
            return;
         end if;
      end loop;
      if E.Value_Kind = Symbol_Kind and not E.Is_Null then
         Numbers.UInt (Slice (Data, E.First, E.Length), SID, Status);
         if Status = OK and then not Symbols.Exists (T, SID) then
            Status := Invalid_Data;
         end if;
      end if;
   end Check_Symbols;

   procedure Import_Table
     (Data : String; P : in out State; Status : out Status_Type)
   with
     Always_Terminates,
     Pre  =>
       Data'Last < Positive'Last
       and then Valid (P, Data'Length)
       and then P.Position.Depth = 3,
     Post =>
       Valid (P, Data'Length) and then P.Position.Pos >= P.Position.Pos'Old
   is
      E           : Binary.Event;
      Named_Table : Boolean := False;
      Empty_Table : Boolean := False;
      N           : Natural;
   begin
      loop
         pragma Loop_Invariant (Valid (P, Data'Length));
         pragma Loop_Invariant (P.Position.Pos >= P.Position.Pos'Loop_Entry);
         pragma
           Loop_Variant
             (Decreases => Data'Length - P.Position.Pos,
              Decreases => P.Position.Depth);
         Binary.Next (Data, P.Position, E, Status);
         if Status /= OK then
            return;
         end if;
         Check_Symbols (Data, E, P.Symbol_Table, Status);
         if Status /= OK then
            return;
         end if;
         exit when E.Event_Type = Binary.Container_End and E.Depth = 2;
         if E.Depth = 3 and E.Event_Type /= Binary.Container_End then
            if Named (P.Symbol_Table, E.Field, "name")
              and E.Value_Kind = String_Kind
              and not E.Is_Null
            then
               Named_Table :=
                 E.Length > 0 and Slice (Data, E.First, E.Length) /= "$ion";
            elsif Named (P.Symbol_Table, E.Field, "max_id")
              and E.Value_Kind = Int_Kind
              and not E.Is_Null
              and not E.Negative
            then
               Numbers.UInt (Slice (Data, E.First, E.Length), N, Status);
               if Status /= OK then
                  return;
               end if;
               Empty_Table := N = 0;
            end if;
         end if;
      end loop;
      if Named_Table and not Empty_Table then
         Status := Missing_Symbol_Table;
      end if;
   end Import_Table;

   procedure Local_Table
     (Data    : String;
      P       : in out State;
      Is_Null : Boolean;
      Status  : out Status_Type)
   with
     Always_Terminates,
     Pre  =>
       Data'Last < Positive'Last
       and then Valid (P, Data'Length)
       and then (if Is_Null
                 then P.Position.Depth = 0
                 else P.Position.Depth = 1),
     Post =>
       Valid (P, Data'Length) and then P.Position.Pos >= P.Position.Pos'Old
   is
      Pending                    : Symbols.Table;
      E                          : Binary.Event;
      Append_Mode                : Boolean := False;
      Symbols_Seen, Imports_Seen : Boolean := False;
      In_Symbols, In_Imports     : Boolean := False;
      N                          : Natural;
   begin
      Status := OK;
      if not Is_Null then
         loop
            pragma Loop_Invariant (Valid (P, Data'Length));
            pragma Loop_Invariant (Symbols.Valid (Pending));
            pragma
              Loop_Invariant (P.Position.Pos >= P.Position.Pos'Loop_Entry);
            pragma
              Loop_Variant
                (Decreases => Data'Length - P.Position.Pos,
                 Decreases => P.Position.Depth);
            Binary.Next (Data, P.Position, E, Status);
            if Status /= OK then
               return;
            end if;
            Check_Symbols (Data, E, P.Symbol_Table, Status);
            if Status /= OK then
               return;
            end if;
            exit when E.Event_Type = Binary.Container_End and E.Depth = 0;
            if E.Depth = 1 and E.Event_Type /= Binary.Container_End then
               In_Symbols := False;
               In_Imports := False;
               if Named (P.Symbol_Table, E.Field, "symbols") then
                  if Symbols_Seen then
                     Status := Invalid_Data;
                     return;
                  end if;
                  Symbols_Seen := True;
                  In_Symbols :=
                    E.Event_Type = Binary.Container_Start
                    and E.Value_Kind = List_Kind;
               elsif Named (P.Symbol_Table, E.Field, "imports") then
                  if Imports_Seen then
                     Status := Invalid_Data;
                     return;
                  end if;
                  Imports_Seen := True;
                  In_Imports :=
                    E.Event_Type = Binary.Container_Start
                    and E.Value_Kind = List_Kind;
                  if E.Value_Kind = Symbol_Kind and not E.Is_Null then
                     Numbers.UInt (Slice (Data, E.First, E.Length), N, Status);
                     if Status /= OK then
                        return;
                     end if;
                     Append_Mode :=
                       Named (P.Symbol_Table, N, "$ion_symbol_table");
                  end if;
               end if;
            elsif E.Depth = 2 and E.Event_Type /= Binary.Container_End then
               if In_Symbols then
                  Symbols.Add
                    (Pending,
                     Slice (Data, E.First, E.Length),
                     E.Value_Kind = String_Kind and not E.Is_Null,
                     Status);
                  if Status /= OK then
                     return;
                  end if;
               elsif In_Imports
                 and E.Event_Type = Binary.Container_Start
                 and E.Value_Kind = Struct_Kind
               then
                  Import_Table (Data, P, Status);
                  if Status /= OK then
                     return;
                  end if;
               end if;
            end if;
         end loop;
      end if;
      if not Append_Mode then
         Symbols.Reset (P.Symbol_Table);
      end if;
      for J in 1 .. Pending.Count loop
         pragma Loop_Invariant (Symbols.Valid (P.Symbol_Table));
         Symbols.Add
           (P.Symbol_Table,
            Symbols.Text (Pending, J + 9),
            Symbols.Known (Pending, J + 9),
            Status);
      end loop;
   end Local_Table;

   procedure Next
     (Data   : String;
      P      : in out State;
      Item   : out Binary.Event;
      Status : out Status_Type)
   is
      SID : Natural;
   begin
      loop
         pragma Loop_Invariant (Valid (P, Data'Length));
         pragma
           Loop_Variant
             (Decreases => Data'Length - P.Position.Pos,
              Decreases => P.Position.Depth);
         Binary.Next (Data, P.Position, Item, Status);
         exit when Status /= OK;
         Check_Symbols (Data, Item, P.Symbol_Table, Status);
         exit when Status /= OK;
         if Item.Event_Type = Binary.Version then
            Symbols.Reset (P.Symbol_Table);
         elsif Item.Event_Type /= Binary.Container_End
           and then Item.Depth = 0
           and then Item.Value_Kind = Struct_Kind
           and then Item.Annotation_Count > 0
           and then Named
                      (P.Symbol_Table,
                       Item.Annotations (1),
                       "$ion_symbol_table")
         then
            Local_Table (Data, P, Item.Is_Null, Status);
            exit when Status /= OK;
         else
            if Item.Event_Type /= Binary.Container_End then
               if Item.Value_Kind = Symbol_Kind and not Item.Is_Null then
                  Numbers.UInt
                    (Slice (Data, Item.First, Item.Length), SID, Status);
                  exit when Status /= OK;
                  if not Symbols.Exists (P.Symbol_Table, SID) then
                     Status := Invalid_Data;
                     exit;
                  end if;
                  if Item.Depth = 0
                    and then Item.Annotation_Count = 0
                    and then Named (P.Symbol_Table, SID, "$ion_1_0")
                  then
                     null;
                  else
                     return;
                  end if;
               else
                  return;
               end if;
            else
               return;
            end if;
         end if;
      end loop;
   end Next;
   procedure Refill (P : in out State) is
      Seen : constant Boolean := P.Position.Version_Seen;
   begin
      P.Position := (Version_Seen => Seen, others => <>);
   end Refill;
end Ion.Reader;
