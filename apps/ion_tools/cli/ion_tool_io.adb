with Ada.Text_IO;
with Ion.Text;
with Ion.Binary;

package body Ion_Tool_IO is
   use Ion;
   procedure Diagnostic (Tool, Message : String) is
      Buffer : String (1 .. 16_384) := [others => ' '];
      Used   : Natural := 0;
      St     : Status_Type := OK;
   begin
      Text.Quoted (Message, '"', Buffer, Used, St, Byte_Mode => True);
      Ada.Text_IO.Put_Line
        (Ada.Text_IO.Standard_Error,
         Tool
         & ": "
         & (if St = OK and Used >= 2
            then Buffer (2 .. Used - 1)
            else "diagnostic exceeds display limit"));
   end Diagnostic;
   procedure Send (Data : String) is
      Done  : Natural := 0;
      Count : Integer;
   begin
      while Done < Data'Length loop
         Count :=
           GNAT.OS_Lib.Write
             (GNAT.OS_Lib.Standout,
              Data (Data'First + Done)'Address,
              Data'Length - Done);
         if Count > 0 then
            Done := Done + Count;
         elsif GNAT.OS_Lib.Errno = 4 then
            null;
         elsif GNAT.OS_Lib.Errno = 32 then
            raise Broken_Pipe;
         else
            raise IO_Error with "cannot write stdout";
         end if;
      end loop;
   end Send;
   procedure Emit (Data : String; Table : Symbols.Table) is
      B  : String (1 .. 1_048_576) := [others => ' '];
      N  : Natural := 0;
      St : Status_Type := OK;
   begin
      Symbols.Write_Table (Table, B, N, St);
      if St /= OK then
         raise IO_Error with "RESOURCE_LIMIT: symbol table";
      end if;
      Send (Version_Marker);
      Send (B (1 .. N));
      Send (Data);
   end Emit;
   procedure Read_Value
     (FD     : GNAT.OS_Lib.File_Descriptor;
      Buffer : in out String;
      R      : in out Reader.State;
      D      : out Documents.Document;
      Used   : out Natural;
      EOF    : out Boolean;
      Status : out Status_Type)
   is
      Required : Natural;
      N        : Integer;
      E        : Binary.Event;
   begin
      D := (others => <>);
      EOF := False;
      Status := OK;
      loop
         Used := 0;
         Required := 1;
         loop
            if Required > Buffer'Length then
               Status := Resource_Limit;
               return;
            end if;
            N :=
              GNAT.OS_Lib.Read
                (FD,
                 Buffer (Buffer'First + Used)'Address,
                 Natural'Min (65_536, Required - Used));
            if N < 0 then
               if GNAT.OS_Lib.Errno /= 4 then
                  raise IO_Error with "cannot read stdin";
               end if;
            elsif N = 0 then
               if Used = 0 then
                  EOF := True;
                  return;
               else
                  Status := Invalid_Data;
                  return;
               end if;
            else
               Used := Used + N;
               Binary.Encoded_Length
                 (Buffer (Buffer'First .. Buffer'First + Used - 1),
                  Required,
                  Status);
               if Status = Need_Input then
                  Required := Used + 1;
               elsif Status /= OK then
                  return;
               elsif Required = Used then
                  exit;
               end if;
            end if;
         end loop;
         Reader.Next
           (Buffer (Buffer'First .. Buffer'First + Used - 1), R, E, Status);
         if Status = OK then
            loop
               Reader.Next
                 (Buffer (Buffer'First .. Buffer'First + Used - 1),
                  R,
                  E,
                  Status);
               exit when Status /= OK;
            end loop;
            if Status /= End_Stream then
               return;
            end if;
            Documents.Read
              (Buffer (Buffer'First .. Buffer'First + Used - 1),
               R.Symbol_Table,
               D,
               Status,
               Unique_Fields => True);
            if Status = OK then
               Reader.Refill (R);
            end if;
            return;
         elsif Status /= End_Stream then
            return;
         end if;
         Reader.Refill (R);
         Status := OK;
      end loop;
   end Read_Value;
end Ion_Tool_IO;
