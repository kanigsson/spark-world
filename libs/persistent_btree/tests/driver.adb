with Pair_Client;
with Ada.Command_Line; use Ada.Command_Line;
with Ada.Text_IO;
with B_Plus_Trees;     use B_Plus_Trees;
with B_Plus_Trees.Files;

procedure Driver is
   package Text renames Ada.Text_IO;
   package Numbers is new Text.Modular_IO (Key);
   Action    : constant String := Argument (1);
   Path      : constant String := Argument (2);
   OK, Found : Boolean;
   M         : Map;
   Op        : Character;
   K, V      : Key;
   N         : Count;
   Status    : Outcome;
begin
   if Action = "create" then
      Files.Create (Path, OK);
   else
      Files.Open (Path, OK);
   end if;
   if not OK then
      pragma Assert (not Files.Is_Open);
      Set_Exit_Status (Failure);
      return;
   end if;
   M := Contents (Files.Snapshot);
   if Action = "pair" then
      Pair_Client.Update_Pair (1, Length (M), 100, 200, OK);
      pragma Assert (OK);
   elsif Action = "dump" then
      Text.Put_Line (Height (Files.Snapshot)'Image);
      for I in 1 .. Length (M) loop
         Text.Put_Line (Item (M, I).K'Image & Item (M, I).V'Image);
      end loop;
   else
      while not Text.End_Of_File loop
         Text.Get (Op);
         Numbers.Get (K);
         case Op is
            when '+'    =>
               Numbers.Get (V);
               Put (M, K, V, Status, N);
               Text.Put_Line (Status'Image & N'Image);

            when '-'    =>
               Delete (M, K, Found, N);
               Text.Put_Line (Found'Image & N'Image);

            when '?'    =>
               Files.Find (K, Found, V, N);
               Text.Put_Line (Found'Image & N'Image & V'Image);

            when others =>
               raise Program_Error;
         end case;
         Text.Skip_Line;
      end loop;
      if Action = "commit" then
         Files.Commit (M, OK);
         if not OK then
            pragma Assert (not Files.Is_Open);
            Set_Exit_Status (Failure);
            return;
         end if;
         pragma Assert (Contents (Files.Snapshot) = M);
      end if;
   end if;
   Files.Close;
end Driver;
