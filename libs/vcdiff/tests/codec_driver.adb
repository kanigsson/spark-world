with Ada.Command_Line; use Ada.Command_Line;
with Ada.Real_Time;    use Ada.Real_Time;
with Ada.Streams.Stream_IO;
with Ada.Text_IO;
with Ada.Strings.Fixed;
with Suffixes.Arrays;
with VCDIFF;           use VCDIFF;

procedure Codec_Driver is
   package IO renames Ada.Streams.Stream_IO;
   function Load (Path : String) return String is
      F : IO.File_Type;
   begin
      IO.Open (F, IO.In_File, Path);
      return S : String (1 .. Natural (IO.Size (F))) do
         String'Read (IO.Stream (F), S);
         IO.Close (F);
      end return;
   end Load;
   procedure Save (Path, S : String) is
      F : IO.File_Type;
   begin
      IO.Create (F, IO.Out_File, Path);
      String'Write (IO.Stream (F), S);
      IO.Close (F);
   end Save;
   procedure Print_Peak is
      F : Ada.Text_IO.File_Type;
   begin
      Ada.Text_IO.Open (F, Ada.Text_IO.In_File, "/proc/self/status");
      while not Ada.Text_IO.End_Of_File (F) loop
         declare
            Line : constant String := Ada.Text_IO.Get_Line (F);
         begin
            if Ada.Strings.Fixed.Index (Line, "VmHWM:") = 1 then
               Ada.Text_IO.Put_Line (Line);
               exit;
            end if;
         end;
      end loop;
      Ada.Text_IO.Close (F);
   end Print_Peak;
   Source : constant String := Load (Argument (2));
   Input  : constant String :=
     (if Argument (1) = "index" then "" else Load (Argument (3)));
begin
   if Argument (1) = "index" then
      declare
         SA : constant Suffixes.Arrays.Positions :=
           Suffixes.Arrays.Suffix_Array (Source);
      begin
         Ada.Text_IO.Put_Line (SA'Length'Image);
         Print_Peak;
      end;
   elsif Argument (1) in "encode" | "encode-workspace" | "one-shot" then
      declare
         --  Keep the caller's output buffer off the primary stack so the
         --  index-construction measurement reflects the sorting routine.
         type Storage is access String;
         Buf   : constant Storage :=
           new String (1 .. Size_Bound (Input'Length));
         Start : constant Time := Clock;
         First : Positive;
      begin
         if Argument (1) = "one-shot" then
            Make_Patch (Source, Input, Buf.all, First);
            Ada.Text_IO.Put_Line
              ("total_s=" & Duration'Image (To_Duration (Clock - Start)));
         elsif Argument (1) = "encode-workspace" then
            declare
               use Suffixes.Arrays;
               package Buffers is new Workspace_For (Source'Length);
               type Work_Access is access Buffers.Storage;
               type Index_Access is access Positions;
               Work    : constant Work_Access := new Buffers.Storage;
               Index   : constant Index_Access :=
                 new Positions (1 .. Source'Length);
               Indexed : Time;
            begin
               Suffix_Array (Source, Work.all, Index.all);
               Indexed := Clock;
               Make_Patch_Indexed (Source, Input, Index.all, Buf.all, First);
               Ada.Text_IO.Put_Line
                 ("index_s="
                  & Duration'Image (To_Duration (Indexed - Start))
                  & " encode_s="
                  & Duration'Image (To_Duration (Clock - Indexed)));
            end;
         else
            declare
               SA      : constant Suffixes.Arrays.Positions :=
                 Suffixes.Arrays.Suffix_Array (Source);
               Indexed : constant Time := Clock;
            begin
               Make_Patch_Indexed (Source, Input, SA, Buf.all, First);
               Ada.Text_IO.Put_Line
                 ("index_s="
                  & Duration'Image (To_Duration (Indexed - Start))
                  & " encode_s="
                  & Duration'Image (To_Duration (Clock - Indexed)));
            end;
         end if;
         Save (Argument (4), Buf (First .. Buf'Last));
         if Argument_Count > 4 then
            Print_Peak;
         end if;
      end;
   elsif Argument (1) = "decode" then
      declare
         type Storage is access String;
         Buf    : constant Storage :=
           new String (1 .. Natural'Value (Argument (5)));
         Used   : Natural;
         Result : Status;
      begin
         Apply (Source, Input, Buf.all, Used, Result);
         if Result = VCDIFF.Success then
            Save (Argument (4), Buf (1 .. Used));
         else
            Ada.Text_IO.Put_Line (Result'Image);
            Set_Exit_Status (Failure);
         end if;
      end;
   else
      raise Program_Error with "expected encode or decode";
   end if;
end Codec_Driver;
