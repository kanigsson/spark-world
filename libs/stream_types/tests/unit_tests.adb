with Stream_Types; use Stream_Types;
with Ion;
with Test_Checks;  use Test_Checks;

procedure Unit_Tests is
   use type Ion.Status_Type;
   A                                               : Arena;
   S                                               : Ion.Status_Type := Ion.OK;
   Int, Text, X, Y, Z, R, F, V, Out_R, Alias, List : Type_ID := 0;
   P                                               : Presence_ID;
   procedure Reset is
   begin
      A := (others => <>);
      S := Ion.OK;
   end Reset;
   procedure Atom_Types is
   begin
      New_Type (A, Int_Type, Int, S);
      New_Type (A, String_Type, Text, S);
   end Atom_Types;
   procedure Record_Field
     (Result   : out Type_ID;
      Name     : String;
      T        : Type_ID;
      Presence : Presence_ID := Required;
      Tail     : Type_ID := 0) is
   begin
      New_Type (A, Record_Type, Result, S, Tail => Tail);
      Add_Field (A, Result, Name, T, S, Presence);
   end Record_Field;
begin
   Start ("stream types");
   Atom_Types;
   New_Type (A, Row_Variable, R, S);
   New_Type (A, Variable_Type, V, S);
   Record_Field (X, "x", V, Tail => R);
   Record_Field (Y, "x", Int);
   Add_Field (A, Y, "other", Text, S);
   Unify (A, X, Y, S);
   Check (S = Ion.OK and Base (A, V) = Int, "field type substitution");
   F := Find_Field (A, R, "other");
   Check
     (F /= 0 and then Base (A, A.Fields (F).Value) = Text,
      "extra fields captured by row");
   Lacks (A, R, L ("x"), S);
   Check (S = Ion.OK, "row lacks named field after binding");
   Reset;
   Atom_Types;
   Record_Field (X, "size", Int);
   Record_Field (Y, "size", Int, Optional);
   Unify (A, X, Y, S, True);
   Check (S /= Ion.OK, "optional producer cannot satisfy required input");
   Reset;
   Atom_Types;
   Record_Field (X, "size", Int, Optional);
   Record_Field (Y, "size", Int);
   Unify (A, X, Y, S, True);
   Check (S = Ion.OK, "required producer satisfies optional input");
   Reset;
   Atom_Types;
   New_Presence (A, P, S);
   New_Type (A, Variable_Type, V, S);
   New_Type (A, Row_Variable, R, S);
   Record_Field (X, "size", V, P, R);
   Record_Field (Out_R, "size", V, Required, R);
   Record_Field (Y, "size", Int, Optional);
   Add_Field (A, Y, "path", Text, S);
   Unify (A, X, Y, S, True);
   F := Find_Field (A, Out_R, "path");
   Check
     (S = Ion.OK and F /= 0 and Presence (A, P) = Optional,
      "presence variable accepts optional source");
   F := Find_Field (A, Out_R, "size");
   Check
     (F /= 0
      and then Presence (A, A.Fields (F).Presence) = Required
      and then Base (A, A.Fields (F).Value) = Int,
      "require refines presence and preserves value type");
   Reset;
   Atom_Types;
   New_Presence (A, P, S);
   New_Type (A, Variable_Type, V, S);
   Record_Field (X, "missing", V, P);
   New_Type (A, Record_Type, Y, S);
   Unify (A, X, Y, S, True);
   Check
     (S = Ion.OK and Presence (A, P) = Absent,
      "missing field instantiates presence variable");
   Reset;
   Atom_Types;
   New_Type (A, Nullable_Type, X, S, Child => Int);
   Unify (A, X, Int, S, True);
   Check (S = Ion.OK, "nonnull satisfies nullable consumer");
   Reset;
   Atom_Types;
   New_Type (A, Nullable_Type, X, S, Child => Int);
   Unify (A, Int, X, S, True);
   Check (S /= Ion.OK, "nullable cannot satisfy nonnull consumer");
   Reset;
   Atom_Types;
   New_Type (A, Any_Type, X, S);
   Unify (A, Int, X, S, True);
   Check (S /= Ion.OK, "Any is not evidence of Int");
   Reset;
   Atom_Types;
   New_Type (A, Any_Type, X, S);
   Unify (A, X, Int, S, True);
   Check (S = Ion.OK, "Any consumer accepts Int");
   Reset;
   New_Type (A, Any_Type, X, S);
   New_Type (A, Variable_Type, Y, S);
   Unify (A, X, Y, S, True);
   Check
     (S = Ion.OK and Resolve (A, Y) = Y and A.Nodes (Y).Link = 0,
      "Any consumer preserves a producer variable's generality");
   Reset;
   New_Type (A, Variable_Type, X, S);
   New_Type (A, List_Type, Y, S, Child => X);
   Unify (A, X, Y, S);
   Check (S /= Ion.OK, "occurs check");
   Reset;
   Atom_Types;
   New_Type (A, Row_Variable, R, S);
   Record_Field (X, "x", Int, Tail => R);
   Record_Field (Y, "x", Text);
   Unify (A, R, Y, S);
   Check (S /= Ion.OK, "lacks constraint rejects duplicate through tail");
   Reset;
   Atom_Types;
   New_Type (A, Row_Variable, R, S);
   Record_Field (X, "x", Int, Tail => R);
   New_Type (A, Row_Variable, Z, S);
   Record_Field (Y, "y", Text, Tail => Z);
   Unify (A, X, Y, S);
   Check
     (S = Ion.OK
      and Find_Field (A, X, "y") /= 0
      and Find_Field (A, Y, "x") /= 0,
      "two open rows unify");
   Reset;
   Atom_Types;
   New_Type (A, Named_Type, Alias, S, Name => "tree");
   New_Type (A, List_Type, List, S, Child => Alias);
   Record_Field (X, "children", List);
   A.Nodes (Alias).Child := X;
   Unify (A, Alias, Alias, S);
   Check (S = Ion.OK, "explicit recursive alias");
   Reset;
   Atom_Types;
   Record_Field (X, "x", Int);
   Add_Field (A, X, "x", Text, S);
   Check (S /= Ion.OK, "duplicate type field rejected");
   Reset;
   Atom_Types;
   Add_Field (A, Empty_Row, "x", Int, S);
   Check
     (S /= Ion.OK and A.Nodes (Empty_Row).First = 0,
      "reserved empty row stays immutable");
   Reset;
   for J in 1 .. Max_Types loop
      New_Type (A, Int_Type, X, S);
   end loop;
   Check (S = Ion.Resource_Limit, "bounded type arena");
   Report;
end Unit_Tests;
