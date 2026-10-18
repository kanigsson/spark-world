with Ion.Buffers;
with Ion.Numbers;
with Ion.Scalars;

package body Ion.Binary
  with SPARK_Mode
is
   procedure Header
     (Data      : String;
      Pos       : in out Natural;
      Code, Low : out Natural;
      Length    : out Natural;
      Status    : out Status_Type)
   with
     Pre  => Pos <= Data'Length,
     Post =>
       Pos <= Data'Length
       and then Pos >= Pos'Old
       and then (if Status = OK then Pos > Pos'Old)
       and then Code <= 15
       and then Low <= 15
   is
      B : Octet;
   begin
      Code := 0;
      Low := 0;
      Length := 0;
      Status := Need_Input;
      if Pos = Data'Length then
         return;
      end if;
      B := Byte (Data, Pos);
      Pos := Pos + 1;
      Code := B / 16;
      Low := B mod 16;
      Status := OK;
      if Code = 15
        or (Code = 1 and Low not in 0 | 1 | 15)
        or (Code = 3 and Low = 0)
        or (Code = 4 and Low not in 0 | 4 | 8 | 15)
        or (Code = 6 and Low in 0 .. 1)
        or (Code = 14 and Low in 0 .. 2 | 15)
      then
         Status := Invalid_Data;
      elsif Code = 1 or Low = 15 then
         null;
      elsif Low = 14 or (Code = 13 and Low = 1) then
         Numbers.Var_UInt (Data, Pos, Length, Status);
         if Status = OK and Code = 13 and Low = 1 and Length = 0 then
            Status := Invalid_Data;
         end if;
      else
         Length := Low;
      end if;
   end Header;

   procedure Encoded_Length
     (Data : String; Length : out Natural; Status : out Status_Type)
   is
      P            : Natural := 0;
      Code, Low, N : Natural;
   begin
      Length := 0;
      Status := Need_Input;
      if Data'Length = 0 then
         return;
      end if;
      if Byte (Data, 0) = 16#E0# then
         Length := 4;
         Status := OK;
         return;
      end if;
      Header (Data, P, Code, Low, N, Status);
      if Status /= OK then
         return;
      end if;
      if N > Natural'Last - P then
         Status := Resource_Limit;
      else
         Length := P + N;
      end if;
   end Encoded_Length;

   procedure Next
     (Data   : String;
      P      : in out Cursor;
      Item   : out Event;
      Status : out Status_Type)
   is
      Limit                                   : Natural;
      Code, Low, N, Field, A_End, A_Size, SID : Natural;
      Wrapped                                 : Boolean;
      K                                       : Kind;
      Start_Pos                               : constant Natural := P.Pos;
      procedure Fail (Why : Status_Type := Invalid_Data) is
      begin
         Status := Why;
      end Fail;
   begin
      Item := (others => <>);
      Status := OK;
      loop
         pragma Loop_Invariant (Valid (P, Data'Length));
         pragma Loop_Invariant (P.Pos >= Start_Pos);
         pragma Loop_Invariant (P.Depth = P.Depth'Loop_Entry);
         pragma Loop_Invariant (Item.First = 0 and Item.Length = 0);
         pragma
           Loop_Variant
             (Decreases => Data'Length - P.Pos, Decreases => P.Depth);
         if P.Depth > 0 then
            Limit := P.Stack (P.Depth).Ending;
            if P.Pos > Limit then
               Fail;
               return;
            end if;
            if P.Pos = Limit then
               Item.Event_Type := Container_End;
               Item.Value_Kind := P.Stack (P.Depth).Value_Kind;
               P.Depth := P.Depth - 1;
               Item.Depth := P.Depth;
               return;
            end if;
         else
            Limit := Data'Length;
            if P.Pos = Limit then
               Status := End_Stream;
               return;
            end if;
         end if;
         Item := (others => <>);
         Item.Depth := P.Depth;
         if P.Depth = 0 and then Byte (Data, P.Pos) = 16#E0# then
            if Limit - P.Pos < 4 then
               Fail (Need_Input);
               return;
            end if;
            if Byte (Data, P.Pos + 3) /= 16#EA# then
               Fail;
               return;
            end if;
            if Byte (Data, P.Pos + 1) /= 1 or Byte (Data, P.Pos + 2) /= 0 then
               Fail (Unsupported_Version);
               return;
            end if;
            P.Pos := P.Pos + 4;
            P.Version_Seen := True;
            Item.Event_Type := Version;
            return;
         end if;
         if not P.Version_Seen then
            Fail;
            return;
         end if;
         --  Array slices are bounded views here; a Slice function result
         --  would copy the enclosing container for every field/header.
         if P.Depth > 0 and then P.Stack (P.Depth).Value_Kind = Struct_Kind
         then
            Numbers.Var_UInt
              (Data (Data'First .. Data'First + Limit - 1),
               P.Pos,
               Field,
               Status);
            if Status /= OK then
               return;
            end if;
            Item.Field := Field;
            Item.Has_Field := True;
         end if;
         Header
           (Data (Data'First .. Data'First + Limit - 1),
            P.Pos,
            Code,
            Low,
            N,
            Status);
         if Status /= OK then
            return;
         end if;
         if N > Limit - P.Pos then
            Fail (Need_Input);
            return;
         end if;
         Wrapped := Code = 14;
         if Wrapped then
            Limit := P.Pos + N;
            Numbers.Var_UInt
              (Data (Data'First .. Data'First + Limit - 1),
               P.Pos,
               A_Size,
               Status);
            if Status /= OK then
               return;
            end if;
            if A_Size = 0 or A_Size >= Limit - P.Pos then
               Fail;
               return;
            end if;
            A_End := P.Pos + A_Size;
            while P.Pos < A_End loop
               pragma Loop_Invariant (P.Pos <= A_End and A_End < Limit);
               pragma Loop_Invariant (Valid (P, Data'Length));
               pragma Loop_Invariant (P.Pos >= Start_Pos);
               pragma Loop_Invariant (P.Depth = P.Depth'Loop_Entry);
               pragma Loop_Variant (Decreases => A_End - P.Pos);
               if Item.Annotation_Count = Max_Annotations then
                  Fail (Resource_Limit);
                  return;
               end if;
               Numbers.Var_UInt
                 (Data (Data'First .. Data'First + A_End - 1),
                  P.Pos,
                  SID,
                  Status);
               if Status /= OK then
                  return;
               end if;
               Item.Annotation_Count := Item.Annotation_Count + 1;
               Item.Annotations (Item.Annotation_Count) := SID;
            end loop;
            Header
              (Data (Data'First .. Data'First + Limit - 1),
               P.Pos,
               Code,
               Low,
               N,
               Status);
            if Status /= OK then
               return;
            end if;
            if N /= Limit - P.Pos or Code = 14 or (Code = 0 and Low /= 15) then
               Fail;
               return;
            end if;
         end if;
         if Code = 0 and Low /= 15 then
            P.Pos := P.Pos + N;
         else
            pragma
              Assert
                (P.Pos <= Limit
                   and then Limit <= Data'Length
                   and then N <= Limit - P.Pos);
            exit;
         end if;
      end loop;
      if P.Depth > 0 and then P.Stack (P.Depth).Ordered then
         if Item.Field < P.Stack (P.Depth).Last_Field then
            Fail;
            return;
         end if;
         P.Stack (P.Depth).Last_Field := Item.Field;
      end if;
      K :=
        (case Code is
           when 0      => Null_Kind,
           when 1      => Bool_Kind,
           when 2 | 3  => Int_Kind,
           when 4      => Float_Kind,
           when 5      => Decimal_Kind,
           when 6      => Timestamp_Kind,
           when 7      => Symbol_Kind,
           when 8      => String_Kind,
           when 9      => Clob_Kind,
           when 10     => Blob_Kind,
           when 11     => List_Kind,
           when 12     => Sexp_Kind,
           when others => Struct_Kind);
      Item.Value_Kind := K;
      Item.Is_Null := Low = 15;
      Item.Negative := Code = 3;
      Item.Bool := Code = 1 and Low = 1;
      Item.First := P.Pos;
      Item.Length := N;
      if not Item.Is_Null and K in Container_Kind then
         if P.Depth = Max_Depth then
            Fail (Resource_Limit);
            return;
         end if;
         P.Depth := P.Depth + 1;
         P.Stack (P.Depth) :=
           (Ending     => P.Pos + N,
            Value_Kind => K,
            Ordered    => Code = 13 and Low = 1,
            Last_Field => 0);
         Item.Event_Type := Container_Start;
      else
         if not Item.Is_Null then
            Scalars.Validate
              (K, Slice (Data, P.Pos, N), Item.Negative, Status);
         end if;
         P.Pos := P.Pos + N;
      end if;
   end Next;

   procedure Validate (Data : String; Status : out Status_Type) is
      P : Cursor;
      E : Event;
   begin
      loop
         pragma Loop_Invariant (Valid (P, Data'Length));
         pragma
           Loop_Variant
             (Decreases => Data'Length - P.Pos, Decreases => P.Depth);
         Next (Data, P, E, Status);
         exit when Status /= OK;
      end loop;
      if Status = End_Stream then
         Status := OK;
      end if;
   end Validate;

   function Type_Code (K : Kind; Negative : Boolean) return Natural
   is (case K is
         when Null_Kind      => 0,
         when Bool_Kind      => 1,
         when Int_Kind       => (if Negative then 3 else 2),
         when Float_Kind     => 4,
         when Decimal_Kind   => 5,
         when Timestamp_Kind => 6,
         when Symbol_Kind    => 7,
         when String_Kind    => 8,
         when Clob_Kind      => 9,
         when Blob_Kind      => 10,
         when List_Kind      => 11,
         when Sexp_Kind      => 12,
         when Struct_Kind    => 13);

   procedure Write
     (Value_Kind : Kind;
      Data       : String;
      Buffer     : in out String;
      Used       : in out Natural;
      Status     : in out Status_Type;
      Is_Null    : Boolean := False;
      Negative   : Boolean := False;
      Bool       : Boolean := False)
   is
      Code  : constant Natural := Type_Code (Value_Kind, Negative);
      Start : constant Natural := Used;
      Low   : Natural;
      P     : Cursor := (Version_Seen => True, others => <>);
      E     : Event;
   begin
      if Status /= OK then
         return;
      end if;
      if Is_Null or Value_Kind = Null_Kind then
         Low := 15;
      elsif Value_Kind = Bool_Kind then
         Low := Boolean'Pos (Bool);
      elsif Data'Length >= 14 or (Value_Kind = Struct_Kind and Data'Length = 1)
      then
         Low := 14;
      else
         Low := Data'Length;
      end if;
      Buffers.Put (Buffer, Used, Character'Val (Code * 16 + Low), Status);
      if Low = 14 then
         Numbers.Write_Var_UInt (Data'Length, Buffer, Used, Status);
      end if;
      if not Is_Null and Value_Kind not in Null_Kind | Bool_Kind then
         Buffers.Append (Buffer, Used, Data, Status);
      end if;
      if Status = OK then
         --  Take the snapshot once. Returning Slice inside the event loop
         --  copies the complete container for every child, making validation
         --  quadratic in the size of a wide container.
         declare
            Encoded : constant String := Slice (Buffer, Start, Used - Start);
         begin
            loop
               pragma Loop_Invariant (Valid (P, Encoded'Length));
               pragma
                 Loop_Variant
                   (Decreases => Encoded'Length - P.Pos, Decreases => P.Depth);
               Next (Encoded, P, E, Status);
               exit when Status /= OK;
            end loop;
         end;
         if Status = End_Stream then
            Status := OK;
         end if;
      end if;
      if Status /= OK then
         Used := Start;
      end if;
   end Write;

   procedure Annotate
     (Annotations   : Annotation_Array;
      Count         : Natural;
      Encoded_Value : String;
      Buffer        : in out String;
      Used          : in out Natural;
      Status        : in out Status_Type)
   is
      Header_Buffer : String (1 .. Max_Annotations * 5) := [others => ' '];
      H             : Natural := 0;
      Size_Buffer   : String (1 .. 5) := [others => ' '];
      S             : Natural := 0;
      N             : Natural;
      Start         : constant Natural := Used;
   begin
      if Status /= OK then
         return;
      end if;
      if Count = 0 or Encoded_Value'Length = 0 then
         Status := Invalid_Data;
         return;
      end if;
      if Byte (Encoded_Value, 0) / 16 = 14
        or (Byte (Encoded_Value, 0) / 16 = 0
            and Byte (Encoded_Value, 0) mod 16 /= 15)
      then
         Status := Invalid_Data;
         return;
      end if;
      Encoded_Length (Encoded_Value, N, Status);
      if Status /= OK then
         return;
      end if;
      if N /= Encoded_Value'Length then
         Status := Invalid_Data;
         return;
      end if;
      if Encoded_Value'Length >= Natural'Last - 4 then
         Status := Resource_Limit;
         return;
      end if;
      Validate (Version_Marker & Encoded_Value, Status);
      if Status /= OK then
         return;
      end if;
      for J in 1 .. Count loop
         pragma Loop_Invariant (H <= Header_Buffer'Length);
         Numbers.Write_Var_UInt (Annotations (J), Header_Buffer, H, Status);
      end loop;
      Numbers.Write_Var_UInt (H, Size_Buffer, S, Status);
      if Encoded_Value'Length > Natural'Last - H - S then
         Status := Resource_Limit;
         return;
      end if;
      N := Encoded_Value'Length + H + S;
      if N < 14 then
         Buffers.Put (Buffer, Used, Character'Val (16#E0# + N), Status);
      else
         Buffers.Put (Buffer, Used, Character'Val (16#EE#), Status);
         Numbers.Write_Var_UInt (N, Buffer, Used, Status);
      end if;
      Buffers.Append (Buffer, Used, Size_Buffer (1 .. S), Status);
      Buffers.Append (Buffer, Used, Header_Buffer (1 .. H), Status);
      Buffers.Append (Buffer, Used, Encoded_Value, Status);
      if Status /= OK then
         Used := Start;
      end if;
   end Annotate;
end Ion.Binary;
