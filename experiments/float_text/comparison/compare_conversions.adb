with Ada.Command_Line; use Ada.Command_Line;
with Ada.Real_Time;    use Ada.Real_Time;
with Ada.Text_IO;      use Ada.Text_IO;
with Float_Text;       use Float_Text;
with Float_Text.Codec;
with Float_Text.Unrounded;
with Interfaces.C;
with System;

procedure Compare_Conversions is
   use type Bits;
   subtype Size is Interfaces.C.size_t;
   subtype UInt is Interfaces.C.unsigned;
   function Zig_Format
     (Single : UInt; Raw : Bits; Buf : System.Address) return Size
   with Import, Convention => C, External_Name => "zig_format";
   function Zig_Parse
     (Single : UInt; Text : System.Address; Len : Size) return Bits
   with Import, Convention => C, External_Name => "zig_parse";
   function Zmij_Format
     (Single : UInt; Raw : Bits; Scientific : UInt; Buf : System.Address)
      return Size
   with Import, Convention => C, External_Name => "zmij_format";

   function Port_Format (Raw : Bits; Buf : System.Address) return Size
   with Import, Convention => C, External_Name => "port_format";

   type Engine is (Spark, Cox, Zig, Zmij, Zmij_Default, Zmij_Port);
   Method : constant Engine := Engine'Value (Argument (1));
   P      : constant Precision := Precision'Value (Argument (2));
   Single : constant UInt := Boolean'Pos (P = Binary32);
   subtype Buffer is String (1 .. 64);
   function Render (Raw : Bits; Buf : out Buffer) return Natural is
   begin
      case Method is
         when Zig                 =>
            return Natural (Zig_Format (Single, Raw, Buf'Address));

         when Zmij_Port           =>
            if P /= Binary64 then
               raise Constraint_Error;
            end if;
            return Natural (Port_Format (Raw, Buf'Address));

         when Zmij | Zmij_Default =>
            return
              Natural
                (Zmij_Format
                   (Single, Raw, Boolean'Pos (Method = Zmij), Buf'Address));

         when Spark | Cox         =>
            declare
               S : constant String :=
                 (if Method = Spark
                  then Codec.Format (P, Raw)
                  else Unrounded.Format (P, Raw));
            begin
               Buf (1 .. S'Length) := S;
               return S'Length;
            end;
      end case;
   end Render;
   function Parse (S : String) return Parse_Result is
   begin
      case Method is
         when Spark  =>
            return Codec.Parse (P, S);

         when Cox    =>
            return Unrounded.Parse (P, S);

         when Zig    =>
            declare
               R : constant Bits := Zig_Parse (Single, S'Address, S'Length);
            begin
               if R = Bits'Last then
                  return (Status => Invalid);
               elsif not Is_Finite (P, R) then
                  return (Status => Overflow);
               else
                  return (Ok, R);
               end if;
            end;

         when others =>
            raise Program_Error;
      end case;
   end Parse;
   procedure Queries is
      Buf : Buffer;
   begin
      while not End_Of_File loop
         declare
            Line : constant String := Get_Line;
            Arg  : constant String := Line (2 .. Line'Last);
         begin
            if Line (1) = 'F' then
               declare
                  Last : constant Natural := Render (Bits'Value (Arg), Buf);
               begin
                  Put_Line (Buf (1 .. Last));
               end;
            else
               declare
                  R : constant Parse_Result := Parse (Arg);
               begin
                  if R.Status = Ok then
                     Put_Line (Bits'Image (R.Raw));
                  else
                     Put_Line (R.Status'Image);
                  end if;
               end;
            end if;
         end;
      end loop;
   end Queries;
   procedure Bench is
      Count   : constant := 8192;
      Runs    : constant Positive := Positive'Value (Argument (4));
      Parsing : constant Boolean := Argument (3) = "parse";
      type Sample is record
         Raw  : Bits;
         Last : Natural;
         Text : Buffer;
      end record;
      Data    : array (1 .. Count) of Sample;
      State   : Bits := 8173;
      Sum     : Bits := 0;
      Buf     : Buffer;
      Start   : Time;
   begin
      for Item of Data loop
         State := State * 6364136223846793005 + 1442695040888963407;
         Item.Raw :=
           (State mod Infinity (P))
           + (if State >= 2**63 then Sign_Bit (P) else 0);
         if Parsing then
            declare
               S : constant String := Codec.Format (P, Item.Raw);
            begin
               Item.Last := S'Length;
               Item.Text (1 .. S'Length) := S;
            end;
         end if;
      end loop;
      Start := Clock;
      for R in 1 .. Runs loop
         for Item of Data loop
            if Parsing then
               Sum := Sum + Parse (Item.Text (1 .. Item.Last)).Raw;
            else
               declare
                  Last : constant Positive := Render (Item.Raw, Buf);
               begin
                  Sum := Sum + Bits (Last + Character'Pos (Buf (Last)));
               end;
            end if;
         end loop;
      end loop;
      Put_Line
        (Duration'Image (To_Duration (Clock - Start))
         & Integer'Image (Count * Runs)
         & Bits'Image (Sum));
   end Bench;
begin
   if Argument_Count = 2 then
      Queries;
   else
      Bench;
   end if;
end Compare_Conversions;
