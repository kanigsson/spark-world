with Host_IO;             use Host_IO;
with Host_IO.Directories; use Host_IO.Directories;
with Host_IO.Metadata;    use Host_IO.Metadata;
with Test_Checks;         use Test_Checks;

procedure Test_Directories is
   D              : Cursor;
   R              : Status;
   Name           : String (Integer'Last - 1 .. Integer'Last) := "##";
   N              : Natural;
   Seen, Stop_Now : Boolean := False;
   procedure Visit
     (Path : String; Level : Depth; Item : Info; Stop : out Boolean) is
   begin
      Stop := Stop_Now;
      if Path = "tree/sub/leaf" then
         Seen := True;
         Check (Level = 2 and then Item.Form = Regular_File);
      elsif Path = "tree/cycle" then
         Check (Level = 1 and then Item.Form = Symbolic_Link);
      else
         Check
           (Level = 1
            and then (Path = "tree/sub" or else Path = "tree/.hidden"));
      end if;
   end Visit;
begin
   Open (D, "treelink/", R);
   Check (R = Wrong_Kind and then Reclaimed (D));
   Open (D, "tree/sub", R);
   Check (R = Ok);
   Next (D, True, Name, N, R);
   Check (R = No_Space and then N = 4 and then Name = "##");
   Next (D, True, Name, N, R);
   Check (R = End_Of_Input and then N = 0);
   Close (D, R);
   Check (R = Ok and then Reclaimed (D));
   Walk ("tree", 1, 2, False, Visit'Access, N, R);
   Check (R = Ok and then N = 2 and then not Seen);
   Walk ("tree", 64, 4, True, Visit'Access, N, R);
   Check (R = Ok and then N = 4 and then Seen);
   Walk ("tree", 2, 1, False, Visit'Access, N, R);
   Check (R = Limit_Exceeded and then N = 1);
   Walk ("tree", 2, 0, False, Visit'Access, N, R);
   Check (R = Limit_Exceeded and then N = 0);
   Stop_Now := True;
   Walk ("tree", 2, 4, True, Visit'Access, N, R);
   Check (R = Stopped and then N = 1);
end Test_Directories;
