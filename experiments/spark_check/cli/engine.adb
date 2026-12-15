with Ada.Text_IO; use Ada.Text_IO;
with Ada.Integer_Text_IO;
with Scalars;
with Transitions; use Transitions;

procedure Engine with SPARK_Mode => Off is
   function Number return Integer is
      V : Integer;
   begin
      Ada.Integer_Text_IO.Get (V);
      return V;
   end Number;

   Last                   : constant Index := Number;
   Inputs                 : constant Index := Number;
   Sources                : constant Index := Inputs + Number;
   P                      : Program (0 .. Last) := [others => (Source, 0, 0)];
   G                      : Network (P'Range);
   V                      : Values (P'Range) := [others => False];
   Admitted, Failure, Hit : Ref;
   Updates, Reset         : Transitions.Field (Inputs + 1 .. Sources);
   Count                  : Natural;
begin
   for I in Sources + 1 .. Last - 3 loop
      P (I).Op := Operation'Val (Number);
      P (I).X := Number;
      P (I).Y := Number;
   end loop;
   Admitted := Number;
   Failure := Number;
   Hit := Number;
   Close_Step (P, Sources, Admitted, Failure, Hit);
   if not Valid (P, Sources) then
      raise Constraint_Error with "invalid transition program";
   end if;
   Count := Number;
   if Count = 0 then
      Compile (P, Sources, G);
      Put_Line
        ("aag"
         & Last'Image
         & Inputs'Image
         & Integer'Image (Sources - Inputs)
         & " 1"
         & Integer'Image (Last - Sources));
      for I in 1 .. Inputs loop
         Put_Line (Integer'Image (2 * I));
      end loop;
      for I in Inputs + 1 .. Sources - 1 loop
         Updates (I) := Number;
         Reset (I) := Number;
         if Reset (I) > 1 and then Reset (I) /= 2 * I then
            raise Constraint_Error with "invalid latch reset";
         end if;
      end loop;
      Updates (Sources) := 2 * (Last - 1);
      Reset (Sources) := 1;
      if not Fits (Updates, Last) then
         raise Constraint_Error with "invalid update";
      end if;
      Updates := Lower (P, Updates);
      for I in Updates'Range loop
         Put_Line
           (Integer'Image (2 * I) & Updates (I)'Image & Reset (I)'Image);
      end loop;
      Put_Line (Integer'Image (2 * Last));
      for I in Sources + 1 .. Last loop
         Put_Line
           (Integer'Image (2 * I) & G (I).Left'Image & G (I).Right'Image);
      end loop;
   else
      declare
         type Descriptor is record
            Size   : Scalars.Width;
            Signed : Boolean;
            Bits   : Transitions.Field (1 .. Scalars.Width'Last);
         end record;
         Fields : array (1 .. Index'(Number)) of Descriptor;
      begin
         for F of Fields loop
            F.Size := Number;
            F.Signed := Number = 1;
            for I in 1 .. F.Size loop
               F.Bits (I) := Number;
               if F.Bits (I) / 2 > Last then
                  raise Constraint_Error with "invalid observation";
               end if;
            end loop;
         end loop;
         Skip_Line;
         for K in 1 .. Count loop
            declare
               Row    : constant String := Get_Line;
               Result : String (1 .. Last + 1);
            begin
               if Row'Length /= Sources then
                  raise Constraint_Error;
               end if;
               for I in Row'Range loop
                  V (I) := Row (I) = '1';
               end loop;
               Interpret (P, Sources, V);
               for I in V'Range loop
                  Result (I + 1) := (if V (I) then '1' else '0');
               end loop;
               Put (Result);
               for F of Fields loop
                  Put
                    (" "
                     & Scalars.Value
                         (Scalars.Project (V, F.Bits (1 .. F.Size), F.Signed),
                          F.Signed)'Image);
               end loop;
               New_Line;
            end;
         end loop;
      end;
   end if;
end Engine;
