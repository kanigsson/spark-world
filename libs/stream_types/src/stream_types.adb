package body Stream_Types
  with SPARK_Mode
is
   use type Ion.Status_Type;
   function L (Value : String) return Label is
      Result : Label;
   begin
      Result.Data (1 .. Value'Length) := Value;
      Result.Length := Value'Length;
      return Result;
   end L;
   procedure Fail
     (A : in out Arena; Message : String; Status : in out Ion.Status_Type)
   is
      N : constant Natural := Natural'Min (Message'Length, Label_Capacity);
   begin
      if Status = Ion.OK then
         A.Error := L (Ion.Slice (Message, 0, N));
         Status := Ion.Invalid_Data;
      end if;
   end Fail;
   procedure Limit (A : in out Arena; Status : in out Ion.Status_Type)
   with Post => A.Field_Count = A.Field_Count'Old and A.Count = A.Count'Old
   is
   begin
      if Status = Ion.OK then
         A.Error := L ("type inference resource limit");
         Status := Ion.Resource_Limit;
      end if;
   end Limit;
   procedure New_Type
     (A           : in out Arena;
      Kind        : Type_Kind;
      ID          : out Type_ID;
      Status      : in out Ion.Status_Type;
      Child, Tail : Type_ID := 0;
      Name        : String := "") is
   begin
      ID := 0;
      if Status /= Ion.OK then
         return;
      end if;
      if A.Count = Max_Types or Name'Length > Label_Capacity then
         Limit (A, Status);
         return;
      end if;
      A.Count := A.Count + 1;
      ID := A.Count;
      A.Nodes (ID) :=
        (Kind   => Kind,
         Child  => Child,
         Tail   => Tail,
         Name   => L (Name),
         others => <>);
   end New_Type;
   procedure New_Presence
     (A : in out Arena; ID : out Presence_ID; Status : in out Ion.Status_Type)
   is
   begin
      ID := Required;
      if Status /= Ion.OK then
         return;
      end if;
      if A.Presence_Count = Max_Presences then
         Limit (A, Status);
         return;
      end if;
      A.Presence_Count := A.Presence_Count + 1;
      ID := A.Presence_Count;
      A.Presences (ID) := (others => <>);
   end New_Presence;
   function Resolve (A : Arena; ID : Type_ID) return Type_ID is
      Current : Type_ID := ID;
   begin
      for Step in 1 .. Max_Types loop
         if Current = 0 or Current > A.Count then
            return 0;
         end if;
         if A.Nodes (Current).Link = 0 then
            return Current;
         end if;
         Current := A.Nodes (Current).Link;
      end loop;
      return 0;
   end Resolve;
   function Base (A : Arena; ID : Type_ID) return Type_ID is
      Current : Type_ID := ID;
   begin
      for Step in 1 .. Max_Types loop
         Current := Resolve (A, Current);
         if Current = 0 then
            return 0;
         end if;
         if A.Nodes (Current).Kind /= Named_Type then
            return Current;
         end if;
         Current := A.Nodes (Current).Child;
      end loop;
      return 0;
   end Base;
   function Presence (A : Arena; ID : Presence_ID) return Presence_ID is
      Current : Presence_ID := ID;
   begin
      for Step in 1 .. Max_Presences loop
         if A.Presences (Current).Link = 0 then
            return Current;
         end if;
         Current := A.Presences (Current).Link;
      end loop;
      return ID;
   end Presence;
   function Local_Field
     (A : Arena; Head : Field_ID; Name : String) return Field_ID
   is
      Current : Field_ID := Head;
   begin
      for Step in 1 .. Max_Fields loop
         if Current = 0 then
            return 0;
         end if;
         if Image (A.Fields (Current).Name) = Name then
            return Current;
         end if;
         Current := A.Fields (Current).Next;
      end loop;
      return 0;
   end Local_Field;
   function Find_Field
     (A : Arena; Record_ID : Type_ID; Name : String) return Field_ID
   is
      Current : Type_ID := Record_ID;
      F       : Field_ID;
   begin
      for Step in 1 .. Max_Types loop
         Current := Base (A, Current);
         if Current = 0 or else A.Nodes (Current).Kind /= Record_Type then
            return 0;
         end if;
         F := Local_Field (A, A.Nodes (Current).First, Name);
         if F /= 0 then
            return F;
         end if;
         Current := A.Nodes (Current).Tail;
      end loop;
      return 0;
   end Find_Field;
   procedure Lacks
     (A      : in out Arena;
      Row    : Type_ID;
      Name   : Label;
      Status : in out Ion.Status_Type)
   is
      Current : Type_ID := Row;
   begin
      if Status /= Ion.OK then
         return;
      end if;
      for Step in 1 .. Max_Types loop
         pragma
           Loop_Invariant
             (A.Field_Count = A.Field_Count'Loop_Entry
                and A.Count = A.Count'Loop_Entry);
         if Current = 0 then
            return;
         end if;
         Current := Base (A, Current);
         if Current = 0 then
            Fail (A, "invalid row alias", Status);
            return;
         end if;
         if A.Nodes (Current).Kind = Row_Variable then
            for J in 1 .. A.Constraint_Count loop
               if A.Constraints (J).Row = Current
                 and A.Constraints (J).Name = Name
               then
                  return;
               end if;
            end loop;
            if A.Constraint_Count = Max_Constraints then
               Limit (A, Status);
               return;
            end if;
            A.Constraint_Count := A.Constraint_Count + 1;
            A.Constraints (A.Constraint_Count) := (Current, Name);
            return;
         elsif A.Nodes (Current).Kind = Record_Type then
            if Local_Field (A, A.Nodes (Current).First, Image (Name)) /= 0 then
               Fail (A, "row must lack field " & Image (Name), Status);
               return;
            end if;
            Current := A.Nodes (Current).Tail;
         else
            Fail (A, "expected a row", Status);
            return;
         end if;
      end loop;
      Limit (A, Status);
   end Lacks;
   procedure Add_Field
     (A         : in out Arena;
      Record_ID : Type_ID;
      Name      : String;
      Value     : Type_ID;
      Status    : in out Ion.Status_Type;
      Presence  : Presence_ID := Required)
   is
      R    : constant Type_ID := Base (A, Record_ID);
      Last : Field_ID;
   begin
      if Status /= Ion.OK then
         return;
      end if;
      if R = 0
        or else R = Empty_Row
        or else A.Nodes (R).Kind /= Record_Type
        or else Value = 0
      then
         Fail (A, "invalid record field", Status);
         return;
      end if;
      if Name'Length > Label_Capacity or A.Field_Count = Max_Fields then
         Limit (A, Status);
         return;
      end if;
      if Find_Field (A, R, Name) /= 0 then
         Fail (A, "duplicate type field " & Name, Status);
         return;
      end if;
      Lacks (A, A.Nodes (R).Tail, L (Name), Status);
      if Status /= Ion.OK then
         return;
      end if;
      A.Field_Count := A.Field_Count + 1;
      A.Fields (A.Field_Count) := (L (Name), Value, Presence, 0);
      if A.Nodes (R).First = 0 then
         A.Nodes (R).First := A.Field_Count;
      else
         Last := A.Nodes (R).First;
         for Step in 1 .. Max_Fields loop
            if Last = 0 then
               Fail (A, "invalid field chain", Status);
               return;
            end if;
            if A.Fields (Last).Next = 0 then
               A.Fields (Last).Next := A.Field_Count;
               return;
            end if;
            Last := A.Fields (Last).Next;
         end loop;
         Limit (A, Status);
      end if;
   end Add_Field;

   function Occurs (A : Arena; Variable, Value : Type_ID) return Boolean is
      type Seen_Array is array (1 .. Max_Types) of Boolean;
      type IDs is array (1 .. Max_Types) of Type_ID;
      Seen    : Seen_Array := [others => False];
      Pending : IDs := [others => 0];
      Count   : Natural range 0 .. Max_Types := 0;
      Head    : Natural range 0 .. Max_Types := 0;
      Current : Type_ID;
      F       : Field_ID;
      procedure Push (ID : Type_ID) is
      begin
         if ID /= 0 and then not Seen (ID) and then Count < Max_Types then
            Count := Count + 1;
            Pending (Count) := ID;
            Seen (ID) := True;
         end if;
      end Push;
   begin
      Push (Value);
      for Step in 1 .. Max_Types loop
         exit when Head >= Count;
         Head := Head + 1;
         Current := Pending (Head);
         if Current = Variable then
            return True;
         end if;
         if Current /= 0 then
            Push (A.Nodes (Current).Link);
            Push (A.Nodes (Current).Child);
            Push (A.Nodes (Current).Tail);
            F := A.Nodes (Current).First;
            for J in 1 .. Max_Fields loop
               exit when F = 0;
               Push (A.Fields (F).Value);
               F := A.Fields (F).Next;
            end loop;
         end if;
      end loop;
      return False;
   end Occurs;
   procedure Constrain
     (A       : in out Arena;
      Value   : Type_ID;
      Allowed : Type_Set;
      Status  : in out Ion.Status_Type)
   is
      Current : Type_ID := Value;
      Found   : Boolean;
   begin
      if Status /= Ion.OK then
         return;
      end if;
      for Step in 1 .. Max_Types loop
         Current := Base (A, Current);
         if Current = 0 then
            Fail (A, "invalid constrained type", Status);
            return;
         end if;
         if A.Nodes (Current).Kind = Variable_Type then
            A.Nodes (Current).Allowed := A.Nodes (Current).Allowed and Allowed;
            Found := False;
            for K in Type_Kind loop
               if A.Nodes (Current).Allowed (K) then
                  Found := True;
               end if;
            end loop;
            if not Found then
               Fail (A, "incompatible operator constraints", Status);
            end if;
            return;
         elsif not Allowed (A.Nodes (Current).Kind) then
            Fail (A, "type is outside operator domain", Status);
            return;
         elsif A.Nodes (Current).Kind = Nullable_Type then
            Current := A.Nodes (Current).Child;
         else
            return;
         end if;
      end loop;
      Limit (A, Status);
   end Constrain;
   procedure Bind
     (A               : in out Arena;
      Variable, Value : Type_ID;
      Status          : in out Ion.Status_Type)
   is
      V     : constant Type_ID := Base (A, Value);
      Saved : Natural range 0 .. Max_Constraints;
   begin
      if Variable = 0 or V = 0 then
         Fail (A, "invalid type variable", Status);
         return;
      end if;
      if Variable = V then
         return;
      end if;
      if Occurs (A, Variable, Value) then
         Fail (A, "infinite type (occurs check)", Status);
         return;
      end if;
      if A.Nodes (Variable).Kind = Row_Variable then
         if A.Nodes (V).Kind not in Row_Variable | Record_Type then
            Fail (A, "row/value kind mismatch", Status);
            return;
         end if;
         Saved := A.Constraint_Count;
         for J in 1 .. Saved loop
            if A.Constraints (J).Row = Variable then
               declare
                  Name_Copy : constant Label := A.Constraints (J).Name;
               begin
                  Lacks (A, V, Name_Copy, Status);
               end;
            end if;
         end loop;
      elsif A.Nodes (V).Kind = Row_Variable then
         Fail (A, "row/value kind mismatch", Status);
         return;
      end if;
      if A.Nodes (Variable).Kind = Variable_Type then
         declare
            Allowed_Copy : constant Type_Set := A.Nodes (Variable).Allowed;
         begin
            Constrain (A, Value, Allowed_Copy, Status);
         end;
      end if;
      if Status = Ion.OK then
         A.Nodes (Variable).Link := Value;
      end if;
   end Bind;

   type Flat_Fields is array (1 .. Max_Fields) of Field_ID;
   type Flat_Row is record
      Fields : Flat_Fields := [others => 0];
      Count  : Natural range 0 .. Max_Fields := 0;
      Tail   : Type_ID := 0;
   end record;
   procedure Flatten
     (A      : in out Arena;
      Root   : Type_ID;
      Result : out Flat_Row;
      Status : in out Ion.Status_Type)
   is
      Current : Type_ID := Root;
      F       : Field_ID;
   begin
      Result := (others => <>);
      for Step in 1 .. Max_Types loop
         exit when Status /= Ion.OK;
         if Current = 0 then
            return;
         end if;
         Current := Base (A, Current);
         if Current = 0 then
            Fail (A, "invalid row", Status);
            return;
         end if;
         if A.Nodes (Current).Kind = Row_Variable then
            Result.Tail := Current;
            return;
         end if;
         if A.Nodes (Current).Kind /= Record_Type then
            Fail (A, "expected record", Status);
            return;
         end if;
         F := A.Nodes (Current).First;
         for J in 1 .. Max_Fields loop
            exit when F = 0;
            if Result.Count = Max_Fields then
               Limit (A, Status);
               return;
            end if;
            Result.Count := Result.Count + 1;
            Result.Fields (Result.Count) := F;
            F := A.Fields (F).Next;
         end loop;
         if F /= 0 then
            Limit (A, Status);
            return;
         end if;
         Current := A.Nodes (Current).Tail;
      end loop;
      Limit (A, Status);
   end Flatten;
   function Find (A : Arena; Row : Flat_Row; Name : Label) return Field_ID is
   begin
      for J in 1 .. Row.Count loop
         if Row.Fields (J) /= 0 and then A.Fields (Row.Fields (J)).Name = Name
         then
            return Row.Fields (J);
         end if;
      end loop;
      return 0;
   end Find;
   procedure Unify
     (A           : in out Arena;
      Left, Right : Type_ID;
      Status      : in out Ion.Status_Type;
      Directional : Boolean := False)
   is
      type Pair is record
         L, R : Type_ID := 0;
      end record;
      type Pairs is array (1 .. Max_Work) of Pair;
      Work, Done                 : Pairs := [others => <>];
      Count, Head, Done_Count    : Natural range 0 .. Max_Work := 0;
      X, Y, Rest_X, Rest_Y, Tail : Type_ID;
      P, Q                       : Presence_ID;
      RX, RY                     : Flat_Row;
      F, Other                   : Field_ID;
      Seen                       : Boolean;
      procedure Push (L, R : Type_ID) is
         LL : constant Type_ID := (if L = 0 then Empty_Row else L);
         RR : constant Type_ID := (if R = 0 then Empty_Row else R);
      begin
         if Status /= Ion.OK or LL = RR then
            return;
         end if;
         if Count = Max_Work then
            Limit (A, Status);
            return;
         end if;
         Count := Count + 1;
         Work (Count) := (LL, RR);
      end Push;
      procedure Unify_Presence (L, R : Presence_ID) is
         LP : constant Presence_ID := Presence (A, L);
         RP : constant Presence_ID := Presence (A, R);
      begin
         if LP = RP then
            return;
         elsif A.Presences (LP).Kind = Presence_Variable then
            A.Presences (LP).Link := RP;
         elsif A.Presences (RP).Kind = Presence_Variable then
            A.Presences (RP).Link := LP;
         elsif Directional and A.Presences (LP).Kind = Optional_Field then
            null;
         else
            Fail
              (A,
               "field presence mismatch (required/optional/absent)",
               Status);
         end if;
      end Unify_Presence;
   begin
      if Status /= Ion.OK then
         return;
      end if;
      Push (Left, Right);
      for Step in 1 .. Max_Work loop
         exit when Status /= Ion.OK or Head >= Count;
         Head := Head + 1;
         X := Base (A, Work (Head).L);
         Y := Base (A, Work (Head).R);
         if X = 0 or Y = 0 then
            Fail (A, "invalid type or recursive alias", Status);
            return;
         end if;
         if X /= Y then
            Seen := False;
            for J in 1 .. Done_Count loop
               if Done (J) = Pair'(X, Y) then
                  Seen := True;
               end if;
            end loop;
            if not Seen then
               if Done_Count = Max_Work then
                  Limit (A, Status);
                  return;
               end if;
               Done_Count := Done_Count + 1;
               Done (Done_Count) := (X, Y);
               if Directional and A.Nodes (X).Kind = Any_Type then
                  null;
               elsif A.Nodes (X).Kind in Variable_Type | Row_Variable then
                  Bind (A, X, Y, Status);
               elsif A.Nodes (Y).Kind in Variable_Type | Row_Variable then
                  Bind (A, Y, X, Status);
               elsif Directional
                 and A.Nodes (X).Kind = Nullable_Type
                 and A.Nodes (Y).Kind /= Nullable_Type
               then
                  if A.Nodes (Y).Kind /= Null_Type then
                     Push (A.Nodes (X).Child, Y);
                  end if;
               elsif A.Nodes (X).Kind /= A.Nodes (Y).Kind then
                  Fail (A, "incompatible value types", Status);
               elsif A.Nodes (X).Kind in List_Type | Nullable_Type then
                  Push (A.Nodes (X).Child, A.Nodes (Y).Child);
               elsif A.Nodes (X).Kind = Record_Type then
                  Flatten (A, X, RX, Status);
                  Flatten (A, Y, RY, Status);
                  for J in 1 .. RX.Count loop
                     F := RX.Fields (J);
                     if F /= 0 then
                        Other := Find (A, RY, A.Fields (F).Name);
                        if Other /= 0 then
                           Unify_Presence
                             (A.Fields (F).Presence,
                              A.Fields (Other).Presence);
                           P := Presence (A, A.Fields (F).Presence);
                           Q := Presence (A, A.Fields (Other).Presence);
                           if A.Presences (P).Kind /= Absent_Field
                             and A.Presences (Q).Kind /= Absent_Field
                           then
                              Push
                                (A.Fields (F).Value, A.Fields (Other).Value);
                           end if;
                        end if;
                     end if;
                  end loop;
                  --  Each tail receives the other row's unmatched fields.
                  --  A common fresh tail retains extensibility on both sides.
                  Rest_X := 0;
                  Rest_Y := 0;
                  Tail := 0;
                  for Side in Boolean loop
                     for J in 1 .. (if Side then RY.Count else RX.Count) loop
                        F := (if Side then RY.Fields (J) else RX.Fields (J));
                        if F /= 0 then
                           Other :=
                             Find
                               (A,
                                (if Side then RX else RY),
                                A.Fields (F).Name);
                           if Other = 0 then
                              P := Presence (A, A.Fields (F).Presence);
                              if (if Side then RX.Tail else RY.Tail) = 0 then
                                 if A.Presences (P).Kind = Presence_Variable
                                 then
                                    A.Presences (P).Link := Absent;
                                 elsif A.Presences (P).Kind /= Absent_Field
                                   and not (Directional
                                            and not Side
                                            and A.Presences (P).Kind
                                                = Optional_Field)
                                 then
                                    Fail
                                      (A,
                                       "missing or unexpected field "
                                       & Image (A.Fields (F).Name),
                                       Status);
                                 end if;
                              elsif A.Presences (P).Kind /= Absent_Field then
                                 if Side then
                                    Rest_Y := Empty_Row;
                                 else
                                    Rest_X := Empty_Row;
                                 end if;
                              end if;
                           end if;
                        end if;
                     end loop;
                  end loop;
                  if Rest_X = 0 and Rest_Y = 0 then
                     Push (RX.Tail, RY.Tail);
                  else
                     if RX.Tail /= 0 and RY.Tail /= 0 then
                        New_Type (A, Row_Variable, Tail, Status);
                     end if;
                     New_Type (A, Record_Type, Rest_X, Status, Tail => Tail);
                     New_Type (A, Record_Type, Rest_Y, Status, Tail => Tail);
                     for Side in Boolean loop
                        for J in 1 .. (if Side then RY.Count else RX.Count)
                        loop
                           F :=
                             (if Side then RY.Fields (J) else RX.Fields (J));
                           if F /= 0
                             and then Find
                                        (A,
                                         (if Side then RX else RY),
                                         A.Fields (F).Name)
                                      = 0
                           then
                              P := Presence (A, A.Fields (F).Presence);
                              if A.Presences (P).Kind /= Absent_Field
                                and (if Side then RX.Tail else RY.Tail) /= 0
                              then
                                 Add_Field
                                   (A,
                                    (if Side then Rest_Y else Rest_X),
                                    Image (A.Fields (F).Name),
                                    A.Fields (F).Value,
                                    Status,
                                    P);
                              end if;
                           end if;
                        end loop;
                     end loop;
                     Push (RX.Tail, Rest_Y);
                     Push (RY.Tail, Rest_X);
                  end if;
               end if;
            end if;
         end if;
      end loop;
      if Status = Ion.OK and Head < Count then
         Limit (A, Status);
      end if;
   end Unify;
end Stream_Types;
