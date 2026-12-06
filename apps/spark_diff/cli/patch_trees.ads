package Patch_Trees is
   procedure Apply (Directory, Patch : String);
   Stale : exception;
   --  Re-read the regular file under the publication lock. Require exact
   --  whole-file equality before staging the replacement.
   procedure Replace_If (Directory, Name, Expected, Replacement : String);
end Patch_Trees;
