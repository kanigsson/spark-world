with Ada.Command_Line; use Ada.Command_Line;
with Ada.Real_Time;    use Ada.Real_Time;
with Ada.Text_IO;      use Ada.Text_IO;
with Float_Text;       use Float_Text;
with Float_Text.Codec;
with Float_Text.Reference;
with Float_Text.Zmij;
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
     (Single : UInt; Raw : Bits; Mode : UInt; Buf : System.Address) return Size
   with Import, Convention => C, External_Name => "zmij_format";

   function Port_Format (Raw : Bits; Buf : System.Address) return Size
   with Import, Convention => C, External_Name => "port_format";

   function Oracle32 (Raw : UInt; Buf : System.Address) return Size
   with Import, Convention => C, External_Name => "oracle32";

   type Engine is
     (Spark,
      Ref,
      Cox,
      Zig,
      Zmij,
      Zmij_Default,
      Zmij_Yy,
      Zmij_Port,
      Zmij_Spark);
   Method : constant Engine := Engine'Value (Argument (1));
   P      : constant Precision := Precision'Value (Argument (2));
   Single : constant UInt := Boolean'Pos (P = Binary32);
   subtype Buffer is String (1 .. 64);
   function Render (Raw : Bits; Buf : out Buffer) return Natural is
   begin
      case Method is
         when Zig                            =>
            return Natural (Zig_Format (Single, Raw, Buf'Address));

         when Zmij_Port                      =>
            if P /= Binary64 then
               raise Constraint_Error;
            end if;
            return Natural (Port_Format (Raw, Buf'Address));

         when Zmij | Zmij_Default | Zmij_Yy  =>
            return
              Natural
                (Zmij_Format
                   (Single,
                    Raw,
                    (if Method = Zmij_Yy
                     then 2
                     else Boolean'Pos (Method = Zmij)),
                    Buf'Address));

         when Spark | Ref | Cox | Zmij_Spark =>
            declare
               S : constant String :=
                 (case Method is
                    when Ref        => Reference.Format (P, Raw),
                    when Cox        => Unrounded.Format (P, Raw),
                    when Zmij_Spark => Float_Text.Zmij.Format (P, Raw),
                    when others     => Codec.Format (P, Raw));
            begin
               Buf (1 .. S'Length) := S;
               return S'Length;
            end;
      end case;
   end Render;
   function Parse (S : String) return Parse_Result is
   begin
      case Method is
         when Ref    =>
            return Reference.Parse (P, S);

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
   procedure Audit32 is
      First            : constant Bits := Bits'Value (Argument (4));
      Last             : constant Bits := Bits'Value (Argument (5));
      Expected, Actual : Buffer;
   begin
      if P /= Binary32 or else Last >= Infinity (P) or else First > Last then
         raise Constraint_Error;
      end if;
      for Raw in First .. Last loop
         declare
            N : constant Natural :=
              Natural (Oracle32 (UInt (Raw), Expected'Address));
            M : constant Natural := Render (Raw, Actual);
         begin
            if Expected (1 .. N) /= Actual (1 .. M) then
               raise Program_Error
                 with
                   Raw'Image
                   & " "
                   & Actual (1 .. M)
                   & " expected "
                   & Expected (1 .. N);
            end if;
            if Method = Cox and then Parse (Actual (1 .. M)) /= (Ok, Raw) then
               raise Program_Error with "parse round trip at " & Raw'Image;
            end if;
         end;
      end loop;
   end Audit32;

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
   elsif Argument (3) = "audit32" then
      Audit32;
   else
      Bench;
   end if;
end Compare_Conversions;
