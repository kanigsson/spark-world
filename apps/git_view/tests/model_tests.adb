with Ada.Text_IO;
with Git_View_Model; use Git_View_Model;
with Tui.Pager.Engine;
use type Tui.Pager.Engine.Instance;

procedure Model_Tests is
   V, Saved : View_State;
   N        : Navigation;
begin
   V.Snapshot := To_Text ("first");
   Mark_Base (V, To_Text ("base"));
   pragma Assert (V.Base_Choice = Explicit_Base);
   V.Scope := To_Text ("src/file.adb");
   V.Repository_Search := To_Text ("needle");
   V.Side := Base;
   V.Cursor_Origin := To_Text ("first");
   V.Cursor_Line := 42;
   V.Focus := Source_Pane;
   V.Selected := (2, 4, 8);
   Tui.Pager.Engine.Resize (V.Views (Source_Pane), 12, 30, 200);
   Tui.Pager.Engine.Go_To_Line (V.Views (Source_Pane), 84, 200);
   Tui.Pager.Engine.Set_Pattern (V.Views (Source_Pane), [97, 98]);
   Saved := V;
   Push (N, V);

   --  Moving along the revision axis keeps the path, the position, the
   --  base the reader chose and the source viewport.
   Select_Snapshot (V, To_Text ("second"));
   pragma Assert (V.Scope = Saved.Scope and then V.Cursor_Line = 42);
   pragma Assert (V.Base_Choice = Explicit_Base and then V.Base = Saved.Base);
   pragma Assert (V.Views (Source_Pane) = Saved.Views (Source_Pane));
   pragma Assert (V.Repository_Search.Last = 0);
   pragma Assert (V.Reseed, "a history of the tree does not follow the file");
   Back (N, V);
   pragma Assert (V = Saved);
   Forward (N, V);
   pragma Assert (V.Snapshot = To_Text ("second"));
   Back (N, V);
   Push (N, V);
   pragma Assert (not Can_Forward (N));
   for I in 1 .. 140 loop
      V.Scope := To_Text (I'Image);
      Push (N, V);
   end loop;
   for I in reverse 13 .. 140 loop
      Back (N, V);
      pragma Assert (V.Scope = To_Text (I'Image));
   end loop;
   pragma Assert (not Can_Back (N));

   --  The history follows the pane last entered: the file in the source,
   --  the subtree in the tree, and it stays put while the history itself
   --  has the keyboard.
   V.Scope := To_Text ("src/file.adb");
   V.Directory := To_Text ("src/");
   Set_Focus (V, Tree_Pane);
   pragma Assert (Timeline (V) = "src/");
   Set_Focus (V, Source_Pane);
   pragma Assert (Timeline (V) = "src/file.adb");
   Set_Focus (V, History_Pane);
   pragma Assert (Timeline (V) = "src/file.adb");
   Select_Snapshot (V, To_Text ("third"));
   pragma Assert (not V.Reseed, "a history of the file keeps the file");
   V.Range_Origin := To_Text ("third");
   V.Range_First := 3;
   V.Range_Last := 7;
   pragma Assert (Has_Range (V));
   Set_Focus (V, Tree_Pane);
   pragma Assert (not Has_Range (V) and then Timeline (V) = "src/");
   Set_Focus (V, Source_Pane);
   pragma Assert (Has_Range (V), "a range survives a visit to the tree");
   Select_Scope (V, To_Text ("src/other.adb"));
   pragma Assert (not Has_Range (V) and then V.Cursor_Line = 0);
   V.Scope := To_Text (Message_Row);
   pragma Assert (Timeline (V) = "", "the message has no history of its own");

   --  Plain browsing and the automatic base alternate; clearing a marked
   --  base is plain browsing.
   Mark_Base (V, To_Text ("v1"));
   Toggle_Base (V);
   pragma Assert (V.Base_Choice = No_Base and then V.Base.Last = 0);
   Toggle_Base (V);
   pragma Assert (V.Base_Choice = Parent_Base);

   --  Blinking flips between the endpoints; unifying interleaves them.
   V.Side := Both;
   Blink (V);
   pragma Assert (V.Side = Base);
   Blink (V);
   pragma Assert (V.Side = Target);
   Blink (V);
   pragma Assert (V.Side = Base);
   Unify (V);
   pragma Assert (V.Side = Both);

   Expand (V, 12);
   Expand (V, 12);
   pragma Assert (V.Expanded_Count = 1 and then Is_Expanded (V, 12));
   pragma Assert (not Is_Expanded (V, 13));
   for I in 1 .. Max_Folds + 4 loop
      Expand (V, 100 + I);
   end loop;
   pragma Assert (V.Expanded_Count = Max_Folds);
   Toggle_Folds (V);
   pragma Assert (V.Unfolded and then Is_Expanded (V, 7));
   Blink (V);
   pragma Assert (V.Expanded_Count = 0);

   pragma Assert (Review_Rank ("src/pkg.ads") = 0);
   pragma Assert (Review_Rank ("include/api.h") = 0);
   pragma Assert (Review_Rank ("src/pkg.adb") = 1);
   pragma Assert (Review_Rank ("README.md") = 1);
   pragma Assert (Review_Rank ("src/latest.adb") = 1);
   pragma Assert (Review_Rank ("tests/model_tests.adb") = 2);
   pragma Assert (Review_Rank ("src/parser_test.adb") = 2);
   pragma Assert (Review_Rank ("testsuite/x.ads") = 2);
   pragma Assert (Review_Rank ("") = 1);

   pragma Assert (Is_File ("a/b.adb") and then not Is_File ("a/"));
   pragma Assert (not Is_File (Message_Row) and then not Is_File (""));
   pragma Assert (Deletion_Anchor (0, 0) = 1);
   pragma Assert (Deletion_Anchor (8, 0) = 9);
   pragma Assert (Deletion_Anchor (8, 2) = 8);
   pragma Assert (In_Range (Natural'Last, Natural'Last, 1));
   pragma Assert (not In_Range (0, 1, Natural'Last));
   pragma Assert (In_Context (Natural'Last, Natural'Last - 1, 1));
   Ada.Text_IO.Put_Line ("model tests passed");
end Model_Tests;
