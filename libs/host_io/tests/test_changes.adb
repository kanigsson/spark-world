with Host_IO;               use Host_IO;
with Host_IO.Files;         use Host_IO.Files;
with Host_IO.Files.Changes; use Host_IO.Files.Changes;
with Test_Checks;           use Test_Checks;

procedure Test_Changes is
   F : File;
   R : Status;
   N : Natural;
begin
   Create_Directory ("sandbox", R);
   Check (R = Ok);
   Create_Directory ("sandbox", R);
   Check (R = Already_Exists);
   Temporary (F, "sandbox", R);
   Check (R = Ok and then Writable (F));
   Write_All (F, "private", N, R);
   Check (R = Ok and then N = 7);
   Close (F, R);
   Check (R = Ok and then Reclaimed (F));
   Remove_Directory ("sandbox", R);
   Check (R = Ok);
   Temporary (F, "sandbox", R);
   Check (R = Missing and then Reclaimed (F));
   Rename ("name", "lines", R);
   Check (R = Already_Exists);
   Rename ("lines", "new" & ASCII.NUL, R);
   Check (R = Invalid_Name);
   Rename ("lines", "renamed", R);
   Check (R = Ok);
   Unlink ("renamed" & ASCII.NUL & "x", R);
   Check (R = Invalid_Name);
   Unlink ("renamed", R);
   Check (R = Ok);
   Unlink ("renamed", R);
   Check (R = Missing);
end Test_Changes;
