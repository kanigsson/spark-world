package body Roaring.Portable with SPARK_Mode is
   use type Byte;
   subtype Half is Natural range 0 .. 65_535;
   subtype Population is Natural range 0 .. 65_536;
   subtype Offset is Long_Long_Integer range 0 .. 2**34;
   subtype Octet_Bit is Natural range 0 .. 7;
   function Test (X : Byte; Bit : Octet_Bit) return Boolean is
     ((X and 2**Bit) /= 0);

   function U16 (Data : Bytes; P : Offset) return Half is
     (Natural (Data (Data'First + P)) + 256 * Natural (Data (Data'First + P + 1)))
     with Pre => P + 2 <= Data'Length;
   function U32 (Data : Bytes; P : Offset) return Offset is
     (Offset (U16 (Data, P)) + 65_536 * Offset (U16 (Data, P + 2)))
     with Pre => P <= Offset'Last - 2 and then P + 4 <= Data'Length;

   type Kind is (Absent, List, Bitset, Runs);
   type Descriptor is record
      Form : Kind := Absent;
      Start : Offset := 0;
      Card : Population := 0;
   end record;
   type Group_Bits is array (Slot) of Block;
   type Group is record
      Good : Boolean := False;
      Bits : Group_Bits := [others => Empty_Block];
      After : Offset := 0;
   end record;

   function Unpack (Data : Bytes; D : Descriptor) return Group
     with Post => (if D.Form = Absent then Unpack'Result.Bits = Group_Bits'[others => Empty_Block])
   is
      R : Group;
      P : Offset := D.Start;
      Previous : Integer := -1;
      Total : Natural := 0;
   begin
      if P > 2**33 + 2**30 then
         return R;
      end if;
      case D.Form is
         when Absent =>
            return R;
         when List =>
            if P + 2 * Offset (D.Card) > Data'Length then
               return R;
            end if;
            for I in 1 .. D.Card loop
               declare
                  V : constant Half := U16 (Data, P + 2 * Offset (I - 1));
               begin
                  if V <= Previous then
                     return R;
                  end if;
                  R.Bits (V / 256) (V mod 256) := True;
                  Previous := V;
               end;
            end loop;
            R.After := P + 2 * Offset (D.Card);
         when Bitset =>
            if P + 8192 > Data'Length then
               return R;
            end if;
            for I in 0 .. 8191 loop
               pragma Loop_Invariant (Total <= I * 8);
               declare
                  X : constant Byte := Data (Data'First + P + Offset (I));
               begin
                  for J in Octet_Bit loop
                     pragma Loop_Invariant (Total <= I * 8 + J);
                     if Test (X, J) then
                        R.Bits (I / 32) ((I mod 32) * 8 + J) := True;
                        Total := Total + 1;
                     end if;
                  end loop;
               end;
            end loop;
            if Total /= D.Card then
               return R;
            end if;
            R.After := P + 8192;
         when Runs =>
            if P + 2 > Data'Length then
               return R;
            end if;
            declare
               N : constant Half := U16 (Data, P);
            begin
               P := P + 2;
               if P + 4 * Offset (N) > Data'Length then
                  return R;
               end if;
               for I in 0 .. N - 1 loop
                  pragma Loop_Invariant (Total <= D.Card);
                  declare
                     Pos : constant Offset := P + 4 * Offset (I);
                     First : constant Half := U16 (Data, Pos);
                     Last : constant Natural := First + U16 (Data, Pos + 2);
                  begin
                     if First <= Previous or Last > Half'Last then
                        return R;
                     end if;
                     Total := Total + Last - First + 1;
                     if Total > D.Card then
                        return R;
                     end if;
                     for V in First .. Last loop
                        R.Bits (V / 256) (V mod 256) := True;
                     end loop;
                     Previous := Last;
                  end;
               end loop;
               if Total /= D.Card then
                  return R;
               end if;
               R.After := P + 4 * Offset (N);
            end;
      end case;
      R.Good := True;
      return R;
   end Unpack;

   type Entries is array (Half) of Descriptor;
   type Layout is record
      Good : Boolean := False;
      By_Key : Entries;
   end record;

   function Inspect (Data : Bytes) return Layout with Post => (if Data'Length < 4 then not Inspect'Result.Good) is
      R : Layout;
      N : Population;
      Flags : Boolean;
      Descs, Offsets, P : Offset;
      Has_Offsets : Boolean;
      Previous : Integer := -1;
   begin
      if Data'Length < 4 then
         return R;
      end if;
      case U16 (Data, 0) is
         when 12346 =>
            if Data'Length < 8 or else U16 (Data, 2) /= 0 or else
              U32 (Data, 4) > 65_536 then
               return R;
            end if;
            N := Population (U32 (Data, 4));
            Descs := 8;
            Flags := False;
         when 12347 =>
            N := U16 (Data, 2) + 1;
            Descs := 4 + Offset ((N + 7) / 8);
            Flags := True;
         when others =>
            return R;
      end case;
      Has_Offsets := not Flags or N >= 4;
      Offsets := Descs + 4 * Offset (N);
      P := Offsets + (if Has_Offsets then 4 * Offset (N) else 0);
      if P > Data'Length then
         return R;
      end if;
      for I in 0 .. N - 1 loop
         declare
            H : constant Offset := Descs + 4 * Offset (I);
            K : constant Half := U16 (Data, H);
            Card : constant Population := U16 (Data, H + 2) + 1;
            Is_Run : constant Boolean := Flags and then
              Test (Data (Data'First + 4 + Offset (I / 8)), I mod 8);
            D : constant Descriptor :=
              (Form => (if Is_Run then Runs elsif Card <= 4096 then List else Bitset),
               Start => P, Card => Card);
         begin
            if K <= Previous or else (Has_Offsets and then
              U32 (Data, Offsets + 4 * Offset (I)) /= P) then
               return R;
            end if;
            declare
               G : constant Group := Unpack (Data, D);
            begin
               if not G.Good then
                  return R;
               end if;
               R.By_Key (K) := D;
               P := G.After;
            end;
            Previous := K;
         end;
      end loop;
      R.Good := P = Data'Length;
      return R;
   end Inspect;

   function Valid (Data : Bytes) return Boolean is (Inspect (Data).Good);
   function Member (Data : Bytes; V : Value) return Boolean is
     (Unpack (Data, Inspect (Data).By_Key (Half (V / 65_536))).Bits
       (Slot ((V / 256) mod 256)) (Slot (V mod 256)));

   procedure Decode (Data : Bytes; B : in out Bitmap; Success : out Boolean) is
      L : constant Layout := Inspect (Data);
      T : Bitmap;
   begin
      Success := L.Good;
      if not Success then
         return;
      end if;
      for K in Half loop
         pragma Loop_Invariant (for all J in Block_Key => Get (T, J) =
           (if J / 256 < K then
              Unpack (Data, L.By_Key (J / 256)).Bits (J mod 256) else Empty_Block));
         if L.By_Key (K).Form /= Absent then
            declare
               G : constant Group := Unpack (Data, L.By_Key (K));
            begin
               for J in Slot loop
                  pragma Loop_Invariant (for all Q in Block_Key => Get (T, Q) =
                    (if Q / 256 < K then Unpack (Data, L.By_Key (Q / 256)).Bits (Q mod 256)
                     elsif Q / 256 = K and Q mod 256 < J then G.Bits (Q mod 256)
                     else Empty_Block));
                  if G.Bits (J) /= Empty_Block then
                     Put (T, K * 256 + J, G.Bits (J));
                  end if;
               end loop;
            end;
         end if;
      end loop;
      pragma Assert (for all V in Value => Contains (T, V) = Member (Data, V));
      Directory.Move (B.Data, T.Data);
   end Decode;
   subtype Payload is Bytes (0 .. 8191);
   type Built is record
      Card : Population := 0;
      Data : Payload := [others => 0];
   end record;

   function Build (B : Bitmap; High : Half) return Built with Post => (if Is_Empty (B) then Build'Result.Card = 0) is
      R : Built;
      Sparse : Payload := [others => 0];
      First : constant Block_Key := High * 256;
      Stop : constant Position := First + 256;
      I : Position := First;
   begin
      if Is_Empty (B) then
         return R;
      end if;
      while I < Stop loop
         pragma Loop_Variant (Increases => I);
         pragma Loop_Invariant (I in First .. Stop);
         pragma Loop_Invariant (R.Card <= (I - First) * 256);
         declare
            K : constant Position := Next_Block (B, I);
         begin
            exit when K >= Stop;
            declare
               Bits : constant Block := Get (B, K);
            begin
               for S in Slot loop
                  pragma Loop_Invariant (R.Card <= (K - First) * 256 + S);
                  if Bits (S) then
                     declare
                        V : constant Half := (K - First) * 256 + S;
                        P : constant Address := Address (V / 8);
                     begin
                        R.Data (P) := R.Data (P) or 2**(S mod 8);
                        if R.Card < 4096 then
                           Sparse (2 * Address (R.Card)) := Byte (V mod 256);
                           Sparse (2 * Address (R.Card) + 1) := Byte (V / 256);
                        end if;
                        R.Card := R.Card + 1;
                     end;
                  end if;
               end loop;
            end;
            I := K + 1;
         end;
      end loop;
      if R.Card <= 4096 then
         R.Data := Sparse;
      end if;
      return R;
   end Build;

   function Payload_Size (Card : Population) return Natural is
     (if Card <= 4096 then 2 * Card else 8192);

   subtype Word is Long_Long_Integer range 0 .. 2**32 - 1;
   procedure Write16 (D : in out Bytes; P : Offset; V : Half)
     with Pre => D'First = 0 and then P + 2 <= D'Length
   is
   begin
      D (P) := Byte (V mod 256);
      D (P + 1) := Byte (V / 256);
   end Write16;

   procedure Write32 (D : in out Bytes; P : Offset; V : Word)
     with Pre => D'First = 0 and then P <= Offset'Last - 2 and then P + 4 <= D'Length
   is
   begin
      Write16 (D, P, Half (V mod 65_536));
      Write16 (D, P + 2, Half (V / 65_536));
   end Write32;

   type Output_Entry is record
      Key : Half := 0;
      Start : Natural := 0;
   end record;
   type Plan is array (Half) of Output_Entry;

   function Encode (B : Bitmap) return Bytes is
      Items : Plan;
      N : Population := 0;
      Total : Natural := 0;
      I : Position := 0;
   begin
      while I < End_Key loop
         pragma Loop_Variant (Increases => I);
         pragma Loop_Invariant (N <= I / 256);
         pragma Loop_Invariant (Total <= N * 8192);
         pragma Loop_Invariant (for all J in 0 .. N - 1 =>
           Build (B, Items (J).Key).Card > 0 and then
           Items (J).Start + Payload_Size (Build (B, Items (J).Key).Card) <= Total);
         declare
            K : constant Position := Next_Block (B, I);
         begin
            exit when K = End_Key;
            declare
               H : constant Half := K / 256;
               C : constant Population := Build (B, H).Card;
            begin
               if C > 0 then
                  Items (N) := (H, Total);
                  N := N + 1;
                  Total := Total + Payload_Size (C);
               end if;
               I := (H + 1) * 256;
            end;
         end;
      end loop;
      declare
         Header : constant Offset := 8 + 8 * Offset (N);
         Last : constant Address := Header + Offset (Total) - 1;
      begin
         return D : Bytes (0 .. Last) := [others => 0] do
            Write32 (D, 0, 12346);
            Write32 (D, 4, Word (N));
            for J in 0 .. N - 1 loop
               declare
                  H : constant Half := Items (J).Key;
                  G : constant Built := Build (B, H);
                  Pos : constant Offset := 8 + 4 * Offset (J);
                  Start : constant Offset := Header + Offset (Items (J).Start);
                  Size : constant Offset := Offset (Payload_Size (G.Card));
               begin
                  Write16 (D, Pos, H);
                  Write16 (D, Pos + 2, G.Card - 1);
                  Write32 (D, Pos + 4 * Offset (N), Start);
                  D (Start .. Start + Size - 1) := G.Data (0 .. Size - 1);
               end;
            end loop;
         end return;
      end;
   end Encode;
end Roaring.Portable;
