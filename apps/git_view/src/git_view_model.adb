package body Git_View_Model
  with SPARK_Mode => On
is
   function To_Text (S : String) return Text is
      R : Text;
   begin
      R.Data (1 .. S'Length) := S;
      R.Last := S'Length;
      return R;
   end To_Text;

   --  What a change of path or comparison invalidates in the source: the
   --  folds the reader opened name lines of the file being left, and a
   --  range selection being made belongs to it.
   procedure Forget_Source (V : in out View_State)
   with Post => V = (V'Old with delta Expanded_Count => 0, Anchor_Line => 0)
   is
   begin
      V.Expanded_Count := 0;
      V.Anchor_Line := 0;
   end Forget_Source;

   procedure Select_Snapshot
     (V : in out View_State; Name : Text; Kind : Snapshot_Kind := Commit)
   is
      Empty : Tui.Pager.Engine.Instance;
   begin
      V.Snapshot := Name;
      V.Kind := Kind;
      --  A history that follows the open file keeps it; any other history
      --  lets the next comparison choose, unless it still lists the path.
      V.Reseed := V.Follows /= Source_Pane;
      V.Views (Tree_Pane) := Empty;
      V.Selected (Tree_Pane) := 1;
      V.Repository_Search := To_Text ("");
      Forget_Source (V);
   end Select_Snapshot;

   procedure Select_Scope (V : in out View_State; Path : Text) is
      Empty : Tui.Pager.Engine.Instance;
   begin
      if Path /= V.Scope then
         --  A range belongs to the file it was drawn in.
         V.Range_First := 0;
         V.Range_Last := 0;
      end if;
      V.Scope := Path;
      V.Reseed := False;
      V.Cursor_Line := 0;
      V.Views (Source_Pane) := Empty;
      V.Selected (Source_Pane) := 1;
      Forget_Source (V);
   end Select_Scope;

   procedure Set_Focus (V : in out View_State; P : Pane) is
   begin
      V.Focus := P;
      if P /= History_Pane then
         V.Follows := P;
      end if;
   end Set_Focus;

   procedure Mark_Base (V : in out View_State; Name : Text) is
   begin
      V.Base := Name;
      V.Base_Choice := Explicit_Base;
      Forget_Source (V);
   end Mark_Base;

   procedure Toggle_Base (V : in out View_State) is
   begin
      V.Base_Choice :=
        (if V.Base_Choice = No_Base then Parent_Base else No_Base);
      V.Base := To_Text ("");
      Forget_Source (V);
   end Toggle_Base;

   procedure Blink (V : in out View_State) is
   begin
      V.Side := (if V.Side = Base then Target else Base);
      Forget_Source (V);
   end Blink;

   procedure Unify (V : in out View_State) is
   begin
      V.Side := Both;
      Forget_Source (V);
   end Unify;

   procedure Cycle_Tree (V : in out View_State) is
   begin
      V.Visibility :=
        (if V.Visibility = Tree_Visibility'Last
         then Tree_Visibility'First
         else Tree_Visibility'Succ (V.Visibility));
      V.Selected (Tree_Pane) := 1;
   end Cycle_Tree;

   procedure Toggle_Folds (V : in out View_State) is
   begin
      V.Unfolded := not V.Unfolded;
      V.Expanded_Count := 0;
   end Toggle_Folds;

   procedure Expand (V : in out View_State; Fold : Natural) is
   begin
      if not Is_Expanded (V, Fold) and then V.Expanded_Count < Max_Folds then
         V.Expanded_Count := V.Expanded_Count + 1;
         V.Expanded (V.Expanded_Count) := Fold;
      end if;
   end Expand;

   function Review_Rank (Path : String) return Review_Rank_Value is
      function Ends_With (Suffix : String) return Boolean
      is (Path'Length >= Suffix'Length
          and then Path (Path'Last - (Suffix'Length - 1) .. Path'Last)
                   = Suffix)
      with Pre => Suffix'Length > 0;

      --  Whether the component or file name starting at First is about
      --  tests: it begins with "test", or carries a "_test" suffix before
      --  its extension.
      function Names_Test (First : Positive) return Boolean
      with Pre => First in Path'Range
      is
      begin
         if Path'Last - First >= 3
           and then (Path (First .. First + 3) = "test"
                     or else Path (First .. First + 3) = "Test")
         then
            return True;
         end if;
         for I in First .. Path'Last loop
            exit when Path (I) = '/';
            if Path'Last - I >= 4 and then Path (I .. I + 4) = "_test" then
               return True;
            end if;
         end loop;
         return False;
      end Names_Test;
   begin
      if Path'Length = 0 then
         return 1;
      end if;
      for I in Path'Range loop
         if (I = Path'First or else Path (I - 1) = '/') and then Names_Test (I)
         then
            return 2;
         end if;
      end loop;
      if Ends_With (".ads")
        or else Ends_With (".h")
        or else Ends_With (".hh")
        or else Ends_With (".hpp")
        or else Ends_With (".hxx")
        or else Ends_With (".mli")
        or else Ends_With (".pyi")
      then
         return 0;
      end if;
      return 1;
   end Review_Rank;

   procedure Append
     (Items : in out Locations; Count : in out Natural; V : View_State)
   with Pre => Count <= Stack_Capacity, Post => Count in 1 .. Stack_Capacity
   is
   begin
      if Count = Stack_Capacity then
         for I in 1 .. Stack_Capacity - 1 loop
            Items (I) := Items (I + 1);
         end loop;
      else
         Count := Count + 1;
      end if;
      Items (Count) := V;
   end Append;

   procedure Push (N : in out Navigation; V : View_State) is
   begin
      Append (N.Past, N.Past_Count, V);
      N.Future_Count := 0;
   end Push;
   procedure Back (N : in out Navigation; V : in out View_State) is
   begin
      if N.Past_Count > 0 then
         Append (N.Future, N.Future_Count, V);
         V := N.Past (N.Past_Count);
         N.Past_Count := N.Past_Count - 1;
      end if;
   end Back;
   procedure Forward (N : in out Navigation; V : in out View_State) is
   begin
      if N.Future_Count > 0 then
         Append (N.Past, N.Past_Count, V);
         V := N.Future (N.Future_Count);
         N.Future_Count := N.Future_Count - 1;
      end if;
   end Forward;
   function Can_Back (N : Navigation) return Boolean
   is (N.Past_Count > 0);
   function Can_Forward (N : Navigation) return Boolean
   is (N.Future_Count > 0);

   function In_Context
     (Line, First, Count : Natural; Context : Natural := 3) return Boolean is
   begin
      if Line < First then
         return First - Line <= Context;
      else
         return
           Line - First < Count
           or else Line - First - Natural'Min (Line - First, Count) <= Context;
      end if;
   end In_Context;
end Git_View_Model;
