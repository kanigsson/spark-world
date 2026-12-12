with GNAT.OS_Lib;
with System;

separate (B_Plus_Trees.Files)
package body IO
  with SPARK_Mode => Off
is
   package OS renames GNAT.OS_Lib;

   --  Linux, native byte order. Reserve the first block for the selector.
   --  Each bank has a block of metadata followed by packed leaf records.
   Block     : constant := 4096;
   Row_Bytes : constant := Capacity * 8;
   subtype Byte is Interfaces.Unsigned_8;
   use type Byte;
   pragma
     Compile_Time_Error
       (Rows'Size /= Row_Bytes * 8
          or Header'Size > Block * 8
          or Header'Size /= 32 * (2 + Page'Last + Fanout),
        "unsupported tree layout");

   function Offset (Bank : Boolean) return Long_Integer
   is (if Bank then 2 * Block + Row_Bytes else Block);

   function Pread
     (FD : Integer; Data : System.Address; Size, Pos : Long_Integer)
      return Long_Integer
   with Import, Convention => C, External_Name => "pread";
   function Pwrite
     (FD : Integer; Data : System.Address; Size, Pos : Long_Integer)
      return Long_Integer
   with Import, Convention => C, External_Name => "pwrite";
   function Fsync (FD : Integer) return Integer
   with Import, Convention => C, External_Name => "fsync";
   function Flock (FD, Operation : Integer) return Integer
   with Import, Convention => C, External_Name => "flock";
   Exclusive_Nonblocking : constant := 2 + 4;

   procedure Disconnect is
   begin
      OS.Close (OS.File_Descriptor (D.FD));
      D.FD := -1;
   end Disconnect;

   procedure Write_Leaves (Bank : Boolean; Data : Rows; OK : out Boolean) is
   begin
      D.Synced := False;
      OK :=
        Pwrite (D.FD, Data'Address, Row_Bytes, Offset (Bank) + Block)
        = Row_Bytes;
      if OK then
         D.Banks (Bank).Leaves.Data := Data;
      else
         Disconnect;
      end if;
   end Write_Leaves;

   procedure Write_Index (Bank : Boolean; T : Tree; OK : out Boolean) is
      H : constant Header := Encode (T);
   begin
      D.Synced := False;
      OK := Pwrite (D.FD, H'Address, H'Size / 8, Offset (Bank)) = H'Size / 8;
      if OK then
         D.Banks (Bank) := Decode (H, D.Banks (Bank).Leaves.Data);
      else
         Disconnect;
      end if;
   end Write_Index;

   procedure Flush (OK : out Boolean) is
   begin
      OK := Fsync (D.FD) = 0;
      D.Synced := OK;
      if not OK then
         Disconnect;
      end if;
   end Flush;

   procedure Publish (Bank : Boolean; OK : out Boolean) is
      Marker : constant Byte := Boolean'Pos (Bank);
   begin
      OK := Pwrite (D.FD, Marker'Address, 1, 0) = 1;
      if OK then
         D.Active := Bank;
         Flush (OK);
      else
         Disconnect;
      end if;
   end Publish;

   procedure Load (OK : out Boolean) is
      Marker : Byte := 0;
      H      : Header := (0, 0, (others => 0), (others => 0));
   begin
      OK := False;
      if Pread (D.FD, Marker'Address, 1, 0) /= 1 or else Marker > 1 then
         return;
      end if;
      D.Active := Marker = 1;
      declare
         T    : Tree renames D.Banks (D.Active);
         Base : constant Long_Integer := Offset (D.Active);
      begin
         if Pread (D.FD, H'Address, H'Size / 8, Base) /= H'Size / 8
           or else not Recognized (H)
           or else Pread (D.FD, T.Leaves.Data'Address, Row_Bytes, Base + Block)
                   /= Row_Bytes
         then
            return;
         end if;
         T := Decode (H, T.Leaves.Data);
         OK := True;
      end;
   end Load;

   procedure Connect (Path : String; New_File : Boolean; OK : out Boolean) is
   begin
      OK := False;
      if (for some C of Path => C = ASCII.NUL) then
         return;
      end if;
      D.FD :=
        Integer
          (if New_File
           then OS.Create_New_File (Path, OS.Binary)
           else OS.Open_Read_Write (Path, OS.Binary));
      if not Is_Open then
         return;
      elsif Flock (D.FD, Exclusive_Nonblocking) /= 0 then
         Disconnect;
         return;
      end if;
      if New_File then
         declare
            Empty : constant Tree := (others => <>);
         begin
            Write_Leaves (False, Empty.Leaves.Data, OK);
            if OK then
               Write_Index (False, Empty, OK);
            end if;
            if OK then
               Flush (OK);
            end if;
            if OK then
               Publish (False, OK);
            end if;
         end;
      else
         --  A previous process could have died between writing the selector
         --  and syncing it. Stabilize it before permitting reuse of a bank.
         Flush (OK);
         if OK then
            Load (OK);
            if not OK then
               Disconnect;
            end if;
         end if;
      end if;
   end Connect;
end IO;
