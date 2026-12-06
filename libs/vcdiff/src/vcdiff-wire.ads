private package VCDIFF.Wire
  with SPARK_Mode, Always_Terminates
is
   --  Base-128 integers in big-endian digit order (RFC 3284 section 2).
   subtype Number is Natural range 0 .. 2**28 - 1;
   function Pack (N : Number) return String
   with Post => Pack'Result'First = 1 and Pack'Result'Length in 1 .. 4;

   type Integer_Field is record
      Value : Number := 0;
      Width : Natural range 0 .. 4 := 0;
   end record;
   function Read (S : String; Pos : Positive) return Integer_Field
   with
     Pre  => Safe (S) and Pos >= S'First,
     Post =>
       (if Read'Result.Width > 0 then Pos + (Read'Result.Width - 1) <= S'Last);

   procedure Lemma_Same_Read (A, B : String; Pos : Positive)
   with
     Ghost,
     Pre  =>
       Safe (A)
       and Safe (B)
       and A'First = B'First
       and A = B
       and Pos >= A'First,
     Post => Read (A, Pos) = Read (B, Pos);
   procedure Lemma_Read_Pack (S : String; Pos : Positive; N : Number)
   with
     Ghost,
     Pre  =>
       Safe (S)
       and then Pos in S'Range
       and then Pack (N)'Length <= S'Last - Pos + 1
       and then S (Pos .. Pos - 1 + Pack (N)'Length) = Pack (N),
     Post => Read (S, Pos) = (N, Pack (N)'Length);

   function Octet (N : Natural) return Character
   is (Character'Val (N))
   with Pre => N <= 255;
end VCDIFF.Wire;
