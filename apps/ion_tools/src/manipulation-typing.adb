package body Manipulation.Typing
  with SPARK_Mode
is
   use Stream_Types;
   use Ion;
   procedure Path_Type
     (A              : in out Arena;
      Scope          : Type_ID;
      Path           : Label;
      May_Be_Missing : Boolean;
      Value          : out Type_ID;
      Pr             : out Presence_ID;
      Status         : in out Status_Type)
   is
      Last                : Natural := Path.Length;
      First               : Natural;
      Root, Tail, Current : Type_ID;
      FP                  : Presence_ID;
   begin
      Value := Scope;
      Pr := Required;
      if Path.Length = 0 or Status /= OK then
         return;
      end if;
      New_Type (A, Variable_Type, Value, Status);
      Current := Value;
      for Step in 1 .. Max_Expression_Depth loop
         pragma Loop_Invariant (Last <= Path.Length);
         First := Last;
         while First > 0 and then Path.Data (First) /= '.' loop
            pragma Loop_Invariant (First <= Path.Length);
            pragma Loop_Variant (Decreases => First);
            First := First - 1;
         end loop;
         if First = Last then
            Fail (A, "empty field-path component", Status);
            return;
         end if;
         FP := Required;
         if May_Be_Missing then
            New_Presence (A, FP, Status);
         end if;
         if Step = 1 then
            Pr := FP;
         end if;
         New_Type (A, Row_Variable, Tail, Status);
         New_Type (A, Record_Type, Root, Status, Tail => Tail);
         Add_Field
           (A, Root, Path.Data (First + 1 .. Last), Current, Status, FP);
         Current := Root;
         if First = 0 then
            Unify (A, Scope, Current, Status);
            return;
         end if;
         Last := First - 1;
      end loop;
      Fail (A, "field path nesting limit", Status);
      Status := Resource_Limit;
   end Path_Type;
   procedure Required_Copy
     (A      : in out Arena;
      Source : Type_ID;
      Depth  : Natural;
      Result : out Type_ID;
      Status : in out Status_Type)
   with Always_Terminates, Subprogram_Variant => (Decreases => Depth)
   is
      Current   : Type_ID := Base (A, Source);
      Tail      : Type_ID := 0;
      Child     : Type_ID;
      F         : Field_ID;
      Copy_Name : Label;
   begin
      Result := Source;
      if Status /= OK or Current = 0 then
         return;
      end if;
      if A.Nodes (Current).Kind /= Record_Type then
         return;
      end if;
      if Depth = 0 then
         Fail (A, "record refinement depth limit", Status);
         Status := Resource_Limit;
         return;
      end if;
      for Step in 1 .. Max_Types loop
         if Current = 0 then
            exit;
         end if;
         if A.Nodes (Current).Kind /= Record_Type then
            Tail := Current;
            exit;
         end if;
         Current := Base (A, A.Nodes (Current).Tail);
      end loop;
      New_Type (A, Record_Type, Result, Status, Tail => Tail);
      Current := Base (A, Source);
      for Step in 1 .. Max_Types loop
         exit when Current = 0 or Status /= OK;
         exit when A.Nodes (Current).Kind /= Record_Type;
         F := A.Nodes (Current).First;
         for J in 1 .. Max_Fields loop
            exit when F = 0 or Status /= OK;
            Child := A.Fields (F).Value;
            Copy_Name := A.Fields (F).Name;
            Required_Copy (A, Child, Depth - 1, Child, Status);
            Add_Field (A, Result, Image (Copy_Name), Child, Status, Required);
            F := A.Fields (F).Next;
         end loop;
         Current := Base (A, A.Nodes (Current).Tail);
      end loop;
   end Required_Copy;
   procedure Infer
     (P           : in out Program;
      A           : in out Arena;
      Status      : in out Status_Type;
      Accumulator : Type_ID := 0)
   is
      Int, Bool, Result, Left, Right, Element : Type_ID := 0;
      Pr                                      : Presence_ID;
      Member                                  : Expr_ID;
      Current                                 : Expr_Node;
      Left_Kind, Right_Kind                   : Type_Kind;
      Equal_Domain                            : constant Type_Set :=
        [Int_Type
         | Bool_Type
         | String_Type
         | Symbol_Type
         | Null_Type
         | Nullable_Type => True,
         others          => False];
      Order_Domain                            : constant Type_Set :=
        [Int_Type | String_Type | Symbol_Type => True, others => False];
   begin
      if Status /= OK then
         return;
      end if;
      New_Type (A, Variable_Type, P.Signature.Input, Status);
      New_Type (A, Int_Type, Int, Status);
      New_Type (A, Bool_Type, Bool, Status);
      for ID in 1 .. P.Count loop
         exit when Status /= OK;
         Current := P.Nodes (ID);
         Result := 0;
         Pr := Required;
         if Current.Left >= ID or Current.Right >= ID then
            Error (P, "invalid expression graph", Status);
            return;
         end if;
         Left :=
           (if Current.Left = 0 then 0 else P.Nodes (Current.Left).Value_Type);
         Right :=
           (if Current.Right = 0
            then 0
            else P.Nodes (Current.Right).Value_Type);
         case Current.Kind is
            when Field_Expr | Has_Expr            =>
               Path_Type
                 (A,
                  P.Signature.Input,
                  Current.Text,
                  Current.Optional_Access,
                  Result,
                  Pr,
                  Status);
               if Current.Kind = Has_Expr then
                  Result := Bool;
               end if;

            when Acc_Expr                         =>
               if Accumulator = 0 then
                  Error (P, "acc is available only in ion-fold", Status);
                  return;
               end if;
               if Image (Current.Text) = "acc" then
                  Result := Accumulator;
               elsif Current.Text.Length > 4 then
                  Path_Type
                    (A,
                     Accumulator,
                     L (Current.Text.Data (5 .. Current.Text.Length)),
                     False,
                     Result,
                     Pr,
                     Status);
               end if;

            when Int_Literal                      =>
               Result := Int;

            when Bool_Literal                     =>
               Result := Bool;

            when String_Literal                   =>
               New_Type (A, String_Type, Result, Status);

            when Symbol_Literal                   =>
               New_Type (A, Symbol_Type, Result, Status);

            when Null_Literal                     =>
               New_Type (A, Null_Type, Result, Status);

            when Member_Expr                      =>
               Result := Left;
               if Current.Left /= 0 and P.Mode = Project_Operation then
                  Pr := P.Nodes (Current.Left).Presence;
               end if;

            when Record_Expr | List_Expr          =>
               if Current.Kind = Record_Expr then
                  New_Type (A, Record_Type, Result, Status);
               else
                  New_Type (A, Variable_Type, Element, Status);
                  New_Type (A, List_Type, Result, Status, Child => Element);
               end if;
               Member := Current.Left;
               for Step in 1 .. Max_Expressions loop
                  exit when Member = 0 or Status /= OK;
                  if Member >= ID or else P.Nodes (Member).Kind /= Member_Expr
                  then
                     Error (P, "invalid member list", Status);
                     return;
                  end if;
                  if Current.Kind = Record_Expr then
                     if P.Mode = Project_Operation then
                        for C of Image (P.Nodes (Member).Text) loop
                           if C = '.' then
                              Error
                                (P,
                                 "ion-project selects top-level fields; use ion-map for nested paths",
                                 Status);
                              return;
                           end if;
                        end loop;
                     end if;
                     Add_Field
                       (A,
                        Result,
                        Image (P.Nodes (Member).Text),
                        P.Nodes (Member).Value_Type,
                        Status,
                        P.Nodes (Member).Presence);
                  else
                     Unify (A, Element, P.Nodes (Member).Value_Type, Status);
                  end if;
                  Member := P.Nodes (Member).Next;
               end loop;
               if Member /= 0 and Status = OK then
                  Error (P, "member list limit", Status);
                  Status := Resource_Limit;
               end if;

            when Not_Expr                         =>
               Unify (A, Bool, Left, Status);
               Result := Bool;

            when Negate_Expr                      =>
               Unify (A, Int, Left, Status);
               Result := Int;

            when Add_Expr .. Modulo_Expr          =>
               Unify (A, Int, Left, Status);
               Unify (A, Int, Right, Status);
               Result := Int;

            when Equal_Expr .. Greater_Equal_Expr =>
               Left := Base (A, Left);
               Right := Base (A, Right);
               if Left = 0 or Right = 0 then
                  Error (P, "invalid comparison", Status);
                  return;
               end if;
               Left_Kind := A.Nodes (Left).Kind;
               Right_Kind := A.Nodes (Right).Kind;
               if Current.Kind not in Equal_Expr | Not_Equal_Expr
                 or else (Left_Kind /= Null_Type and Right_Kind /= Null_Type)
               then
                  Unify (A, Left, Right, Status);
                  Constrain
                    (A,
                     Left,
                     (if Current.Kind in Equal_Expr | Not_Equal_Expr
                      then Equal_Domain
                      else Order_Domain),
                     Status);
               end if;
               Result := Bool;

            when And_Expr | Or_Expr               =>
               Unify (A, Bool, Left, Status);
               Unify (A, Bool, Right, Status);
               Result := Bool;
         end case;
         P.Nodes (ID).Value_Type := Result;
         P.Nodes (ID).Presence := Pr;
      end loop;
      if Status /= OK then
         P.Error := A.Error;
         return;
      end if;
      if P.Root = 0 then
         Error (P, "empty expression", Status);
         return;
      end if;
      case P.Mode is
         when Require_Operation                 =>
            Required_Copy
              (A,
               P.Signature.Input,
               Max_Expression_Depth,
               P.Signature.Output,
               Status);

         when Where_Operation                   =>
            Unify (A, Bool, P.Nodes (P.Root).Value_Type, Status);
            P.Signature.Output := P.Signature.Input;

         when Project_Operation | Map_Operation =>
            P.Signature.Output := P.Nodes (P.Root).Value_Type;

         when Fold_Operation                    =>
            Unify (A, Accumulator, P.Nodes (P.Root).Value_Type, Status);
            P.Signature.Output := Accumulator;
      end case;
      if Status /= OK then
         P.Error := A.Error;
      end if;
   end Infer;
end Manipulation.Typing;
