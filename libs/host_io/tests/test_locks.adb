with Host_IO;             use Host_IO;
with Host_IO.Files.Locks; use Host_IO.Files.Locks;
with Test_Checks;         use Test_Checks;

procedure Test_Locks is
   A, B, C : Lock;
   R       : Status;
begin
   Acquire (A, "lock", Shared, R);
   Check (R = Ok and then Held (A) = Shared);
   Acquire (B, "lock", Shared, R);
   Check (R = Ok);
   Acquire (C, "lock", Exclusive, R);
   Check (R = Would_Block and then Reclaimed (C));
   Release (A, R);
   Check (R = Ok and then Reclaimed (A));
   Release (B, R);
   Check (R = Ok);
   Acquire (C, "lock", Exclusive, R, Wait => True);
   Check (R = Ok and then Held (C) = Exclusive);
   Acquire (A, "lock", Shared, R);
   Check (R = Would_Block and then Reclaimed (A));
   Release (C, R);
   Check (R = Ok);
   Acquire (A, "link", Shared, R);
   Check (R = Wrong_Kind and then Reclaimed (A));
end Test_Locks;
