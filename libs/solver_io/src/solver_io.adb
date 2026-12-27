with Ada.Environment_Variables; use Ada.Environment_Variables;
with Ada.Integer_Text_IO;
with Ada.Real_Time;             use Ada.Real_Time;
with Ada.Text_IO;               use Ada.Text_IO;
with Ada.Unchecked_Deallocation;
with GNAT.OS_Lib;

package body Solver_IO is
   package OS renames GNAT.OS_Lib;
   use type OS.File_Descriptor;
   use type OS.String_Access;
   type Proof_Access is access Proofs.Certificate;
   procedure Free is new
     Ada.Unchecked_Deallocation (Proofs.Certificate, Proof_Access);

   function Produce (Name : String) return Boolean is
      Program : OS.String_Access := OS.Locate_Exec_On_Path ("timeout");
      Args    : OS.Argument_List :=
        [new String'("-k"),
         new String'("1"),
         new String'("--"),
         new String'(Value ("SPARK_PROVER_TIMEOUT", "30")),
         new String'(Value ("SPARK_PROVER", "spark-prover")),
         new String'(Name)];
      Status  : Integer := -1;
   begin
      --  A producer cannot print an unchecked verdict on our stdout.
      if Program /= null then
         OS.Spawn (Program.all, Args, OS.Standerr, Status);
      end if;
      OS.Free (Program);
      for Arg of Args loop
         OS.Free (Arg);
      end loop;
      return Status = 0;
   end Produce;

   procedure Run
     (L            : Literal_Array;
      E            : End_Array;
      Claim        : out Verdict;
      Model        : out Assignment;
      Accepted     : out Boolean;
      Write_Theory : access procedure (File : Ada.Text_IO.File_Type) := null;
      Validate     :
        access procedure
          (Result   : Verdict;
           M        : Assignment;
           Extended : Literal_Array;
           Bounds   : End_Array;
           Proof    : Proofs.Certificate;
           OK       : out Boolean) := null)
   is
      Name  : OS.String_Access;
      FD    : OS.File_Descriptor;
      File  : File_Type;
      Proof : Proof_Access;
      Stats : constant Boolean := Exists ("SPARK_PROVER_STATS");

      procedure Cleanup is
         Removed : Boolean;
      begin
         Free (Proof);
         if Is_Open (File) then
            Close (File);
         end if;
         if Name /= null then
            OS.Delete_File (Name.all, Removed);
            OS.Free (Name);
         end if;
      end Cleanup;

      function Read return Integer is
         I : Integer;
      begin
         Ada.Integer_Text_IO.Get (File, I);
         return I;
      end Read;

      function Read_Literal return Literal is
         X : constant Integer := Read;
      begin
         if X = 0 or else X not in -Model'Last .. Model'Last then
            raise Data_Error;
         end if;
         return X;
      end Read_Literal;

      procedure Verify (A : Literal_Array; B : End_Array) is
         Start_Time : constant Time := Clock;
      begin
         if not End_Of_File (File) then
            raise Data_Error;
         end if;
         if Validate /= null then
            Validate (Claim, Model, A, B, Proof.all, Accepted);
         elsif Write_Theory = null then
            Accepted := Proofs.Accepted (L, E, Claim, Model, Proof.all);
         end if;
         if Stats then
            Put_Line
              (Standard_Error,
               "check_s=" & To_Duration (Clock - Start_Time)'Image);
         end if;
      end Verify;

      procedure Read_Proof
        (A : Literal_Array; B : End_Array; Size, Steps, Count : Natural) is
      begin
         Proof := new Proofs.Certificate (Size, Steps, Count);
         for X of Proof.Literals loop
            X := Read_Literal;
         end loop;
         for X of Proof.Ends loop
            X := Read;
         end loop;
         for X of Proof.Hints loop
            X := Read;
         end loop;
         for X of Proof.Last loop
            X := Read;
         end loop;
         Verify (A, B);
      end Read_Proof;

      procedure Refutation is
         Rows  : constant Natural := Read;
         Extra : constant Natural := Read;
         Size  : constant Natural := Read;
         Steps : constant Natural := Read;
         Count : constant Natural := Read;
      begin
         if Rows > Max_Clauses - E'Last
           or else Extra > Max_Literals - L'Last
           or else Size > Max_Literals
           or else Steps > Max_Clauses
           or else Count > Max_Literals
           or else (Write_Theory = null and then Rows /= 0)
           or else (Rows = 0 and then Extra /= 0)
         then
            raise Data_Error;
         end if;
         if Rows = 0 then
            Read_Proof (L, E, Size, Steps, Count);
            return;
         end if;
         declare
            A    : Literal_Array (1 .. L'Last + Extra);
            B    : End_Array (1 .. E'Last + Rows);
            Last : Natural := L'Last;
         begin
            A (L'Range) := L;
            B (E'Range) := E;
            for I in E'Last + 1 .. B'Last loop
               for J in 1 .. Natural'(Read) loop
                  Last := Last + 1;
                  A (Last) := Read_Literal;
               end loop;
               B (I) := Last;
            end loop;
            if Last /= A'Last then
               raise Data_Error;
            end if;
            Read_Proof (A, B, Size, Steps, Count);
         end;
      end Refutation;
   begin
      Accepted := False;
      Model := [others => False];
      Claim := Satisfiable;
      OS.Create_Temp_File (FD, Name);
      if FD = OS.Invalid_FD then
         return;
      end if;
      OS.Close (FD);
      Open (File, Out_File, Name.all);
      Put_Line (File, Model'Last'Image & E'Last'Image);
      for I in E'Range loop
         for J in Start (E, I) .. E (I) loop
            Put (File, L (J)'Image & " ");
         end loop;
         Put_Line (File, "0");
      end loop;
      if Write_Theory /= null then
         Put_Line (File, "theory");
         Write_Theory (File);
      end if;
      Close (File);
      if Produce (Name.all) then
         Open (File, In_File, Name.all);
         case Read is
            when 10     =>
               for I in Model'Range loop
                  declare
                     X : constant Literal := Read_Literal;
                  begin
                     if abs X /= I then
                        raise Data_Error;
                     end if;
                     Model (I) := X > 0;
                  end;
               end loop;
               if Read /= 0 then
                  raise Data_Error;
               end if;
               Proof := new Proofs.Certificate (0, 0, 0);
               Verify (L, E);

            when 20     =>
               Claim := Unsatisfiable;
               Refutation;

            when others =>
               null;
         end case;
      end if;
      Cleanup;
   exception
      when others =>
         Accepted := False;
         Cleanup;
   end Run;
end Solver_IO;
