with Ion.Binary;
with Ion.Numbers;

package body Stream_Types.Wire
  with SPARK_Mode
is
   use Ion;
   use Ion.Builders;
   use Ion.Documents;
   function Kind_Name (K : Type_Kind) return String
   is (case K is
         when Any_Type       => "any",
         when Null_Type      => "null",
         when Bool_Type      => "bool",
         when Int_Type       => "int",
         when Float_Type     => "float",
         when Decimal_Type   => "decimal",
         when Timestamp_Type => "timestamp",
         when Symbol_Type    => "symbol",
         when String_Type    => "string",
         when Clob_Type      => "clob",
         when Blob_Type      => "blob",
         when Sexp_Type      => "sexp",
         when Variable_Type  => "type_var",
         when Row_Variable   => "row_var",
         when Record_Type    => "record",
         when List_Type      => "list",
         when Nullable_Type  => "nullable",
         when Named_Type     => "ref");
   procedure Type_Value
     (A      : Arena;
      Value  : Type_ID;
      Depth  : Natural;
      Buffer : in out String;
      P      : in out State;
      Status : in out Status_Type;
      Field  : String := "")
   with
     Global             => null,
     Always_Terminates,
     Pre                =>
       Buffer'Last < Positive'Last and then Valid (P, Buffer'Length),
     Post               => Valid (P, Buffer'Length),
     Subprogram_Variant => (Decreases => Depth)
   is
      ID : constant Type_ID := Resolve (A, Value);
      F  : Field_ID;
      Pr : Presence_ID;
   begin
      if Status /= OK then
         return;
      end if;
      if Depth = 0 then
         Status := Resource_Limit;
         return;
      end if;
      if ID = 0 then
         Status := Invalid_Data;
         return;
      end if;
      case A.Nodes (ID).Kind is
         when Any_Type .. Sexp_Type                     =>
            Symbol_Value
              (Buffer, P, Kind_Name (A.Nodes (ID).Kind), Status, Field);

         when Variable_Type | Row_Variable | Named_Type =>
            Open
              (Buffer,
               P,
               Struct_Kind,
               Status,
               Field,
               Kind_Name (A.Nodes (ID).Kind));
            Unsigned_Value (Buffer, P, Word (ID), Status, "id");
            Close (Buffer, P, Status);

         when List_Type | Nullable_Type                 =>
            Open
              (Buffer,
               P,
               Struct_Kind,
               Status,
               Field,
               Kind_Name (A.Nodes (ID).Kind));
            Type_Value
              (A, A.Nodes (ID).Child, Depth - 1, Buffer, P, Status, "element");
            Close (Buffer, P, Status);

         when Record_Type                               =>
            Open (Buffer, P, Struct_Kind, Status, Field, "record");
            Open (Buffer, P, List_Kind, Status, "fields");
            F := A.Nodes (ID).First;
            for Step in 1 .. Max_Fields loop
               pragma Loop_Invariant (Valid (P, Buffer'Length));
               exit when F = 0 or Status /= OK;
               Open (Buffer, P, Struct_Kind, Status);
               String_Value
                 (Buffer, P, Image (A.Fields (F).Name), Status, "name");
               Type_Value
                 (A,
                  A.Fields (F).Value,
                  Depth - 1,
                  Buffer,
                  P,
                  Status,
                  "value");
               Pr := Presence (A, A.Fields (F).Presence);
               if A.Presences (Pr).Kind = Presence_Variable then
                  Open
                    (Buffer,
                     P,
                     Struct_Kind,
                     Status,
                     "presence",
                     "presence_var");
                  Unsigned_Value (Buffer, P, Word (Pr), Status, "id");
                  Close (Buffer, P, Status);
               else
                  Symbol_Value
                    (Buffer,
                     P,
                     (case A.Presences (Pr).Kind is
                        when Required_Field => "required",
                        when Optional_Field => "optional",
                        when others         => "absent"),
                     Status,
                     "presence");
               end if;
               Close (Buffer, P, Status);
               F := A.Fields (F).Next;
            end loop;
            if F /= 0 and Status = OK then
               Status := Resource_Limit;
            end if;
            Close (Buffer, P, Status);
            if A.Nodes (ID).Tail = 0 then
               Symbol_Value (Buffer, P, "closed", Status, "rest");
            else
               Type_Value
                 (A, A.Nodes (ID).Tail, Depth - 1, Buffer, P, Status, "rest");
            end if;
            Close (Buffer, P, Status);
      end case;
   end Type_Value;
   procedure Encode
     (A      : Arena;
      S      : Scheme;
      Buffer : in out String;
      P      : in out State;
      Status : in out Status_Type;
      Field  : String := "scheme") is
   begin
      Open (Buffer, P, Struct_Kind, Status, Field, "type_scheme_v1");
      Open (Buffer, P, List_Kind, Status, "forall");
      for ID in 1 .. A.Count loop
         pragma Loop_Invariant (Valid (P, Buffer'Length));
         if A.Nodes (ID).Kind in Variable_Type | Row_Variable
           and A.Nodes (ID).Link = 0
         then
            Open (Buffer, P, Struct_Kind, Status);
            Unsigned_Value (Buffer, P, Word (ID), Status, "id");
            Symbol_Value
              (Buffer,
               P,
               (if A.Nodes (ID).Kind = Row_Variable then "row" else "type"),
               Status,
               "kind");
            if A.Nodes (ID).Kind = Variable_Type then
               Open (Buffer, P, List_Kind, Status, "allows");
               for K in Type_Kind loop
                  pragma Loop_Invariant (Valid (P, Buffer'Length));
                  if A.Nodes (ID).Allowed (K) then
                     Symbol_Value (Buffer, P, Kind_Name (K), Status);
                  end if;
               end loop;
               Close (Buffer, P, Status);
            end if;
            if A.Nodes (ID).Kind = Row_Variable then
               Open (Buffer, P, List_Kind, Status, "lacks");
               for J in 1 .. A.Constraint_Count loop
                  pragma Loop_Invariant (Valid (P, Buffer'Length));
                  if A.Constraints (J).Row = ID then
                     String_Value
                       (Buffer, P, Image (A.Constraints (J).Name), Status);
                  end if;
               end loop;
               Close (Buffer, P, Status);
            end if;
            Close (Buffer, P, Status);
         end if;
      end loop;
      for ID in 4 .. A.Presence_Count loop
         pragma Loop_Invariant (Valid (P, Buffer'Length));
         if A.Presences (ID).Link = 0
           and A.Presences (ID).Kind = Presence_Variable
         then
            Open (Buffer, P, Struct_Kind, Status);
            Unsigned_Value (Buffer, P, Word (ID), Status, "id");
            Symbol_Value (Buffer, P, "presence", Status, "kind");
            Close (Buffer, P, Status);
         end if;
      end loop;
      Close (Buffer, P, Status);
      Open (Buffer, P, List_Kind, Status, "aliases");
      for ID in 1 .. A.Count loop
         pragma Loop_Invariant (Valid (P, Buffer'Length));
         if A.Nodes (ID).Kind = Named_Type then
            Open (Buffer, P, Struct_Kind, Status);
            Unsigned_Value (Buffer, P, Word (ID), Status, "id");
            String_Value
              (Buffer, P, Image (A.Nodes (ID).Name), Status, "name");
            Type_Value
              (A,
               A.Nodes (ID).Child,
               Max_Type_Depth,
               Buffer,
               P,
               Status,
               "body");
            Close (Buffer, P, Status);
         end if;
      end loop;
      Close (Buffer, P, Status);
      for Input in Boolean loop
         pragma Loop_Invariant (Valid (P, Buffer'Length));
         if (if Input then S.Input else S.Output) = 0 then
            Symbol_Value
              (Buffer,
               P,
               (if Input then "unused" else "text_utf8"),
               Status,
               (if Input then "stdin" else "stdout"));
         else
            Open
              (Buffer,
               P,
               Struct_Kind,
               Status,
               (if Input then "stdin" else "stdout"),
               "stream");
            Type_Value
              (A,
               (if Input then S.Input else S.Output),
               Max_Type_Depth,
               Buffer,
               P,
               Status,
               "element");
            Close (Buffer, P, Status);
         end if;
      end loop;
      Close (Buffer, P, Status);
   end Encode;

   function Text_At
     (Data : String; D : Document; Table : Symbols.Table; N : Node_ID)
      return String
   with Pre => Documents.Valid (D, Data'Length) and then Symbols.Valid (Table)
   is
      E   : Binary.Event;
      SID : Natural;
      St  : Status_Type;
   begin
      if N = 0 or N > D.Count then
         return "";
      end if;
      E := D.Nodes (N).Value;
      if E.Is_Null then
         return "";
      end if;
      if E.Value_Kind = String_Kind then
         return Slice (Data, E.First, E.Length);
      elsif E.Value_Kind = Symbol_Kind then
         Numbers.UInt (Slice (Data, E.First, E.Length), SID, St);
         if St = OK
           and then Symbols.Exists (Table, SID)
           and then Symbols.Known (Table, SID)
         then
            return Symbols.Text (Table, SID);
         end if;
      end if;
      return "";
   end Text_At;
   function Annotated
     (D : Document; Table : Symbols.Table; N : Node_ID; Name : String)
      return Boolean
   with Pre => Symbols.Valid (Table)
   is
   begin
      return
        N /= 0
        and then N <= D.Count
        and then D.Nodes (N).Value.Value_Kind = Struct_Kind
        and then not D.Nodes (N).Value.Is_Null
        and then D.Nodes (N).Value.Annotation_Count = 1
        and then Symbols.Exists (Table, D.Nodes (N).Value.Annotations (1))
        and then Symbols.Known (Table, D.Nodes (N).Value.Annotations (1))
        and then Symbols.Text (Table, D.Nodes (N).Value.Annotations (1))
                 = Name;
   end Annotated;
   procedure Decode
     (Data   : String;
      D      : Document;
      Table  : Symbols.Table;
      Root   : Node_ID;
      A      : in out Arena;
      S      : out Scheme;
      Status : in out Status_Type)
   is
      type Type_Map is array (1 .. Max_Types) of Type_ID;
      type Presence_Map is
        array (1 .. Max_Presences) of Natural range 0 .. Max_Presences;
      TM                                       : Type_Map := [others => 0];
      PM                                       : Presence_Map := [others => 0];
      Forall_Node, Aliases, Item, V, Body_Node : Node_ID;
      Num                                      : Natural;
      ID                                       : Type_ID;
      Pr                                       : Presence_ID;
      Allowed                                  : Type_Set;
      Found_Kind                               : Boolean;
      function F (N : Node_ID; Name : String) return Node_ID
      is (Documents.Field (D, Table, N, Name))
      with Pre => Symbols.Valid (Table);
      function Text (N : Node_ID) return String
      is (Text_At (Data, D, Table, N))
      with
        Pre => Documents.Valid (D, Data'Length) and then Symbols.Valid (Table);
      function Child (N : Node_ID) return Node_ID
      is (if N = 0 or N > D.Count then 0 else D.Nodes (N).First_Child);
      function Next (N : Node_ID) return Node_ID
      is (if N = 0 or N > D.Count then 0 else D.Nodes (N).Next_Sibling);
      function Is_List (N : Node_ID) return Boolean
      is (N /= 0
          and then N <= D.Count
          and then D.Nodes (N).Value.Value_Kind = List_Kind
          and then not D.Nodes (N).Value.Is_Null
          and then D.Nodes (N).Value.Annotation_Count = 0);
      function Scalar (N : Node_ID; K : Kind) return Boolean
      is (N /= 0
          and then N <= D.Count
          and then D.Nodes (N).Value.Value_Kind = K
          and then not D.Nodes (N).Value.Is_Null
          and then D.Nodes (N).Value.Annotation_Count = 0);
      type Name_Array is array (Positive range <>) of Label;
      function Fields_Only (N : Node_ID; Names : Name_Array) return Boolean
      with Pre => Symbols.Valid (Table)
      is
         C     : Node_ID := Child (N);
         Found : Boolean;
      begin
         if N = 0
           or else N > D.Count
           or else D.Nodes (N).Value.Value_Kind /= Struct_Kind
           or else D.Nodes (N).Value.Is_Null
         then
            return False;
         end if;
         for Step in 1 .. Max_Nodes loop
            exit when C = 0;
            if not D.Nodes (C).Value.Has_Field
              or else not Symbols.Exists (Table, D.Nodes (C).Value.Field)
              or else not Symbols.Known (Table, D.Nodes (C).Value.Field)
            then
               return False;
            end if;
            Found := False;
            for Name of Names loop
               if Symbols.Text (Table, D.Nodes (C).Value.Field) = Image (Name)
               then
                  Found := True;
               end if;
            end loop;
            if not Found then
               return False;
            end if;
            C := Next (C);
         end loop;
         return C = 0;
      end Fields_Only;
      procedure Number (N : Node_ID; Result : out Natural)
      with Pre => Documents.Valid (D, Data'Length)
      is
         St : Status_Type;
      begin
         Result := 0;
         if Status /= OK then
            return;
         end if;
         if N = 0
           or else N > D.Count
           or else D.Nodes (N).Value.Value_Kind /= Int_Kind
           or else D.Nodes (N).Value.Is_Null
           or else D.Nodes (N).Value.Negative
           or else D.Nodes (N).Value.Annotation_Count /= 0
         then
            Fail (A, "invalid scheme ID", Status);
            return;
         end if;
         Numbers.UInt
           (Slice (Data, D.Nodes (N).Value.First, D.Nodes (N).Value.Length),
            Result,
            St);
         if St /= OK then
            Fail (A, "invalid scheme ID", Status);
         end if;
      end Number;
      procedure Decode_Type
        (N           : Node_ID;
         Depth       : Natural;
         Result      : out Type_ID;
         Row_Context : Boolean := False)
      with
        Always_Terminates,
        Pre                =>
          Documents.Valid (D, Data'Length) and then Symbols.Valid (Table),
        Subprogram_Variant => (Decreases => Depth)
      is
         K           : Type_Kind := Any_Type;
         Found       : Boolean := False;
         Local_Num   : Natural;
         Tail, Value : Type_ID;
         Local_Pr    : Presence_ID;
         C, PP       : Node_ID;
      begin
         Result := 0;
         if Status /= OK then
            return;
         end if;
         if Depth = 0 then
            Status := Resource_Limit;
            return;
         end if;
         if N = 0 or N > D.Count then
            Fail (A, "missing type expression", Status);
            return;
         end if;
         if Scalar (N, Symbol_Kind) then
            for Atom in Any_Type .. Sexp_Type loop
               if Text (N) = Kind_Name (Atom) then
                  K := Atom;
                  Found := True;
               end if;
            end loop;
            if Found then
               New_Type (A, K, Result, Status);
            else
               Fail (A, "unknown primitive type", Status);
            end if;
         elsif Annotated (D, Table, N, "type_var")
           or Annotated (D, Table, N, "row_var")
           or Annotated (D, Table, N, "ref")
         then
            if not Fields_Only (N, [L ("id")]) then
               Fail (A, "unknown reference constraint", Status);
               return;
            end if;
            Number (F (N, "id"), Local_Num);
            if Local_Num not in 1 .. Max_Types or else TM (Local_Num) = 0 then
               Fail (A, "undeclared type variable or alias", Status);
               return;
            end if;
            Result := TM (Local_Num);
            if (Annotated (D, Table, N, "type_var")
                and A.Nodes (Result).Kind /= Variable_Type)
              or (Annotated (D, Table, N, "row_var")
                  and A.Nodes (Result).Kind /= Row_Variable)
              or (Annotated (D, Table, N, "ref")
                  and A.Nodes (Result).Kind /= Named_Type)
            then
               Fail (A, "type variable kind mismatch", Status);
            end if;
         elsif Annotated (D, Table, N, "list")
           or Annotated (D, Table, N, "nullable")
         then
            if not Fields_Only (N, [L ("element")]) then
               Fail (A, "unknown constructor constraint", Status);
               return;
            end if;
            Decode_Type (F (N, "element"), Depth - 1, Value);
            New_Type
              (A,
               (if Annotated (D, Table, N, "list")
                then List_Type
                else Nullable_Type),
               Result,
               Status,
               Child => Value);
         elsif Annotated (D, Table, N, "record") then
            if not Fields_Only (N, [L ("fields"), L ("rest")]) then
               Fail (A, "unknown record constraint", Status);
               return;
            end if;
            Tail := 0;
            if not Scalar (F (N, "rest"), Symbol_Kind)
              or else Text (F (N, "rest")) /= "closed"
            then
               Decode_Type
                 (F (N, "rest"), Depth - 1, Tail, Row_Context => True);
            end if;
            if Tail /= 0
              and then A.Nodes (Tail).Kind not in Row_Variable | Record_Type
            then
               Fail (A, "invalid row tail", Status);
               return;
            end if;
            New_Type (A, Record_Type, Result, Status, Tail => Tail);
            if not Is_List (F (N, "fields")) then
               Fail (A, "record fields must be a list", Status);
               return;
            end if;
            C := Child (F (N, "fields"));
            for Step in 1 .. Max_Nodes loop
               exit when C = 0 or Status /= OK;
               if not Fields_Only
                        (C, [L ("name"), L ("value"), L ("presence")])
                 or else not Scalar (F (C, "name"), String_Kind)
                 or else D.Nodes (C).Value.Annotation_Count /= 0
               then
                  Fail (A, "invalid field declaration", Status);
                  return;
               end if;
               Decode_Type (F (C, "value"), Depth - 1, Value);
               PP := F (C, "presence");
               Local_Pr := Required;
               if Annotated (D, Table, PP, "presence_var") then
                  if not Fields_Only (PP, [L ("id")]) then
                     Fail (A, "unknown presence constraint", Status);
                     return;
                  end if;
                  Number (F (PP, "id"), Local_Num);
                  if Local_Num not in 1 .. Max_Presences
                    or else PM (Local_Num) = 0
                  then
                     Fail (A, "undeclared presence variable", Status);
                     return;
                  end if;
                  Local_Pr := PM (Local_Num);
               elsif not Scalar (PP, Symbol_Kind) then
                  Fail (A, "presence must be a symbol", Status);
                  return;
               elsif Text (PP) = "optional" then
                  Local_Pr := Optional;
               elsif Text (PP) = "absent" then
                  Local_Pr := Absent;
               elsif Text (PP) /= "required" then
                  Fail (A, "invalid field presence", Status);
                  return;
               end if;
               Add_Field
                 (A, Result, Text (F (C, "name")), Value, Status, Local_Pr);
               C := Next (C);
            end loop;
            if C /= 0 and Status = OK then
               Status := Resource_Limit;
            end if;
         else
            Fail (A, "unknown type expression", Status);
         end if;
         if Status = OK
           and then Result /= 0
           and then A.Nodes (Result).Kind = Row_Variable
           and then not Row_Context
         then
            Fail (A, "row variable used as a value type", Status);
         end if;
      end Decode_Type;
   begin
      S := (others => <>);
      if Status /= OK then
         return;
      end if;
      if not Annotated (D, Table, Root, "type_scheme_v1") then
         Fail (A, "missing type_scheme_v1", Status);
         return;
      end if;
      if not Fields_Only
               (Root, [L ("forall"), L ("aliases"), L ("stdin"), L ("stdout")])
      then
         Fail (A, "unknown scheme constraint", Status);
         return;
      end if;
      Forall_Node := F (Root, "forall");
      Aliases := F (Root, "aliases");
      if not Is_List (Forall_Node) or not Is_List (Aliases) then
         Fail (A, "scheme requires forall and aliases lists", Status);
         return;
      end if;
      Item := Child (Forall_Node);
      for Step in 1 .. Max_Nodes loop
         exit when Item = 0 or Status /= OK;
         if not Fields_Only
                  (Item, [L ("id"), L ("kind"), L ("allows"), L ("lacks")])
           or else not Scalar (F (Item, "kind"), Symbol_Kind)
           or else D.Nodes (Item).Value.Annotation_Count /= 0
         then
            Fail (A, "invalid variable declaration", Status);
            return;
         end if;
         if (Text (F (Item, "kind")) /= "type" and F (Item, "allows") /= 0)
           or (Text (F (Item, "kind")) /= "row" and F (Item, "lacks") /= 0)
         then
            Fail (A, "constraint on wrong variable kind", Status);
            return;
         end if;
         Number (F (Item, "id"), Num);
         if Text (F (Item, "kind")) = "presence" then
            if Num not in 1 .. Max_Presences or else PM (Num) /= 0 then
               Fail (A, "duplicate or invalid presence ID", Status);
               return;
            end if;
            New_Presence (A, Pr, Status);
            PM (Num) := Pr;
         else
            if Num not in 1 .. Max_Types or else TM (Num) /= 0 then
               Fail (A, "duplicate or invalid type ID", Status);
               return;
            end if;
            if Text (F (Item, "kind")) not in "type" | "row" then
               Fail (A, "invalid variable kind", Status);
               return;
            end if;
            New_Type
              (A,
               (if Text (F (Item, "kind")) = "row"
                then Row_Variable
                else Variable_Type),
               ID,
               Status);
            TM (Num) := ID;
            if F (Item, "allows") /= 0 and ID /= 0 then
               if not Is_List (F (Item, "allows")) then
                  Fail (A, "allows must be a list", Status);
                  return;
               end if;
               Allowed := [others => False];
               V := Child (F (Item, "allows"));
               for J in 1 .. Max_Nodes loop
                  exit when V = 0;
                  Found_Kind := False;
                  for K in Type_Kind loop
                     if Scalar (V, Symbol_Kind)
                       and then Text (V) = Kind_Name (K)
                     then
                        Allowed (K) := True;
                        Found_Kind := True;
                     end if;
                  end loop;
                  if not Found_Kind then
                     Fail (A, "unknown operator domain", Status);
                     return;
                  end if;
                  V := Next (V);
               end loop;
               Found_Kind := False;
               for K in Type_Kind loop
                  if Allowed (K) then
                     Found_Kind := True;
                  end if;
               end loop;
               if not Found_Kind then
                  Fail (A, "empty operator domain", Status);
                  return;
               end if;
               A.Nodes (ID).Allowed := Allowed;
            end if;
            if F (Item, "lacks") /= 0 and then not Is_List (F (Item, "lacks"))
            then
               Fail (A, "lacks must be a list", Status);
               return;
            end if;
            V := Child (F (Item, "lacks"));
            for J in 1 .. Max_Nodes loop
               exit when V = 0 or Status /= OK;
               if not Scalar (V, String_Kind) then
                  Fail (A, "lacks requires string labels", Status);
                  return;
               end if;
               if Text (V)'Length > Label_Capacity then
                  Status := Resource_Limit;
                  return;
               end if;
               Lacks (A, ID, L (Text (V)), Status);
               V := Next (V);
            end loop;
         end if;
         Item := Next (Item);
      end loop;
      Item := Child (Aliases);
      for Step in 1 .. Max_Nodes loop
         exit when Item = 0 or Status /= OK;
         Number (F (Item, "id"), Num);
         if Num not in 1 .. Max_Types or else TM (Num) /= 0 then
            Fail (A, "duplicate or invalid alias ID", Status);
            return;
         end if;
         if not Fields_Only (Item, [L ("id"), L ("name"), L ("body")])
           or else not Scalar (F (Item, "name"), String_Kind)
           or else D.Nodes (Item).Value.Annotation_Count /= 0
         then
            Fail (A, "invalid alias declaration", Status);
            return;
         end if;
         New_Type (A, Named_Type, ID, Status, Name => Text (F (Item, "name")));
         TM (Num) := ID;
         Item := Next (Item);
      end loop;
      Item := Child (Aliases);
      for Step in 1 .. Max_Nodes loop
         exit when Item = 0 or Status /= OK;
         Number (F (Item, "id"), Num);
         Body_Node := F (Item, "body");
         Decode_Type (Body_Node, Max_Type_Depth, ID);
         if Num in 1 .. Max_Types and then TM (Num) /= 0 then
            A.Nodes (TM (Num)).Child := ID;
         end if;
         Item := Next (Item);
      end loop;
      for J in 1 .. A.Count loop
         exit when Status /= OK;
         if A.Nodes (J).Kind = Named_Type and Base (A, J) = 0 then
            Fail (A, "unguarded recursive alias", Status);
            return;
         end if;
      end loop;
      for Input in Boolean loop
         exit when Status /= OK;
         V := F (Root, (if Input then "stdin" else "stdout"));
         ID := 0;
         if Scalar (V, Symbol_Kind)
           and then Text (V) = (if Input then "unused" else "text_utf8")
         then
            null;
         elsif Annotated (D, Table, V, "stream") then
            if not Fields_Only (V, [L ("element")]) then
               Fail (A, "unknown stream constraint", Status);
               return;
            end if;
            Decode_Type (F (V, "element"), Max_Type_Depth, ID);
         else
            Fail (A, "invalid stream type", Status);
         end if;
         if Input then
            S.Input := ID;
         else
            S.Output := ID;
         end if;
      end loop;
   end Decode;
end Stream_Types.Wire;
