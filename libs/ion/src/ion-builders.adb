with Ion.Binary;
with Ion.Numbers;

package body Ion.Builders
  with SPARK_Mode
is
   use type Word;
   procedure Clear (P : in out State) is
   begin
      P.Used := 0;
      P.Depth := 0;
   end Clear;

   procedure Prefix
     (Buffer : in out String;
      P      : in out State;
      Field  : String;
      Status : in out Status_Type)
   with
     Pre  => Valid (P, Buffer'Length),
     Post => Valid (P, Buffer'Length) and P.Depth = P.Depth'Old
   is
      SID : Symbol_ID;
   begin
      if Status /= OK then
         return;
      end if;
      if P.Depth > 0 and then P.Stack (P.Depth).Value_Kind = Struct_Kind then
         Symbols.Intern (P.Table, Field, SID, Status);
         Numbers.Write_Var_UInt (SID, Buffer, P.Used, Status);
      elsif Field'Length > 0 then
         Status := Invalid_Data;
      end if;
   end Prefix;

   procedure Open
     (Buffer       : in out String;
      P            : in out State;
      Value_Kind   : Container_Kind;
      Status       : in out Status_Type;
      Field        : String := "";
      Annotation_1 : String := "";
      Annotation_2 : String := "")
   is
      A, B : Symbol_ID := 0;
   begin
      if Status /= OK then
         return;
      end if;
      if P.Depth = Max_Depth then
         Status := Resource_Limit;
         return;
      end if;
      Prefix (Buffer, P, Field, Status);
      if Annotation_1'Length > 0 then
         Symbols.Intern (P.Table, Annotation_1, A, Status);
      end if;
      if Annotation_2'Length > 0 then
         if Annotation_1'Length = 0 then
            Status := Invalid_Data;
            return;
         end if;
         Symbols.Intern (P.Table, Annotation_2, B, Status);
      end if;
      if Status /= OK then
         return;
      end if;
      P.Depth := P.Depth + 1;
      P.Stack (P.Depth) := (P.Used, Value_Kind, A, B);
   end Open;

   procedure Close
     (Buffer : in out String; P : in out State; Status : in out Status_Type)
   is
      F     : Frame;
      A     : Annotation_Array := [others => 0];
      Count : Natural := 0;
   begin
      if Status /= OK then
         return;
      end if;
      if P.Depth = 0 then
         Status := Invalid_Data;
         return;
      end if;
      F := P.Stack (P.Depth);
      if F.First > P.Used then
         Status := Invalid_Data;
         return;
      end if;
      declare
         Payload : constant String :=
           Slice (Buffer, F.First, P.Used - F.First);
      begin
         P.Used := F.First;
         P.Depth := P.Depth - 1;
         Binary.Write (F.Value_Kind, Payload, Buffer, P.Used, Status);
      end;
      if Status /= OK or F.Annotation_1 = 0 then
         return;
      end if;
      Count := 1;
      A (1) := F.Annotation_1;
      if F.Annotation_2 /= 0 then
         Count := 2;
         A (2) := F.Annotation_2;
      end if;
      declare
         Payload : constant String :=
           Slice (Buffer, F.First, P.Used - F.First);
      begin
         P.Used := F.First;
         Binary.Annotate (A, Count, Payload, Buffer, P.Used, Status);
      end;
   end Close;

   procedure String_Value
     (Buffer : in out String;
      P      : in out State;
      Value  : String;
      Status : in out Status_Type;
      Field  : String := "") is
   begin
      Prefix (Buffer, P, Field, Status);
      Binary.Write (String_Kind, Value, Buffer, P.Used, Status);
   end String_Value;
   procedure Blob_Value
     (Buffer : in out String;
      P      : in out State;
      Value  : String;
      Status : in out Status_Type;
      Field  : String := "") is
   begin
      Prefix (Buffer, P, Field, Status);
      Binary.Write (Blob_Kind, Value, Buffer, P.Used, Status);
   end Blob_Value;

   procedure Write_Unsigned
     (Buffer     : in out String;
      P          : in out State;
      Value      : Word;
      Value_Kind : Kind;
      Status     : in out Status_Type;
      Field      : String)
   with
     Pre  => Buffer'Last < Positive'Last and then Valid (P, Buffer'Length),
     Post => Valid (P, Buffer'Length)
   is
      Raw   : String (1 .. 8) := [others => Character'Val (0)];
      N     : Word := Value;
      First : Natural range 0 .. 8 := 8;
   begin
      if Status /= OK then
         return;
      end if;
      while N > 0 loop
         pragma Loop_Invariant (First <= 8);
         pragma Loop_Variant (Decreases => N);
         if First = 0 then
            Status := Resource_Limit;
            return;
         end if;
         Raw (First) := Character'Val (N mod 256);
         First := First - 1;
         N := N / 256;
      end loop;
      Prefix (Buffer, P, Field, Status);
      Binary.Write (Value_Kind, Raw (First + 1 .. 8), Buffer, P.Used, Status);
   end Write_Unsigned;
   procedure Unsigned_Value
     (Buffer : in out String;
      P      : in out State;
      Value  : Word;
      Status : in out Status_Type;
      Field  : String := "") is
   begin
      Write_Unsigned (Buffer, P, Value, Int_Kind, Status, Field);
   end Unsigned_Value;
   procedure Symbol_Value
     (Buffer : in out String;
      P      : in out State;
      Value  : String;
      Status : in out Status_Type;
      Field  : String := "")
   is
      SID : Symbol_ID;
   begin
      Symbols.Intern (P.Table, Value, SID, Status);
      Write_Unsigned (Buffer, P, Word (SID), Symbol_Kind, Status, Field);
   end Symbol_Value;
   procedure Boolean_Value
     (Buffer : in out String;
      P      : in out State;
      Value  : Boolean;
      Status : in out Status_Type;
      Field  : String := "") is
   begin
      Prefix (Buffer, P, Field, Status);
      Binary.Write (Bool_Kind, "", Buffer, P.Used, Status, Bool => Value);
   end Boolean_Value;
end Ion.Builders;
