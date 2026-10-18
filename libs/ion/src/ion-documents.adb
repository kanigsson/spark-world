with Ion.Numbers;

package body Ion.Documents
  with SPARK_Mode
is
   use type Binary.Event_Kind;
   use type Word;
   function Field
     (D : Document; Table : Symbols.Table; Parent : Node_ID; Name : String)
      return Node_ID
   is
      Current : Node_ID;
      SID     : Symbol_ID;
   begin
      if Parent = 0 or Parent > D.Count then
         return 0;
      end if;
      Current := D.Nodes (Parent).First_Child;
      for Step in 1 .. Max_Nodes loop
         exit when Current = 0;
         SID := D.Nodes (Current).Value.Field;
         if D.Nodes (Current).Value.Has_Field
           and then Symbols.Exists (Table, SID)
           and then Symbols.Known (Table, SID)
           and then Symbols.Text (Table, SID) = Name
         then
            return Current;
         end if;
         Current := D.Nodes (Current).Next_Sibling;
      end loop;
      return 0;
   end Field;
   procedure Read
     (Data          : String;
      Table         : Symbols.Table;
      D             : out Document;
      Status        : out Status_Type;
      Unique_Fields : Boolean := False)
   is
      type Stack_Array is array (1 .. Max_Depth) of Node_ID;
      type Last_Array is array (1 .. Max_Nodes) of Node_ID;
      Stack            : Stack_Array := [others => 0];
      Last             : Last_Array := [others => 0];
      Cursor           : Binary.Cursor := (Version_Seen => True, others => <>);
      E                : Binary.Event;
      Parent, Previous : Node_ID;
      SID              : Natural;
   begin
      D := (others => <>);
      loop
         pragma Loop_Invariant (Binary.Valid (Cursor, Data'Length));
         pragma Loop_Invariant (Valid (D, Data'Length));
         pragma
           Loop_Variant
             (Decreases => Data'Length - Cursor.Pos,
              Decreases => Cursor.Depth);
         Binary.Next (Data, Cursor, E, Status);
         exit when Status /= OK;
         if E.Event_Type = Binary.Version then
            Status := Invalid_Data;
            return;
         elsif E.Event_Type = Binary.Container_End then
            null;
         else
            if D.Count = Max_Nodes then
               Status := Resource_Limit;
               return;
            end if;
            Parent := (if E.Depth = 0 then 0 else Stack (E.Depth));
            if E.Depth = 0 and D.Count /= 0 then
               Status := Invalid_Data;
               return;
            end if;
            if E.Has_Field
              and then (not Symbols.Exists (Table, E.Field)
                        or else (Unique_Fields
                                 and then not Symbols.Known (Table, E.Field)))
            then
               D.Error := Unknown_Field;
               D.Error_Field := E.Field;
               D.Error_Offset := E.First;
               Status := Invalid_Data;
               return;
            end if;
            for J in 1 .. E.Annotation_Count loop
               if not Symbols.Exists (Table, E.Annotations (J)) then
                  Status := Invalid_Data;
                  return;
               end if;
            end loop;
            if E.Value_Kind = Symbol_Kind and not E.Is_Null then
               Numbers.UInt (Slice (Data, E.First, E.Length), SID, Status);
               if Status /= OK then
                  return;
               end if;
               if not Symbols.Exists (Table, SID) then
                  Status := Invalid_Data;
                  return;
               end if;
            end if;
            if Parent /= 0 and E.Has_Field and Unique_Fields then
               Previous :=
                 Field (D, Table, Parent, Symbols.Text (Table, E.Field));
               if Previous /= 0 then
                  D.Error := Duplicate_Field;
                  D.Error_Field := E.Field;
                  D.Error_Offset := E.First;
                  Status := Invalid_Data;
                  return;
               end if;
            end if;
            D.Count := D.Count + 1;
            D.Nodes (D.Count) := (E, Parent, 0, 0);
            if Parent /= 0 then
               if Last (Parent) = 0 then
                  D.Nodes (Parent).First_Child := D.Count;
               else
                  D.Nodes (Last (Parent)).Next_Sibling := D.Count;
               end if;
               Last (Parent) := D.Count;
            end if;
            if E.Event_Type = Binary.Container_Start then
               if E.Depth = Max_Depth then
                  Status := Resource_Limit;
                  return;
               end if;
               Stack (E.Depth + 1) := D.Count;
            end if;
         end if;
      end loop;
      if Status = End_Stream then
         Status := (if D.Count = 0 then Invalid_Data else OK);
      end if;
   end Read;
   procedure Copy_Value
     (Data   : String;
      D      : Document;
      Root   : Node_ID;
      Table  : Symbols.Table;
      Buffer : in out String;
      P      : in out Builders.State;
      Status : in out Status_Type;
      Field  : String := "")
   is
      type Symbol_Map is array (1 .. Max_Symbols + 9) of Symbol_ID;
      M                  : Symbol_Map := [others => 0];
      Current            : Node_ID := Root;
      E                  : Binary.Event;
      SID, New_SID       : Natural;
      Raw                : String (1 .. 8) := [others => Character'Val (0)];
      First              : Natural range 0 .. 8;
      Magnitude          : Word;
      Finished, Advanced : Boolean;
      function Name (ID : Node_ID) return String
      is (if ID = Root
          then Field
          elsif ID /= 0
            and then D.Nodes (ID).Value.Has_Field
            and then Symbols.Exists (Table, D.Nodes (ID).Value.Field)
            and then Symbols.Known (Table, D.Nodes (ID).Value.Field)
          then Symbols.Text (Table, D.Nodes (ID).Value.Field)
          else "")
      with Pre => Symbols.Valid (Table);
   begin
      if Status /= OK then
         return;
      end if;
      if Root = 0 or Root > D.Count then
         Status := Invalid_Data;
         return;
      end if;
      for ID in 1 .. 9 + Table.Count loop
         pragma Loop_Invariant (Builders.Valid (P, Buffer'Length));
         if Symbols.Known (Table, ID) then
            Symbols.Intern
              (P.Table, Symbols.Text (Table, ID), New_SID, Status);
         else
            Symbols.Add (P.Table, "", False, Status);
            New_SID := 9 + P.Table.Count;
         end if;
         M (ID) := New_SID;
      end loop;
      for Step in 1 .. Max_Nodes * 2 loop
         pragma Loop_Invariant (Builders.Valid (P, Buffer'Length));
         exit when Status /= OK;
         if Current = 0 or Current > D.Count then
            Status := Invalid_Data;
            return;
         end if;
         E := D.Nodes (Current).Value;
         if Current /= Root
           and then E.Has_Field
           and then (not Symbols.Exists (Table, E.Field)
                     or else not Symbols.Known (Table, E.Field))
         then
            Status := Missing_Symbol_Table;
            return;
         end if;
         for J in 1 .. E.Annotation_Count loop
            if E.Annotations (J) = 0 then
               null;
            elsif Symbols.Exists (Table, E.Annotations (J))
              and then E.Annotations (J) <= M'Last
            then
               E.Annotations (J) := M (E.Annotations (J));
            else
               Status := Invalid_Data;
               return;
            end if;
         end loop;
         if E.Event_Type = Binary.Container_Start then
            Builders.Open_Event (Buffer, P, E, Status, Name (Current));
            if D.Nodes (Current).First_Child /= 0 then
               Current := D.Nodes (Current).First_Child;
            else
               Builders.Close (Buffer, P, Status);
            end if;
            if D.Nodes (Current).Parent /= 0
              and then Current /= Root
              and then E.Depth < D.Nodes (Current).Value.Depth
            then
               --  Entered a child; process it in the next iteration.
               goto Continue_Copy;
            end if;
         elsif E.Value_Kind = Symbol_Kind and not E.Is_Null then
            Numbers.UInt (Slice (Data, E.First, E.Length), SID, Status);
            if Status /= OK then
               return;
            end if;
            if not Symbols.Exists (Table, SID) or SID > M'Last then
               Status := Invalid_Data;
               return;
            end if;
            Magnitude := Word (if SID = 0 then 0 else M (SID));
            First := Raw'Length;
            while Magnitude > 0 loop
               pragma Loop_Variant (Decreases => Magnitude);
               pragma
                 Loop_Invariant
                   (First <= Raw'Length and Builders.Valid (P, Buffer'Length));
               if First = 0 then
                  Status := Resource_Limit;
                  return;
               end if;
               Raw (First) := Character'Val (Magnitude mod 256);
               Magnitude := Magnitude / 256;
               First := First - 1;
            end loop;
            E.First := First;
            E.Length := Raw'Length - First;
            Builders.Event_Value (Raw, E, Buffer, P, Status, Name (Current));
         else
            Builders.Event_Value (Data, E, Buffer, P, Status, Name (Current));
         end if;
         Finished := False;
         Advanced := False;
         for Up in 1 .. Max_Depth + 1 loop
            pragma Loop_Invariant (Builders.Valid (P, Buffer'Length));
            if Current = Root then
               Finished := True;
               exit;
            end if;
            if Current = 0 then
               Status := Invalid_Data;
               return;
            end if;
            if D.Nodes (Current).Next_Sibling /= 0 then
               Current := D.Nodes (Current).Next_Sibling;
               Advanced := True;
               exit;
            end if;
            Current := D.Nodes (Current).Parent;
            Builders.Close (Buffer, P, Status);
         end loop;
         if Finished then
            return;
         end if;
         if not Advanced then
            Status := Resource_Limit;
            return;
         end if;
         <<Continue_Copy>>
         null;
      end loop;
      if Status = OK then
         Status := Resource_Limit;
      end if;
   end Copy_Value;
end Ion.Documents;
