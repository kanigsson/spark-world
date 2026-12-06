with Interfaces;      use Interfaces;
with Suffixes.Arrays; use Suffixes.Arrays;
with Test_Checks;     use Test_Checks;

procedure Test_Workspace is
   N       : constant := 2**20;
   type Text_Access is access String;
   type Index_Access is access Positions;
   package Buffers is new Workspace_For (N);
   type Work_Access is access Buffers.Storage;
   Source  : constant Text_Access := new String (1 .. N);
   Rows    : constant Index_Access := new Positions (1 .. N);
   Inverse : constant Index_Access := new Positions (1 .. N);
   Work    : constant Work_Access := new Buffers.Storage;
   State   : Unsigned_32 := 3284;
   type Corpus is (Random_Bytes, Alternating, Small_Alphabet);

   --  Check suffix order independently in linear time. Equal first bytes
   --  must be ordered by their tails, with the empty tail at rank zero.
   function Valid return Boolean is
      function Tail_Rank (P : Positive) return Natural
      is (if P = N then 0 else Inverse (P + 1));
   begin
      for R in Rows'Range loop
         if Rows (R) not in Source'Range then
            return False;
         end if;
         Inverse (Rows (R)) := R;
      end loop;
      for R in Rows'Range loop
         if Inverse (Rows (R)) /= R then
            return False;
         end if;
      end loop;
      for R in 2 .. N loop
         declare
            P : constant Positive := Rows (R - 1);
            Q : constant Positive := Rows (R);
         begin
            if Source (P) > Source (Q)
              or else (Source (P) = Source (Q)
                       and then Tail_Rank (P) >= Tail_Rank (Q))
            then
               return False;
            end if;
         end;
      end loop;
      return True;
   end Valid;
begin
   Start ("Caller-owned suffix workspace", Stop_On_Fail => True);
   for Pattern in Corpus loop
      for I in Source'Range loop
         State := 1664525 * State + 1013904223;
         Source (I) :=
           (case Pattern is
              when Random_Bytes   => Character'Val (Shift_Right (State, 24)),
              when Alternating    => Character'Val (I mod 2),
              when Small_Alphabet => Character'Val (Shift_Right (State, 30)));
      end loop;
      Suffix_Array (Source.all, Work.all, Rows.all);
      Check (Valid, Pattern'Image);
   end loop;
   Report;
end Test_Workspace;
