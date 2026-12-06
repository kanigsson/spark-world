with VCDIFF.Wire; use VCDIFF.Wire;

package body VCDIFF.Default_Table
  with SPARK_Mode
is
   type Action is (No_Op, Add, Run, Copy);
   type Instruction is record
      Op   : Action;
      Size : Natural range 0 .. 18;
      Mode : Natural range 0 .. 8;
   end record;
   type Pair is array (1 .. 2) of Instruction;
   None : constant Instruction := (No_Op, 0, 0);

   function Entry_For (Code : Natural) return Pair
   is (if Code = 0
       then [(Run, 0, 0), None]
       elsif Code < 19
       then [(Add, Code - 1, 0), None]
       elsif Code < 163
       then
         (declare
            K : constant Natural := (Code - 19) mod 16;
          begin
            [(Copy, (if K = 0 then 0 else K + 3), (Code - 19) / 16), None])
       elsif Code < 235
       then
         [(Add, 1 + (Code - 163) mod 12 / 3, 0),
          (Copy, 4 + (Code - 163) mod 3, (Code - 163) / 12)]
       elsif Code < 247
       then [(Add, 1 + (Code - 235) mod 4, 0), (Copy, 4, 6 + (Code - 235) / 4)]
       else [(Copy, 4, Code - 247), (Add, 1, 0)])
   with Pre => Code <= 255;

   --  RFC 3284 COPY may read the bytes it is currently appending. The
   --  original distance-byte seed repeats until the copy is complete.
   procedure Repeat_Seed (Seed : String; Output : in out String)
   with
     Pre  => Safe (Seed) and Safe (Output) and Seed'Length > 0,
     Post =>
       (for all I in Output'Range =>
          Output (I) = Seed (Seed'First + (I - Output'First) mod Seed'Length))
   is
   begin
      for I in Output'Range loop
         Output (I) := Seed (Seed'First + (I - Output'First) mod Seed'Length);
         pragma
           Loop_Invariant
             (for all J in Output'First .. I =>
                Output (J)
                = Seed (Seed'First + (J - Output'First) mod Seed'Length));
      end loop;
   end Repeat_Seed;

   procedure Copy_Forward
     (T : in out String; Dest, Address : Positive; N : Natural)
   with
     Pre  =>
       Safe (T)
       and then Address in T'Range
       and then Address < Dest
       and then Dest <= T'Last + 1
       and then N <= T'Last - Dest + 1,
     Post =>
       (for all K in 0 .. N - 1 =>
          T (Dest + K) = T'Old (Address + K mod (Dest - Address)))
       and (for all I in T'Range =>
              (if I < Dest or I >= Dest + N then T (I) = T'Old (I)))
   is
   begin
      Repeat_Seed (T (Address .. Dest - 1), T (Dest .. Dest - 1 + N));
   end Copy_Forward;

   procedure Decode
     (Source, W : String;
      Target    : in out String;
      Used      : in out Natural;
      Width     : out Natural;
      Result    : out Status)
   is
      Start                              : constant Natural := Used;
      Cursor                             : Positive := W'First;
      Good                               : Boolean := True;
      Segment, Base                      : Natural := 0;
      Indicator, Delta_Size, Window_Size : Natural;
      Dlen, Ilen, Alen                   : Natural;
      Dpos, Ipos, Apos, Dend, Iend, Aend : Positive;
      Next_Near                          : Natural range 0 .. 3 := 0;
      Near                               : array (0 .. 3) of Number :=
        [others => 0];
      Same                               : array (0 .. 767) of Number :=
        [others => 0];
      Made                               : Natural := 0;

      procedure Get (Pos : in out Positive; Stop : Positive; N : out Natural)
      with
        Pre  =>
          Safe (W)
          and then Pos >= W'First
          and then Stop >= W'First
          and then Stop <= W'Last + 1,
        Post =>
          N <= Number'Last
          and then Pos >= Pos'Old
          and then (if Good then Pos <= Stop)
      is
         F : constant Integer_Field := Read (W, Pos);
      begin
         N := 0;
         if not Good or else F.Width = 0 or else Pos > Stop - F.Width then
            Good := False;
         else
            N := F.Value;
            Pos := Pos + F.Width;
         end if;
      end Get;
   begin
      Width := 0;
      Result := Invalid_Patch;
      if W'Length < 2 then
         return;
      end if;
      Indicator := Character'Pos (W (Cursor));
      Cursor := Cursor + 1;
      if Indicator mod 4 = 3 then
         return;
      end if;
      if Indicator > 2 then
         Result := Unsupported;
         return;
      end if;
      if Indicator /= 0 then
         Get (Cursor, W'Last + 1, Segment);
         Get (Cursor, W'Last + 1, Base);
         if not Good
           or else Base
                   > (if Indicator = 1 then Source'Length else Start) - Segment
         then
            return;
         end if;
      end if;
      Get (Cursor, W'Last + 1, Delta_Size);
      if not Good or else Delta_Size > W'Last - Cursor + 1 then
         return;
      end if;
      Aend := Cursor + Delta_Size;
      Get (Cursor, Aend, Window_Size);
      if not Good or else Cursor >= Aend then
         return;
      end if;
      if W (Cursor) /= Octet (0) then
         Result := Unsupported;
         return;
      end if;
      Cursor := Cursor + 1;
      Get (Cursor, Aend, Dlen);
      Get (Cursor, Aend, Ilen);
      Get (Cursor, Aend, Alen);
      if not Good or else Dlen + Ilen + Alen /= Aend - Cursor then
         return;
      end if;
      if Window_Size > Target'Length - Start then
         Result := Output_Too_Small;
         return;
      end if;
      Dpos := Cursor;
      Dend := Dpos + Dlen;
      Ipos := Dend;
      Iend := Ipos + Ilen;
      Apos := Iend;

      while Ipos < Iend loop
         pragma
           Loop_Invariant
             (Ipos in Dend .. Iend
                and Dpos in Cursor .. Dend
                and Apos in Iend .. Aend);
         pragma Loop_Invariant (Made <= Window_Size);
         pragma Loop_Variant (Increases => Ipos);
         declare
            Opcode_Pos : constant Positive := Ipos;
            Ops        : constant Pair := Entry_For (Character'Pos (W (Ipos)));
         begin
            Ipos := Ipos + 1;
            for Ins of Ops loop
               pragma Loop_Invariant (Ipos > Opcode_Pos);
               pragma
                 Loop_Invariant
                   (Ipos in Dend .. Iend
                      and Dpos in Cursor .. Dend
                      and Apos in Iend .. Aend);
               pragma Loop_Invariant (Made <= Window_Size);
               if Ins.Op /= No_Op then
                  declare
                     N    : Natural := Ins.Size;
                     Addr : Natural := 0;
                     Arg  : Natural;
                     Dest : constant Positive := Target'First + Start + Made;
                     Here : constant Natural := Segment + Made;
                  begin
                     if N = 0 then
                        Get (Ipos, Iend, N);
                     end if;
                     if not Good or else N > Window_Size - Made then
                        return;
                     end if;
                     case Ins.Op is
                        when No_Op =>
                           null;

                        when Add   =>
                           if N > Dend - Dpos then
                              return;
                           end if;
                           Target (Dest .. Dest - 1 + N) :=
                             W (Dpos .. Dpos - 1 + N);
                           Dpos := Dpos + N;

                        when Run   =>
                           if Dpos = Dend then
                              return;
                           end if;
                           Target (Dest .. Dest - 1 + N) :=
                             [others => W (Dpos)];
                           Dpos := Dpos + 1;

                        when Copy  =>
                           if Ins.Mode < 6 then
                              Get (Apos, Aend, Arg);
                              if not Good then
                                 return;
                              end if;
                              case Ins.Mode is
                                 when 0      =>
                                    Addr := Arg;

                                 when 1      =>
                                    if Arg > Here then
                                       return;
                                    end if;
                                    Addr := Here - Arg;

                                 when 2 .. 5 =>
                                    Addr := Near (Ins.Mode - 2) + Arg;

                                 when others =>
                                    null;
                              end case;
                           else
                              if Apos = Aend then
                                 return;
                              end if;
                              Addr :=
                                Same
                                  ((Ins.Mode - 6)
                                   * 256
                                   + Character'Pos (W (Apos)));
                              Apos := Apos + 1;
                           end if;
                           if Addr >= Here or else Addr > Number'Last then
                              return;
                           end if;
                           Near (Next_Near) := Addr;
                           Next_Near := (Next_Near + 1) mod 4;
                           Same (Addr mod 768) := Addr;
                           if Addr < Segment then
                              if N > Segment - Addr then
                                 return;
                              end if;
                              if Indicator = 1 then
                                 Target (Dest .. Dest - 1 + N) :=
                                   Source
                                     (Source'First
                                      + Base
                                      + Addr
                                      .. Source'First - 1 + Base + Addr + N);
                              else
                                 Target (Dest .. Dest - 1 + N) :=
                                   Target
                                     (Target'First
                                      + Base
                                      + Addr
                                      .. Target'First - 1 + Base + Addr + N);
                              end if;
                           else
                              Copy_Forward
                                (Target,
                                 Dest,
                                 Target'First + Start + (Addr - Segment),
                                 N);
                           end if;
                     end case;
                     Made := Made + N;
                  end;
               end if;
            end loop;
         end;
      end loop;
      if Dpos /= Dend or Apos /= Aend or Made /= Window_Size then
         return;
      end if;
      Used := Start + Made;
      Width := Aend - W'First;
      Result := Success;
   end Decode;
end VCDIFF.Default_Table;
