with Host_IO;          use Host_IO;
with Host_IO.Metadata; use Host_IO.Metadata;
with Host_IO.Files;
with Test_Checks;      use Test_Checks;

procedure Test_Metadata is
   Item : Info;
   R    : Status;
   F    : Files.File;
begin
   Inspect ("", False, Item, R);
   Check (R = Invalid_Name and then Item = Unknown);
   Inspect ("link/", False, Item, R);
   Check (R = Ok and then Item.Form = Symbolic_Link);
   Inspect ("link", True, Item, R);
   Check
     (R = Ok
      and then Item.Form = Regular_File
      and then Item.Size = 3
      and then Item.Permissions = 8#640#
      and then Item.Modified = 1_234_567);
   Inspect ("dangling", True, Item, R);
   Check (R = Missing and then Item = Unknown);
   Inspect ("dangling", False, Item, R);
   Check (R = Ok and then Item.Form = Symbolic_Link);
   Inspect ("sample/", False, Item, R);
   Check (R = Wrong_Kind and then Item = Unknown);
   Inspect (".", False, Item, R);
   Check (R = Ok and then Item.Form = Directory);
   Files.Open (F, "link", Files.Read_Only, R);
   Check (R = Wrong_Kind and then Files.Reclaimed (F));
   Files.Open (F, "treelink/", Files.Read_Only, R);
   Check (R = Wrong_Kind and then Files.Reclaimed (F));
   Files.Temporary (F, "treelink/", R);
   Check (R = Wrong_Kind and then Files.Reclaimed (F));
end Test_Metadata;
