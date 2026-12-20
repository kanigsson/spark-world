with Host_IO;       use Host_IO;
with Host_IO.Files; use Host_IO.Files;
with Test_Checks;   use Test_Checks;

procedure Test_Files is
   F, Other : File;
   R        : Status;
begin
   Check (Reclaimed (F));
   Open (F, "absent", Read_Only, R);
   Check (R = Missing and then Reclaimed (F));
   Create (F, "", R);
   Check (R = Invalid_Name and then Reclaimed (F));
   Create (F, "name" & ASCII.NUL & "suffix", R);
   Check (R = Invalid_Name and then Reclaimed (F));
   Create (F, "name", R);
   Check (R = Ok and then Access_Mode (F) = Read_Write);
   Create (Other, "name", R);
   Check (R = Already_Exists and then Reclaimed (Other));
   Close (F, R);
   Check (R = Ok and then Reclaimed (F));
   Open (F, "name", Read_Only, R);
   Check (R = Ok and then Access_Mode (F) = Read_Only);
   Close (F, R);
   Check (R = Ok and then Reclaimed (F));
end Test_Files;
