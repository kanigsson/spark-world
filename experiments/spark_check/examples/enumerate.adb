with Ada.Text_IO; use Ada.Text_IO;
with Ada.Assertions;
with Finite;      use Finite;

procedure Enumerate is
   procedure Print is
   begin
      Put_Line (X'Image & M'Image & Boolean'Pos (Ready)'Image);
   end Print;
begin
   for I in Small loop
      for C in Color loop
         for N in Counter loop
            Ready := True;
            X := 0;
            M := 0;
            Change (I, C, N);
            Print;
         end loop;
      end loop;
   end loop;
   for Op in 1 .. 4 loop
      for I in Small loop
         Ready := True;
         X := 0;
         M := 0;
         begin
            case Op is
               when 1      =>
                  Nested (I);

               when 2      =>
                  Narrow (I);

               when 3      =>
                  Fetch (I);

               when others =>
                  Broken (I);
            end case;
            Print;
         exception
            when Ada.Assertions.Assertion_Error =>
               Put_Line ("assertion");
            when Constraint_Error =>
               Put_Line ("constraint");
         end;
      end loop;
   end loop;
   for I in Edge loop
      begin
         Overflow (I);
         Print;
      exception
         when Constraint_Error =>
            Put_Line ("constraint");
      end;
   end loop;
   for A in Small loop
      for B in Small loop
         for Kind in Small loop
            begin
               Arithmetic (A, B, Kind);
               Print;
            exception
               when Constraint_Error =>
                  Put_Line ("constraint");
            end;
         end loop;
      end loop;
   end loop;
end Enumerate;
