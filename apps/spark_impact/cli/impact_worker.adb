with Ada.Text_IO;         use Ada.Text_IO;
with Ada.Integer_Text_IO; use Ada.Integer_Text_IO;
with Directed_Graphs;     use Directed_Graphs;
with Impact_Plans;        use Impact_Plans;

--  The front end supplies dense IDs. Keep names and Git paths out of this
--  protocol. Each request and response occupies one line.

procedure Impact_Worker is
   procedure Run (N, M : Size) is
      Input   : Edge_Array (1 .. M);
      Changed : Seeds (1 .. N);
      G       : Graph (N, M);
      Work    : Workspace (N);
      Order   : Vertex_Order (1 .. N);
      Plan    : Decisions (1 .. N);
      Path    : Edge_Path (1 .. N) := (others => 1);
      Used    : Size;
      Root    : Vertex_Id;
      Flag    : Integer range 0 .. 1;
   begin
      for Seed of Changed loop
         Get (Flag);
         Seed := Flag = 1;
      end loop;
      for E of Input loop
         Get (E.Source);
         Get (E.Target);
         if E.Source > N or E.Target > N then
            raise Data_Error;
         end if;
      end loop;
      Skip_Line;
      Build (G, Input);
      Schedule (G, Changed, Work, Order, Plan, Path, Used);
      if Used /= 0 then
         Put ("cycle");
         for Id of Path (1 .. Used) loop
            Put (Input (Id).Source'Image);
         end loop;
         Put (Input (Path (Used)).Target'Image);
      else
         Put ("plan");
         for V of Order loop
            if Plan (V).Rebuild then
               Explain (G, Changed, Order, Plan, V, Path, Used, Root);
               for Id of Path (1 .. Used) loop
                  Put (Input (Id).Source'Image);
               end loop;
               Put (Root'Image);
               Put (" 0");
            end if;
         end loop;
      end if;
      New_Line;
   end Run;

   N : Size range 0 .. 4096;
   M : Size range 0 .. 65_536;
begin
   while not End_Of_File loop
      Get (N);
      Get (M);
      Run (N, M);
   end loop;
end Impact_Worker;
