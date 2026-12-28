with Interfaces; use Interfaces;
with Native;     use Native;

procedure Encode_Windows_Command
  (First : Positive; Command : in out Command_Line; Valid : out Boolean)
with SPARK_Mode
is
   Quoted  : Boolean;
   Quote   : constant := 34;
   Slash   : constant := 92;
   Last    : Natural := 0;
   Slashes : Natural;
   C       : Unsigned_16;

   --  Only pass the unused slice. The prefix and reserved NUL cannot
   --  be overwritten. Before a quote, the low bit of the backslash
   --  count distinguishes a literal from a delimiter.
   procedure Append
     (Tail      : in out Code_Units;
      Ch        : Unsigned_16;
      Run       : Natural := 0;
      Delimiter : Boolean := False)
   with
     Pre  =>
       Last < Command_Line'Last
       and then Tail'First = Last + 1
       and then Tail'Last = Command_Line'Last - 1
       and then Run < Command_Line'Last
       and then Ch /= Slash
       and then (if Delimiter then Ch = Quote),
     Post =>
       Last < Command_Line'Last
       and then (if Valid
                 then
                   Last > Last'Old
                   and then Tail (Last) = Ch
                   and then (for all I in Last'Old + 1 .. Last - 1 =>
                               Tail (I) = Slash)
                   and then (if Ch /= Quote
                             then Last - Last'Old - 1 = Run
                             else
                               (Last - Last'Old - 1) / 2 = Run
                               and ((Last - Last'Old - 1) mod 2 = 0)
                                   = Delimiter))
   is
      Copies : constant Natural :=
        (if Ch /= Quote
         then Run
         elsif Delimiter
         then 2 * Run
         else 2 * Run + 1);
   begin
      Valid := Copies < Tail'Length;
      if Valid then
         Tail (Last + 1 .. Last + Copies) := (others => Slash);
         Last := Last + Copies + 1;
         Tail (Last) := Ch;
      end if;
   end Append;
begin
   Command (Command'Last) := 0;
   for Arg in First .. Arg_Count loop
      pragma
        Loop_Invariant (Last < Command'Last and Command (Command'Last) = 0);
      if Arg > First then
         Append (Command (Last + 1 .. Command'Last - 1), 32);
         if not Valid then
            return;
         end if;
      end if;
      --  Some programs (including cmd.exe) handle quotes around
      --  ordinary words literally. Leave simple arguments untouched.
      Quoted :=
        Length (Arg) = 0
        or else (for some I in 1 .. Length (Arg) =>
                   Element (Arg, I) in 0 .. 32 | Quote | Slash);
      if Quoted then
         Append
           (Command (Last + 1 .. Command'Last - 1), Quote, Delimiter => True);
         if not Valid then
            return;
         end if;
      end if;
      Slashes := 0;
      for Pos in 1 .. Length (Arg) loop
         pragma
           Loop_Invariant
             (Slashes < Command'Last
                and Last < Command'Last
                and Command (Command'Last) = 0);
         C := Element (Arg, Pos);
         if C = Slash then
            if Slashes = Command'Last - 1 then
               Valid := False;
               return;
            end if;
            Slashes := Slashes + 1;
         else
            Append (Command (Last + 1 .. Command'Last - 1), C, Slashes);
            if not Valid then
               return;
            end if;
            Slashes := 0;
         end if;
      end loop;
      if Quoted then
         Append
           (Command (Last + 1 .. Command'Last - 1),
            Quote,
            Slashes,
            Delimiter => True);
         if not Valid then
            return;
         end if;
      end if;
   end loop;
   Command (Last + 1) := 0;
   Valid := True;
end Encode_Windows_Command;
