package body Roaring.Portable
  with SPARK_Mode
is
   use type Byte;
   subtype Half is Natural range 0 .. 65_535;
   subtype Population is Natural range 0 .. 65_536;
   subtype Offset is Long_Long_Integer range 0 .. 2**34;
   subtype Octet_Bit is Natural range 0 .. 7;
   function Test (X : Byte; Bit : Octet_Bit) return Boolean
   is ((X and 2**Bit) /= 0)
   with Annotate => (GNATprove, Hide_Info, "Expression_Function_Body");

   function U16 (Data : Bytes; P : Offset) return Half
   is (Natural (Data (Data'First + P))
       + 256 * Natural (Data (Data'First + P + 1)))
   with Pre => P + 2 <= Data'Length;
   function U32 (Data : Bytes; P : Offset) return Offset
   is (Offset (U16 (Data, P)) + 65_536 * Offset (U16 (Data, P + 2)))
   with Pre => P <= Offset'Last - 2 and then P + 4 <= Data'Length;

   type Kind is (List, Bitset, Runs);
   type Descriptor is record
      Form  : Kind;
      Start : Long_Long_Integer range 0 .. 2**32 - 1 := 0;
      Card  : Population := 0;
   end record;
   type Group_Bits is array (Slot) of Block;
   type Group is record
      Good : Boolean := False;
      Bits : Group_Bits := [others => Empty_Block];
   end record;

   function At_Low (Bits : Group_Bits; V : Half) return Boolean
   is (Bits (V / 256) (V mod 256));

   subtype Payload is Bytes (0 .. 8191);

   function Ordered (Data : Payload; N : Population) return Boolean
   is (for all I in 1 .. N - 1 =>
         U16 (Data, 2 * Offset (I - 1)) < U16 (Data, 2 * Offset (I)))
   with Ghost, Pre => N <= 4096;

   function Listed (Data : Payload; N : Population; V : Half) return Boolean
   is (for some I in 0 .. N - 1 => U16 (Data, 2 * Offset (I)) = V)
   with Ghost, Pre => N <= 4096;

   type Built is record
      Card : Population := 0;
      Data : Payload := [others => 0];
   end record;
   No_Bits : constant Group_Bits := [others => Empty_Block];

   function Prefix_List
     (R : Built; Bits : Group_Bits; Limit : Population) return Boolean
   is (R.Card > 4096
       or else (Ordered (R.Data, R.Card)
                and then (for all I in 0 .. R.Card - 1 =>
                            U16 (R.Data, 2 * Offset (I)) < Limit)
                and then (for all V in Half =>
                            Listed (R.Data, R.Card, V)
                            = (V < Limit and then At_Low (Bits, V)))))
   with Ghost;

   procedure Equal_Groups (L, R : Group_Bits)
   with
     Ghost,
     Pre  => (for all V in Half => At_Low (L, V) = At_Low (R, V)),
     Post => L = R
   is
   begin
      for J in Slot loop
         for S in Slot loop
            pragma Assert (At_Low (L, J * 256 + S) = At_Low (R, J * 256 + S));
            pragma
              Loop_Invariant (for all I in 0 .. S => L (J) (I) = R (J) (I));
         end loop;
         pragma Loop_Invariant (for all K in 0 .. J => L (K) = R (K));
      end loop;
   end Equal_Groups;

   subtype Block_Length is Natural range 0 .. 256;
   -- Reference cardinality folds used only in proof.
   function Bit_Count (Bits : Block; N : Block_Length) return Block_Length
   is (if N = 0
       then 0
       else Bit_Count (Bits, N - 1) + Boolean'Pos (Bits (N - 1)))
   with
     Ghost,
     Post               =>
       Bit_Count'Result <= N
       and then (if Bits = Empty_Block then Bit_Count'Result = 0),
     Subprogram_Variant => (Decreases => N);
   function Group_Count (Bits : Group_Bits; N : Block_Length) return Population
   is (if N = 0
       then 0
       else Group_Count (Bits, N - 1) + Bit_Count (Bits (N - 1), 256))
   with
     Ghost,
     Post               =>
       Group_Count'Result <= N * 256
       and then (if Bits = No_Bits then Group_Count'Result = 0),
     Subprogram_Variant => (Decreases => N);

   procedure Append_Low (R : in out Built; V : Half)
   with
     Pre  =>
       R.Card < 65536
       and then (if R.Card < 4096
                 then
                   Ordered (R.Data, R.Card)
                   and then (for all I in 0 .. R.Card - 1 =>
                               U16 (R.Data, 2 * Offset (I)) < V)),
     Post =>
       R.Card = R.Card'Old + 1
       and then (if R.Card <= 4096
                 then
                   Ordered (R.Data, R.Card)
                   and then (for all I in 0 .. R.Card - 1 =>
                               U16 (R.Data, 2 * Offset (I)) <= V)
                   and then (for all X in Half =>
                               Listed (R.Data, R.Card, X)
                               = (X = V
                                  or else Listed (R'Old.Data, R'Old.Card, X)))
                   and then (for all I in 2 * Offset (R.Card) .. 8191 =>
                               R.Data (I) = R'Old.Data (I)))
   is
   begin
      if R.Card < 4096 then
         R.Data (2 * Offset (R.Card)) := Byte (V mod 256);
         R.Data (2 * Offset (R.Card) + 1) := Byte (V / 256);
      end if;
      R.Card := R.Card + 1;
   end Append_Low;

   -- Collect the sorted low values while they fit in an array container.
   -- Continue counting after the bitset threshold.
   function Scan (Bits : Group_Bits) return Built
   with
     Post =>
       Scan'Result.Card = Group_Count (Bits, 256)
       and then Prefix_List (Scan'Result, Bits, 65_536)
       and then (Scan'Result.Card = 0) = (Bits = No_Bits)
       and then (if Scan'Result.Card <= 4096
                 then
                   (for all I in 2 * Offset (Scan'Result.Card) .. 8191 =>
                      Scan'Result.Data (I) = 0))
   is
      R : Built;
   begin
      if Bits = No_Bits then
         pragma Assert (for all V in Half => not At_Low (Bits, V));
         return R;
      end if;
      for J in Slot loop
         pragma Loop_Invariant (R.Card = Group_Count (Bits, J));
         pragma Loop_Invariant (R.Card <= J * 256);
         pragma Loop_Invariant (Prefix_List (R, Bits, J * 256));
         pragma
           Loop_Invariant
             (if R.Card <= 4096
                then
                  (for all I in 2 * Offset (R.Card) .. 8191 =>
                     R.Data (I) = 0));
         if Bits (J) /= Empty_Block then
            for S in Slot loop
               pragma
                 Loop_Invariant
                   (R.Card = Group_Count (Bits, J) + Bit_Count (Bits (J), S));
               pragma Loop_Invariant (R.Card <= J * 256 + S);
               pragma Loop_Invariant (Prefix_List (R, Bits, J * 256 + S));
               pragma
                 Loop_Invariant
                   (if R.Card <= 4096
                      then
                        (for all I in 2 * Offset (R.Card) .. 8191 =>
                           R.Data (I) = 0));
               if Bits (J) (S) then
                  Append_Low (R, J * 256 + S);
               end if;
               pragma Assert (Prefix_List (R, Bits, J * 256 + S + 1));
            end loop;
         else
            pragma
              Assert
                (for all V in J * 256 .. J * 256 + 255 =>
                   not At_Low (Bits, V));
         end if;
         pragma Assert (Prefix_List (R, Bits, (J + 1) * 256));
      end loop;
      if R.Card = 0 then
         pragma Assert (for all V in Half => not At_Low (Bits, V));
         Equal_Groups (Bits, No_Bits);
      end if;
      return R;
   end Scan;

   function Population_Of (Bits : Group_Bits) return Population
   is (Scan (Bits).Card);

   function List_Group (Data : Payload; N : Population) return Group
   with
     Pre  => N <= 4096,
     Post =>
       List_Group'Result.Good = Ordered (Data, N)
       and then (if List_Group'Result.Good
                 then
                   (for all V in Half =>
                      At_Low (List_Group'Result.Bits, V)
                      = Listed (Data, N, V)))
   is
      R        : Group;
      Previous : Integer := -1;
   begin
      for I in 0 .. N - 1 loop
         pragma
           Loop_Invariant
             (Previous
                = (if I = 0 then -1 else U16 (Data, 2 * Offset (I - 1))));
         pragma Loop_Invariant (Ordered (Data, I));
         pragma
           Loop_Invariant
             (for all V in Half => At_Low (R.Bits, V) = Listed (Data, I, V));
         declare
            V : constant Half := U16 (Data, 2 * Offset (I));
         begin
            if V <= Previous then
               return R;
            end if;
            R.Bits (V / 256) (V mod 256) := True;
            Previous := V;
         end;
      end loop;
      R.Good := True;
      return R;
   end List_Group;

   function Dense_Bits (Data : Payload) return Group_Bits
   with
     Post =>
       (for all V in Half =>
          At_Low (Dense_Bits'Result, V)
          = Test (Data (Offset (V / 8)), V mod 8))
   is
      R : Group_Bits := [others => Empty_Block];
   begin
      for V in Half loop
         R (V / 256) (V mod 256) := Test (Data (Offset (V / 8)), V mod 8);
         pragma
           Loop_Invariant
             (for all W in 0 .. V =>
                At_Low (R, W) = Test (Data (Offset (W / 8)), W mod 8));
      end loop;
      return R;
   end Dense_Bits;

   function Payload_Size (Card : Population) return Natural
   is (if Card <= 4096 then 2 * Card else 8192);
   function Extract
     (Data : Bytes; Start : Offset; Length : Natural) return Payload
   with
     Pre  => Length <= 8192 and then Start + Offset (Length) <= Data'Length,
     Post =>
       Extract'Result (0 .. Offset (Length) - 1)
       = Data (Data'First + Start .. Data'First + Start + Offset (Length) - 1)
       and then (for all I in Offset (Length) .. 8191 =>
                   Extract'Result (I) = 0)
   is
      R : Payload := [others => 0];
   begin
      R (0 .. Offset (Length) - 1) :=
        Data (Data'First + Start .. Data'First + Start + Offset (Length) - 1);
      return R;
   end Extract;

   function Expand (P : Payload; N : Population) return Group
   with
     Post =>
       (if N <= 4096
        then Expand'Result = List_Group (P, N)
        else
          Expand'Result.Bits = Dense_Bits (P)
          and then Expand'Result.Good
                   = (Population_Of (Expand'Result.Bits) = N))
   is
      R : Group;
   begin
      if N <= 4096 then
         return List_Group (P, N);
      end if;
      R.Bits := Dense_Bits (P);
      R.Good := Population_Of (R.Bits) = N;
      return R;
   end Expand;

   -- Run lengths on the wire store the number of additional values.
   function Available_Runs (Data : Bytes; P : Offset; N : Half) return Boolean
   is (P <= 2**32 + 1 and then P + 4 * Offset (N) <= Data'Length);
   function Run_First (Data : Bytes; P : Offset; I : Half) return Half
   is (U16 (Data, P + 4 * Offset (I)))
   with Pre => P <= 2**32 + 1 and then P + 4 * Offset (I) + 4 <= Data'Length;
   function Run_Last (Data : Bytes; P : Offset; I : Half) return Natural
   is (Run_First (Data, P, I) + U16 (Data, P + 4 * Offset (I) + 2))
   with Pre => P <= 2**32 + 1 and then P + 4 * Offset (I) + 4 <= Data'Length;
   function Run_Lengths (Data : Bytes; P : Offset; N : Half) return Count
   is (if N = 0
       then 0
       else
         Run_Lengths (Data, P, N - 1)
         + Count (Run_Last (Data, P, N - 1) - Run_First (Data, P, N - 1) + 1))
   with
     Ghost,
     Pre                => Available_Runs (Data, P, N),
     Post               => Run_Lengths'Result <= Count (N) * 65_536,
     Subprogram_Variant => (Decreases => N);
   function Run_Ordered (Data : Bytes; P : Offset; N : Half) return Boolean
   is (for all I in 0 .. N - 1 =>
         Run_Last (Data, P, I) <= Half'Last
         and then (I = 0
                   or else Run_Last (Data, P, I - 1) < Run_First (Data, P, I)))
   with Ghost, Pre => Available_Runs (Data, P, N);
   function In_Runs
     (Data : Bytes; P : Offset; N : Half; V : Half) return Boolean
   is (for some I in 0 .. N - 1 =>
         V in Run_First (Data, P, I) .. Run_Last (Data, P, I))
   with Ghost, Pre => Available_Runs (Data, P, N);

   procedure Add_Run (Bits : in out Group_Bits; First, Last : Half)
   with
     Post =>
       (for all V in Half =>
          At_Low (Bits, V) = (At_Low (Bits'Old, V) or V in First .. Last))
   is
   begin
      for V in First .. Last loop
         Bits (V / 256) (V mod 256) := True;
         pragma
           Loop_Invariant
             (for all W in Half =>
                At_Low (Bits, W)
                = (At_Low (Bits'Loop_Entry, W) or W in First .. V));
      end loop;
   end Add_Run;

   function Run_Group
     (Data : Bytes; P : Offset; N : Half; Card : Population) return Group
   with
     Pre  => Available_Runs (Data, P, N),
     Post =>
       Run_Group'Result.Good
       = (Run_Ordered (Data, P, N)
          and then Run_Lengths (Data, P, N) = Count (Card))
       and then (if Run_Group'Result.Good
                 then
                   (for all V in Half =>
                      At_Low (Run_Group'Result.Bits, V)
                      = In_Runs (Data, P, N, V)))
   is
      R        : Group;
      Total    : Count := 0;
      Previous : Integer := -1;
   begin
      for I in 0 .. N - 1 loop
         pragma Loop_Invariant (Total = Run_Lengths (Data, P, I));
         pragma
           Loop_Invariant
             (Previous = (if I = 0 then -1 else Run_Last (Data, P, I - 1)));
         pragma Loop_Invariant (Run_Ordered (Data, P, I));
         pragma
           Loop_Invariant
             (for all V in Half =>
                At_Low (R.Bits, V) = In_Runs (Data, P, I, V));
         declare
            First : constant Half := Run_First (Data, P, I);
            Last  : constant Natural := Run_Last (Data, P, I);
         begin
            if First <= Previous or else Last > Half'Last then
               return R;
            end if;
            Total := Total + Count (Last - First + 1);
            Add_Run (R.Bits, First, Last);
            Previous := Last;
         end;
      end loop;
      R.Good := Total = Count (Card);
      return R;
   end Run_Group;

   function Unpack (Data : Bytes; D : Descriptor) return Group
   is (case D.Form is
         when List | Bitset =>
           (if D.Start + Offset (Payload_Size (D.Card)) > Data'Length
            then (others => <>)
            else
              Expand (Extract (Data, D.Start, Payload_Size (D.Card)), D.Card)),
         when Runs          =>
           (if D.Start + 2 > Data'Length
              or else not Available_Runs
                            (Data, D.Start + 2, U16 (Data, D.Start))
            then (others => <>)
            else Run_Group (Data, D.Start + 2, U16 (Data, D.Start), D.Card)));

   type Header is record
      Good, Flags, Has_Offsets      : Boolean := False;
      N                             : Population := 0;
      Descs, Offsets, Payload_Start : Offset := 0;
   end record;

   function Plain_Header (Data : Bytes) return Boolean
   is (Data'Length >= 8
       and then U32 (Data, 0) = 12346
       and then U32 (Data, 4) <= 65536
       and then 8 + 8 * U32 (Data, 4) <= Data'Length)
   with Ghost;

   function Run_Header_Size (N : Population) return Offset
   is (4 + Offset ((N + 7) / 8) + Offset (N) * (if N < 4 then 4 else 8));

   function Run_Header (Data : Bytes) return Boolean
   is (Data'Length >= 4
       and then U16 (Data, 0) = 12347
       and then Run_Header_Size (U16 (Data, 2) + 1) <= Data'Length)
   with Ghost;

   function Read_Header (Data : Bytes) return Header
   with
     Post =>
       Read_Header'Result.Good
       = (Plain_Header (Data) or else Run_Header (Data))
       and then (if Run_Header (Data)
                 then
                   Read_Header'Result.Flags
                   and then Read_Header'Result.N = U16 (Data, 2) + 1)
       and then (if Read_Header'Result.Good
                 then
                   Read_Header'Result.Descs
                   = (if Read_Header'Result.Flags
                      then 4 + Offset ((Read_Header'Result.N + 7) / 8)
                      else 8)
                   and then Read_Header'Result.Offsets
                            = Read_Header'Result.Descs
                              + 4 * Offset (Read_Header'Result.N)
                   and then Read_Header'Result.Has_Offsets
                            = (not Read_Header'Result.Flags
                               or Read_Header'Result.N >= 4)
                   and then Read_Header'Result.Payload_Start
                            = Read_Header'Result.Offsets
                              + (if Read_Header'Result.Has_Offsets
                                 then 4 * Offset (Read_Header'Result.N)
                                 else 0)
                   and then Read_Header'Result.Payload_Start <= Data'Length)
       and then (if Plain_Header (Data)
                 then
                   Read_Header'Result.Good
                   and then not Read_Header'Result.Flags
                   and then Read_Header'Result.N = Population (U32 (Data, 4)))
   is
      H : Header;
   begin
      if Data'Length < 4 then
         return H;
      end if;
      case U16 (Data, 0) is
         when 12346  =>
            if Data'Length < 8
              or else U16 (Data, 2) /= 0
              or else U32 (Data, 4) > 65536
            then
               return H;
            end if;
            H.N := Population (U32 (Data, 4));
            H.Descs := 8;

         when 12347  =>
            H.N := U16 (Data, 2) + 1;
            H.Descs := 4 + Offset ((H.N + 7) / 8);
            H.Flags := True;

         when others =>
            return H;
      end case;
      H.Has_Offsets := not H.Flags or H.N >= 4;
      H.Offsets := H.Descs + 4 * Offset (H.N);
      H.Payload_Start :=
        H.Offsets + (if H.Has_Offsets then 4 * Offset (H.N) else 0);
      H.Good := H.Payload_Start <= Data'Length;
      return H;
   end Read_Header;

   function Accessible (Data : Bytes; H : Header; I : Half) return Boolean
   is (H = Read_Header (Data) and then H.Good and then I < H.N)
   with Ghost;
   function Key_At (Data : Bytes; H : Header; I : Half) return Half
   is (U16 (Data, H.Descs + 4 * Offset (I)))
   with Pre => Accessible (Data, H, I);
   function Card_At (Data : Bytes; H : Header; I : Half) return Population
   is (U16 (Data, H.Descs + 4 * Offset (I) + 2) + 1)
   with Pre => Accessible (Data, H, I);
   function Form_At (Data : Bytes; H : Header; I : Half) return Kind
   is (if H.Flags
         and then Test (Data (Data'First + 4 + Offset (I / 8)), I mod 8)
       then Runs
       elsif Card_At (Data, H, I) <= 4096
       then List
       else Bitset)
   with Pre => Accessible (Data, H, I);

   function Size_At (Data : Bytes; D : Descriptor) return Natural
   is (case D.Form is
         when List   => 2 * D.Card,
         when Bitset => 8192,
         when Runs   =>
           (if D.Start + 2 <= Data'Length
            then 2 + 4 * U16 (Data, D.Start)
            else 0));

   -- At most three containers can have implied offsets. The first begins
   -- immediately after the headers and the rest follow their predecessors.
   function Implicit_Start (Data : Bytes; H : Header; I : Half) return Offset
   with
     Ghost,
     Pre                => Accessible (Data, H, I) and then not H.Has_Offsets,
     Post               =>
       Implicit_Start'Result <= H.Payload_Start + Offset (I) * 262142,
     Subprogram_Variant => (Decreases => I);
   function Implicit_Start (Data : Bytes; H : Header; I : Half) return Offset
   is (if I = 0
       then H.Payload_Start
       else
         Implicit_Start (Data, H, I - 1)
         + Offset
             (Size_At
                (Data,
                 (Form_At (Data, H, I - 1),
                  Implicit_Start (Data, H, I - 1),
                  Card_At (Data, H, I - 1)))));

   function Frame (Data : Bytes; H : Header; I : Half) return Descriptor
   with
     Pre  => Accessible (Data, H, I),
     Post =>
       Frame'Result.Form = Form_At (Data, H, I)
       and then Frame'Result.Card = Card_At (Data, H, I)
       and then Frame'Result.Start <= 2**32 - 1
       and then (if H.Has_Offsets
                 then
                   Frame'Result.Start = U32 (Data, H.Offsets + 4 * Offset (I))
                 else Frame'Result.Start = Implicit_Start (Data, H, I))
   is
      Start : Offset := H.Payload_Start;
   begin
      if H.Has_Offsets then
         Start := U32 (Data, H.Offsets + 4 * Offset (I));
      else
         -- Only the one-, two- and three-container run headers omit offsets.
         for J in 0 .. I - 1 loop
            pragma Loop_Invariant (Start = Implicit_Start (Data, H, J));
            pragma
              Loop_Invariant (Start <= H.Payload_Start + Offset (J) * 262142);
            Start :=
              Start
              + Offset
                  (Size_At
                     (Data,
                      (Form_At (Data, H, J), Start, Card_At (Data, H, J))));
         end loop;
      end if;
      return (Form_At (Data, H, I), Start, Card_At (Data, H, I));
   end Frame;

   function End_At (Data : Bytes; H : Header; I : Half) return Offset
   is (Frame (Data, H, I).Start + Offset (Size_At (Data, Frame (Data, H, I))))
   with Pre => Accessible (Data, H, I);

   -- Each descriptor must begin where its predecessor ends.
   function Fits (Data : Bytes; H : Header; I : Half) return Boolean
   is (Frame (Data, H, I).Start
       = (if I = 0 then H.Payload_Start else End_At (Data, H, I - 1))
       and then (I = 0 or else Key_At (Data, H, I - 1) < Key_At (Data, H, I))
       and then (I + 1 /= H.N or else End_At (Data, H, I) = Data'Length))
   with
     Pre      => Accessible (Data, H, I),
     Annotate => (GNATprove, Hide_Info, "Expression_Function_Body");

   function Valid_With (Data : Bytes; H : Header) return Boolean
   is (H.Good
       and then (H.N /= 0 or else H.Payload_Start = Data'Length)
       and then (for all I in 0 .. H.N - 1 =>
                   Fits (Data, H, I)
                   and then Unpack (Data, Frame (Data, H, I)).Good))
   with Ghost, Pre => H = Read_Header (Data);
   function Valid (Data : Bytes) return Boolean
   is (Valid_With (Data, Read_Header (Data)));

   function Includes
     (Data : Bytes; H : Header; I : Half; V : Value) return Boolean
   is (Key_At (Data, H, I) = Half (V / 65536)
       and then At_Low
                  (Unpack (Data, Frame (Data, H, I)).Bits, Half (V mod 65536)))
   with Ghost, Pre => Accessible (Data, H, I);
   function Member_With
     (Data : Bytes; H : Header; N : Population; V : Value) return Boolean
   is (N > 0
       and then (Includes (Data, H, N - 1, V)
                 or else Member_With (Data, H, N - 1, V)))
   with
     Ghost,
     Pre                =>
       H = Read_Header (Data) and then H.Good and then N <= H.N,
     Subprogram_Variant => (Decreases => N);
   function Member (Data : Bytes; V : Value) return Boolean
   is (Read_Header (Data).Good
       and then Member_With
                  (Data, Read_Header (Data), Read_Header (Data).N, V));

   procedure Install (B : in out Bitmap; K : Half; Bits : Group_Bits)
   with
     Post =>
       (for all V in Value =>
          Contains (B, V)
          = (Contains (B'Old, V)
             or else (V / 65536 = Value (K)
                      and then At_Low (Bits, Half (V mod 65536)))))
   is
   begin
      for J in Slot loop
         pragma
           Loop_Invariant
             (for all Q in Block_Key =>
                Get (B, Q)
                = (if Q / 256 = K and Q mod 256 < J
                   then Get (B'Loop_Entry, Q) or Bits (Q mod 256)
                   else Get (B'Loop_Entry, Q)));
         if Bits (J) /= Empty_Block then
            Put (B, K * 256 + J, Get (B, K * 256 + J) or Bits (J));
         end if;
      end loop;
   end Install;

   procedure Decode (Data : Bytes; B : in out Bitmap; Success : out Boolean) is
      H : constant Header := Read_Header (Data);
      T : Bitmap;
   begin
      Success := False;
      if not H.Good or else (H.N = 0 and then H.Payload_Start /= Data'Length)
      then
         return;
      end if;
      for I in 0 .. H.N - 1 loop
         pragma
           Loop_Invariant
             (for all J in 0 .. I - 1 =>
                Fits (Data, H, J)
                and then Unpack (Data, Frame (Data, H, J)).Good);
         pragma
           Loop_Invariant
             (for all V in Value =>
                Contains (T, V) = Member_With (Data, H, I, V));
         if not Fits (Data, H, I) then
            return;
         end if;
         declare
            K : constant Half := Key_At (Data, H, I);
            G : constant Group := Unpack (Data, Frame (Data, H, I));
         begin
            if not G.Good then
               return;
            end if;
            pragma
              Assert
                (for all J in 0 .. I =>
                   Fits (Data, H, J)
                   and then Unpack (Data, Frame (Data, H, J)).Good);
            Install (T, K, G.Bits);
            pragma
              Assert
                (for all V in Value =>
                   Contains (T, V) = Member_With (Data, H, I + 1, V));
         end;
      end loop;
      Success := True;
      pragma Assert (for all V in Value => Contains (T, V) = Member (Data, V));
      Move (B, T);
   end Decode;

   function Gather (B : Bitmap; High : Half) return Group_Bits
   with
     Post =>
       (for all J in Slot => Gather'Result (J) = Get (B, High * 256 + J))
       and then (for all V in Value =>
                   (if Half (V / 65536) = High
                    then
                      At_Low (Gather'Result, Half (V mod 65536))
                      = Contains (B, V)))
   is
      R     : Group_Bits := No_Bits;
      First : constant Block_Key := High * 256;
      Stop  : constant Position := First + 256;
      C     : Directory.Cursor := Seek (B, First);
      I     : Position := Key_Of (B, C);
   begin
      while I < Stop loop
         pragma Loop_Variant (Increases => I);
         pragma Loop_Invariant (I >= First and then I = Key_Of (B, C));
         pragma
           Loop_Invariant
             (for all J in Slot =>
                R (J)
                = (if First + J < I then Get (B, First + J) else Empty_Block));
         R (I - First) := Directory.Element (B.Data, C);
         C := Following (B, C);
         I := Key_Of (B, C);
      end loop;
      return R;
   end Gather;

   function Octet (Bits : Block; Index : Natural) return Byte
   with
     Pre  => Index < 32,
     Post =>
       (for all J in Octet_Bit =>
          Test (Octet'Result, J) = Bits (Index * 8 + J))
   is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Test);
      X : Byte := 0;
   begin
      for J in Octet_Bit loop
         if Bits (Index * 8 + J) then
            X := X or 2**J;
         end if;
      end loop;
      return X;
   end Octet;

   -- Transport cardinality and payload meaning across elementwise equality.
   procedure Same_Population (Left, Right : Group_Bits)
   with
     Ghost,
     Pre  => Left = Right,
     Post => Population_Of (Left) = Population_Of (Right)
   is
   begin
      for J in Slot loop
         pragma
           Loop_Invariant (Group_Count (Left, J) = Group_Count (Right, J));
         for K in Slot loop
            pragma
              Loop_Invariant
                (Bit_Count (Left (J), K + 1) = Bit_Count (Right (J), K + 1));
         end loop;
         pragma
           Assert (Bit_Count (Left (J), 256) = Bit_Count (Right (J), 256));
         pragma
           Assert (Group_Count (Left, J + 1) = Group_Count (Right, J + 1));
      end loop;
   end Same_Population;

   procedure Same_Payload (Left, Right : Payload; N : Population)
   with
     Ghost,
     Pre  => Left = Right and then Expand (Left, N).Good,
     Post =>
       Expand (Right, N).Good
       and then Expand (Left, N).Bits = Expand (Right, N).Bits
   is
   begin
      if N <= 4096 then
         pragma
           Assert
             (for all I in 0 .. N - 1 =>
                U16 (Left, 2 * Offset (I)) = U16 (Right, 2 * Offset (I)));
         pragma Assert (Ordered (Right, N));
         pragma
           Assert
             (for all V in Half => Listed (Left, N, V) = Listed (Right, N, V));
         Equal_Groups (List_Group (Left, N).Bits, List_Group (Right, N).Bits);
      else
         for V in Half loop
            pragma Assert (Left (Offset (V / 8)) = Right (Offset (V / 8)));
            pragma
              Assert
                (At_Low (Dense_Bits (Left), V)
                   = Test (Left (Offset (V / 8)), V mod 8));
            pragma
              Assert
                (At_Low (Dense_Bits (Right), V)
                   = Test (Right (Offset (V / 8)), V mod 8));
            pragma
              Loop_Invariant
                (for all W in 0 .. V =>
                   At_Low (Dense_Bits (Left), W)
                   = At_Low (Dense_Bits (Right), W));
         end loop;
         Equal_Groups (Dense_Bits (Left), Dense_Bits (Right));
         Same_Population (Expand (Left, N).Bits, Expand (Right, N).Bits);
      end if;
   end Same_Payload;

   procedure Invert_Payload (G : Built; Bits : Group_Bits)
   with
     Ghost,
     Pre  =>
       G.Card = Population_Of (Bits)
       and then (if G.Card <= 4096
                 then Prefix_List (G, Bits, 65536)
                 else
                   (for all V in Half =>
                      Test (G.Data (Offset (V / 8)), V mod 8)
                      = At_Low (Bits, V))),
     Post =>
       Expand (G.Data, G.Card).Good
       and then Expand (G.Data, G.Card).Bits = Bits
   is
   begin
      if G.Card > 4096 then
         Equal_Groups (Dense_Bits (G.Data), Bits);
         pragma Assert (Expand (G.Data, G.Card).Bits = Bits);
         Same_Population (Bits, Expand (G.Data, G.Card).Bits);
         pragma Assert (Expand (G.Data, G.Card).Good);
      else
         pragma Assert (Ordered (G.Data, G.Card));
         pragma Assert (List_Group (G.Data, G.Card).Good);
         Equal_Groups (List_Group (G.Data, G.Card).Bits, Bits);
         pragma Assert (Expand (G.Data, G.Card) = List_Group (G.Data, G.Card));
      end if;
   end Invert_Payload;

   function Build (B : Bitmap; High : Half) return Built
   with
     Post =>
       Build'Result.Card = Population_Of (Gather (B, High))
       and then Expand (Build'Result.Data, Build'Result.Card).Good
       and then Expand (Build'Result.Data, Build'Result.Card).Bits
                = Gather (B, High)
       and then (for all I in
                   Offset (Payload_Size (Build'Result.Card)) .. 8191 =>
                   Build'Result.Data (I) = 0)
   is
      Bits : constant Group_Bits := Gather (B, High);
      R    : Built := Scan (Bits);
   begin
      if R.Card > 4096 then
         for I in 0 .. 8191 loop
            R.Data (Offset (I)) := Octet (Bits (I / 32), I mod 32);
            pragma
              Loop_Invariant
                (for all J in 0 .. I =>
                   R.Data (Offset (J)) = Octet (Bits (J / 32), J mod 32));
         end loop;
      end if;
      Invert_Payload (R, Bits);
      return R;
   end Build;
   subtype Word is Long_Long_Integer range 0 .. 2**32 - 1;
   procedure Write16 (D : in out Bytes; P : Offset; V : Half)
   with
     Pre  => D'First = 0 and then P + 2 <= D'Length,
     Post =>
       U16 (D, P) = V
       and then (for all I in D'Range =>
                   (if I not in P .. P + 1 then D (I) = D'Old (I)))
   is
   begin
      D (P) := Byte (V mod 256);
      D (P + 1) := Byte (V / 256);
   end Write16;

   procedure Write32 (D : in out Bytes; P : Offset; V : Word)
   with
     Pre  =>
       D'First = 0 and then P <= Offset'Last - 2 and then P + 4 <= D'Length,
     Post =>
       U32 (D, P) = V
       and then (for all I in D'Range =>
                   (if I not in P .. P + 3 then D (I) = D'Old (I)))
   is
   begin
      Write16 (D, P, Half (V mod 65_536));
      Write16 (D, P + 2, Half (V / 65_536));
   end Write32;

   type Output_Entry is record
      Key   : Half := 0;
      Start : Natural := 0;
   end record;
   type Plan is array (Half) of Output_Entry;

   function Card (B : Bitmap; H : Half) return Population
   is (Population_Of (Gather (B, H)));
   procedure Occupied (B : Bitmap; V : Value)
   with Ghost, Pre => Contains (B, V), Post => Card (B, Half (V / 65536)) > 0
   is
      Bits : constant Group_Bits := Gather (B, Half (V / 65536));
   begin
      pragma Assert (At_Low (Bits, Half (V mod 65536)));
      pragma Assert (Bits /= No_Bits);
   end Occupied;
   function Size (B : Bitmap; H : Half) return Natural
   is (Payload_Size (Card (B, H)));

   -- Offsets in the plan are relative to the beginning of the payload area.
   function Planned
     (B : Bitmap; Items : Plan; N, Total : Natural; Limit : Population)
      return Boolean
   is (N <= Limit
       and then Total <= N * 8192
       and then (if N = 0 then Total = 0 else Items (0).Start = 0)
       and then (for all J in 0 .. N - 1 =>
                   Items (J).Key < Limit
                   and then Card (B, Items (J).Key) > 0
                   and then Items (J).Start <= Total
                   and then Items (J).Start + Size (B, Items (J).Key) <= Total
                   and then Items (J).Start + Size (B, Items (J).Key)
                            = (if J + 1 = N
                               then Total
                               else Items (J + 1).Start)
                   and then (J = 0 or else Items (J - 1).Key < Items (J).Key))
       and then (for all H in 0 .. Limit - 1 =>
                   (if Card (B, H) > 0
                    then (for some J in 0 .. N - 1 => Items (J).Key = H))))
   with Ghost, Pre => N <= 65536 and then Total <= 65536 * 8192;

   function Stored
     (D : Bytes; N : Population; J : Half; Item : Output_Entry; G : Built)
      return Boolean
   is (D'First = 0
       and then J < N
       and then 8
                + 8 * Offset (N)
                + Offset (Item.Start)
                + Offset (Payload_Size (G.Card))
                <= D'Length
       and then G.Card > 0
       and then U16 (D, 8 + 4 * Offset (J)) = Item.Key
       and then U16 (D, 10 + 4 * Offset (J)) = G.Card - 1
       and then U32 (D, 8 + 4 * Offset (N + J))
                = 8 + 8 * Offset (N) + Offset (Item.Start)
       and then D
                  (8
                   + 8 * Offset (N)
                   + Offset (Item.Start)
                   .. 7
                      + 8 * Offset (N)
                      + Offset (Item.Start)
                      + Offset (Payload_Size (G.Card)))
                = G.Data (0 .. Offset (Payload_Size (G.Card)) - 1))
   with Ghost, Annotate => (GNATprove, Hide_Info, "Expression_Function_Body");

   procedure Emit
     (D    : in out Bytes;
      N    : Population;
      J    : Half;
      Item : Output_Entry;
      G    : Built)
   with
     Pre  =>
       J < N
       and then D'First = 0
       and then G.Card > 0
       and then 8
                + 8 * Offset (N)
                + Offset (Item.Start)
                + Offset (Payload_Size (G.Card))
                <= D'Length,
     Post =>
       U32 (D, 0) = U32 (D'Old, 0)
       and then U32 (D, 4) = U32 (D'Old, 4)
       and then Stored (D, N, J, Item, G)
       and then D (0 .. 7 + 4 * Offset (J)) = D'Old (0 .. 7 + 4 * Offset (J))
       and then D (8 + 4 * Offset (N) .. 7 + 4 * Offset (N + J))
                = D'Old (8 + 4 * Offset (N) .. 7 + 4 * Offset (N + J))
       and then D
                  (8
                   + 8 * Offset (N)
                   .. 7 + 8 * Offset (N) + Offset (Item.Start))
                = D'Old
                    (8
                     + 8 * Offset (N)
                     .. 7 + 8 * Offset (N) + Offset (Item.Start))
   is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Stored);
      Pos    : constant Offset := 8 + 4 * Offset (J);
      Start  : constant Offset := 8 + 8 * Offset (N) + Offset (Item.Start);
      Length : constant Offset := Offset (Payload_Size (G.Card));
   begin
      Write16 (D, Pos, Item.Key);
      Write16 (D, Pos + 2, G.Card - 1);
      Write32 (D, Pos + 4 * Offset (N), Start);
      D (Start .. Start + Length - 1) := G.Data (0 .. Length - 1);
   end Emit;

   -- Appending a container writes to three disjoint ranges: its descriptive
   -- header, its offset, and its payload. Earlier entries occupy the prefixes.
   procedure Preserve
     (Before, After : Bytes;
      N             : Population;
      J             : Half;
      Item          : Output_Entry;
      G             : Built)
   with
     Ghost,
     Pre  =>
       Stored (Before, N, J, Item, G)
       and then Before'First = 0
       and then After'First = 0
       and then After'Length = Before'Length
       and then J < N
       and then 8
                + 8 * Offset (N)
                + Offset (Item.Start)
                + Offset (Payload_Size (G.Card))
                <= Before'Length
       and then Before (8 + 4 * Offset (J) .. 11 + 4 * Offset (J))
                = After (8 + 4 * Offset (J) .. 11 + 4 * Offset (J))
       and then Before (8 + 4 * Offset (N + J) .. 11 + 4 * Offset (N + J))
                = After (8 + 4 * Offset (N + J) .. 11 + 4 * Offset (N + J))
       and then Before
                  (8
                   + 8 * Offset (N)
                   + Offset (Item.Start)
                   .. 7
                      + 8 * Offset (N)
                      + Offset (Item.Start)
                      + Offset (Payload_Size (G.Card)))
                = After
                    (8
                     + 8 * Offset (N)
                     + Offset (Item.Start)
                     .. 7
                        + 8 * Offset (N)
                        + Offset (Item.Start)
                        + Offset (Payload_Size (G.Card))),
     Post => Stored (After, N, J, Item, G)
   is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Stored);
   begin
      null;
   end Preserve;

   procedure Keep_Prefix
     (Before, After : Bytes;
      B             : Bitmap;
      N             : Population;
      J             : Half;
      Items         : Plan)
   with
     Ghost,
     Pre  =>
       J < N
       and then Before'First = 0
       and then After'First = 0
       and then Before'Length = After'Length
       and then 8 + 8 * Offset (N) + Offset (Items (J).Start) <= Before'Length
       and then (for all I in 0 .. J - 1 =>
                   Items (I).Start <= Items (J).Start
                   and then Offset (Items (I).Start)
                            + Offset (Size (B, Items (I).Key))
                            <= Offset (Items (J).Start)
                   and then Stored
                              (Before,
                               N,
                               I,
                               Items (I),
                               Build (B, Items (I).Key)))
       and then Before (0 .. 7 + 4 * Offset (J))
                = After (0 .. 7 + 4 * Offset (J))
       and then Before (8 + 4 * Offset (N) .. 7 + 4 * Offset (N + J))
                = After (8 + 4 * Offset (N) .. 7 + 4 * Offset (N + J))
       and then Before
                  (8
                   + 8 * Offset (N)
                   .. 7 + 8 * Offset (N) + Offset (Items (J).Start))
                = After
                    (8
                     + 8 * Offset (N)
                     .. 7 + 8 * Offset (N) + Offset (Items (J).Start)),
     Post =>
       (for all I in 0 .. J - 1 =>
          Stored (After, N, I, Items (I), Build (B, Items (I).Key)))
   is
   begin
      for I in 0 .. J - 1 loop
         Preserve (Before, After, N, I, Items (I), Build (B, Items (I).Key));
         pragma
           Loop_Invariant
             (for all P in 0 .. I =>
                Stored (After, N, P, Items (P), Build (B, Items (P).Key)));
      end loop;
   end Keep_Prefix;

   procedure Check_Payload
     (D : Bytes; B : Bitmap; H : Header; J : Half; Item : Output_Entry)
   with
     Ghost,
     Pre  =>
       Accessible (D, H, J)
       and then not H.Flags
       and then D'First = 0
       and then 8
                + 8 * Offset (H.N)
                + Offset (Item.Start)
                + Offset (Size (B, Item.Key))
                <= D'Length
       and then Stored (D, H.N, J, Item, Build (B, Item.Key)),
     Post =>
       Key_At (D, H, J) = Item.Key
       and then Frame (D, H, J).Start = H.Payload_Start + Offset (Item.Start)
       and then (for all V in Value =>
                   Includes (D, H, J, V)
                   = (Item.Key = Half (V / 65536) and then Contains (B, V)))
       and then Unpack (D, Frame (D, H, J)).Good
       and then Unpack (D, Frame (D, H, J)).Bits = Gather (B, Item.Key)
       and then End_At (D, H, J)
                = 8
                  + 8 * Offset (H.N)
                  + Offset (Item.Start)
                  + Offset (Size (B, Item.Key))
   is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Stored);
      F    : constant Descriptor := Frame (D, H, J);
      G    : constant Built := Build (B, Item.Key);
      Bits : constant Group_Bits := Gather (B, Item.Key);
   begin
      pragma
        Assert
          (F.Card = G.Card
             and then F.Start = 8 + 8 * Offset (H.N) + Offset (Item.Start));
      pragma Assert (F.Form = (if G.Card <= 4096 then List else Bitset));
      pragma Assert (Extract (D, F.Start, Payload_Size (G.Card)) = G.Data);
      pragma Assert (F.Start + Offset (Payload_Size (F.Card)) <= D'Length);
      pragma
        Assert
          (Unpack (D, F)
             = Expand (Extract (D, F.Start, Payload_Size (F.Card)), F.Card));
      Same_Payload
        (G.Data, Extract (D, F.Start, Payload_Size (F.Card)), F.Card);
      pragma Assert (Unpack (D, F).Good and then Unpack (D, F).Bits = Bits);
      pragma Assert (Key_At (D, H, J) = Item.Key);
      for V in Value loop
         if Half (V / 65536) = Item.Key then
            pragma
              Assert (At_Low (Bits, Half (V mod 65536)) = Contains (B, V));
         end if;
         pragma
           Assert
             (Includes (D, H, J, V)
                = (Half (V / 65536) = Item.Key and then Contains (B, V)));
         pragma
           Loop_Invariant
             (for all X in 0 .. V =>
                Includes (D, H, J, X)
                = (Half (X / 65536) = Item.Key and then Contains (B, X)));
      end loop;
   end Check_Payload;

   procedure Check_Fits (D : Bytes; H : Header; I : Half)
   with
     Ghost,
     Pre  =>
       Accessible (D, H, I)
       and then Frame (D, H, I).Start
                = (if I = 0 then H.Payload_Start else End_At (D, H, I - 1))
       and then (I = 0 or else Key_At (D, H, I - 1) < Key_At (D, H, I))
       and then (I + 1 /= H.N or else End_At (D, H, I) = D'Length),
     Post => Fits (D, H, I)
   is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Fits);
   begin
      null;
   end Check_Fits;

   procedure Check_Output
     (D : Bytes; B : Bitmap; Items : Plan; N : Population; Total : Natural)
   with
     Ghost,
     Pre  =>
       D'First = 0
       and then Total <= 65536 * 8192
       and then Planned (B, Items, N, Total, 65536)
       and then D'Length = 8 + 8 * Offset (N) + Offset (Total)
       and then U32 (D, 0) = 12346
       and then U32 (D, 4) = Offset (N)
       and then (for all J in 0 .. N - 1 =>
                   Stored (D, N, J, Items (J), Build (B, Items (J).Key))),
     Post =>
       Valid (D)
       and then (for all V in Value => Member (D, V) = Contains (B, V))
   is
      H : constant Header := Read_Header (D);
   begin
      pragma
        Assert
          (H.N = N
             and then not H.Flags
             and then H.Good
             and then H.Payload_Start = 8 + 8 * Offset (N));
      for J in 0 .. N - 1 loop
         pragma
           Loop_Invariant
             (for all I in 0 .. J - 1 =>
                Key_At (D, H, I) = Items (I).Key
                and then Unpack (D, Frame (D, H, I)).Good
                and then Unpack (D, Frame (D, H, I)).Bits
                         = Gather (B, Items (I).Key)
                and then Fits (D, H, I)
                and then End_At (D, H, I)
                         = H.Payload_Start
                           + Offset
                               (Items (I).Start + Size (B, Items (I).Key)));
         pragma
           Loop_Invariant
             (for all V in Value =>
                Member_With (D, H, J, V)
                = (Contains (B, V)
                   and then (for some I in 0 .. J - 1 =>
                               Items (I).Key = Half (V / 65536))));
         Check_Payload (D, B, H, J, Items (J));
         Check_Fits (D, H, J);
         pragma
           Assert
             (for all V in Value =>
                Includes (D, H, J, V)
                = (Items (J).Key = Half (V / 65536) and then Contains (B, V)));
      end loop;
      for V in Value loop
         if Contains (B, V) then
            Occupied (B, V);
         end if;
         pragma
           Loop_Invariant
             (for all X in 0 .. V =>
                (if Contains (B, X) then Card (B, Half (X / 65536)) > 0));
      end loop;
      pragma
        Assert
          (for all V in Value =>
             (if Contains (B, V)
              then
                (for some J in 0 .. N - 1 =>
                   Items (J).Key = Half (V / 65536))));
   end Check_Output;

   procedure Earlier
     (B : Bitmap; Items : Plan; N : Population; Total : Natural; J : Half)
   with
     Ghost,
     Pre  =>
       Total <= 65536 * 8192
       and then Planned (B, Items, N, Total, 65536)
       and then J < N,
     Post =>
       (for all I in 0 .. J - 1 =>
          Items (I).Start <= Items (J).Start
          and then Offset (Items (I).Start) + Offset (Size (B, Items (I).Key))
                   <= Offset (Items (J).Start))
   is
   begin
      for I in reverse 0 .. J - 1 loop
         pragma
           Assert
             (Items (I).Start + Size (B, Items (I).Key) = Items (I + 1).Start);
         pragma
           Loop_Invariant
             (for all P in I .. J - 1 =>
                Items (P).Start <= Items (J).Start
                and then Offset (Items (P).Start)
                         + Offset (Size (B, Items (P).Key))
                         <= Offset (Items (J).Start));
      end loop;
   end Earlier;

   function Assemble
     (B : Bitmap; Items : Plan; N : Population; Total : Natural) return Bytes
   with
     Pre  =>
       Total <= 65536 * 8192 and then Planned (B, Items, N, Total, 65536),
     Post =>
       Valid (Assemble'Result)
       and then (for all V in Value =>
                   Member (Assemble'Result, V) = Contains (B, V))
   is
   begin
      declare
         Header : constant Offset := 8 + 8 * Offset (N);
         Last   : constant Address := Header + Offset (Total) - 1;
      begin
         return D : Bytes (0 .. Last) := [others => 0] do
            Write32 (D, 0, 12346);
            Write32 (D, 4, Word (N));
            for J in 0 .. N - 1 loop
               pragma
                 Loop_Invariant
                   (U32 (D, 0) = 12346 and then U32 (D, 4) = Offset (N));
               pragma
                 Loop_Invariant
                   (for all I in 0 .. J - 1 =>
                      Stored (D, N, I, Items (I), Build (B, Items (I).Key)));
               Earlier (B, Items, N, Total, J);
               declare
                  H      : constant Half := Items (J).Key;
                  G      : constant Built := Build (B, H);
                  Before : constant Bytes := D
                  with Ghost;
               begin
                  Emit (D, N, J, Items (J), G);
                  Keep_Prefix (Before, D, B, N, J, Items);
               end;
            end loop;
            Check_Output (D, B, Items, N, Total);
         end return;
      end;
   end Assemble;

   function Encode (B : Bitmap) return Bytes is
      Items : Plan;
      N     : Population := 0;
      Total : Natural := 0;
      I     : Position := 0;
   begin
      while I < End_Key loop
         pragma Loop_Variant (Increases => I);
         pragma Loop_Invariant (I mod 256 = 0);
         pragma Loop_Invariant (Planned (B, Items, N, Total, I / 256));
         pragma Loop_Invariant (N <= I / 256);
         pragma Loop_Invariant (Total <= N * 8192);
         pragma
           Loop_Invariant
             (for all J in 0 .. N - 1 =>
                Build (B, Items (J).Key).Card > 0
                and then Items (J).Start
                         + Payload_Size (Build (B, Items (J).Key).Card)
                         <= Total);
         declare
            K : constant Position := Next_Block (B, I);
         begin
            pragma
              Assert
                (for all H in I / 256 .. K / 256 - 1 =>
                   Gather (B, H) = No_Bits);
            pragma
              Assert (for all H in I / 256 .. K / 256 - 1 => Card (B, H) = 0);
            pragma Assert (Planned (B, Items, N, Total, K / 256));
            exit when K = End_Key;
            declare
               H : constant Half := K / 256;
               C : constant Population := Card (B, H);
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
      pragma Assert (Planned (B, Items, N, Total, 65536));
      return Assemble (B, Items, N, Total);
   end Encode;
end Roaring.Portable;
