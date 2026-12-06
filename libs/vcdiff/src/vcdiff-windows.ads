private package VCDIFF.Windows
  with SPARK_Mode, Always_Terminates
is
   subtype Count is Positive range 1 .. Max_Data;
   type Operation is (Other, Literal, Source_Copy);
   type Chunk is record
      Op     : Operation := Other;
      Size   : Natural := 0;
      Offset : Natural := 0; -- relative to source or first byte of window
      Width  : Natural := 0;
   end record;
   Invalid : constant Chunk := (others => <>);

   function Add_Head (N : Count) return String
   with
     Post => Add_Head'Result'First = 1 and Add_Head'Result'Length in 7 .. 16;
   function Add_Tail (N : Count) return String
   with Post => Add_Tail'Result'First = 1 and Add_Tail'Result'Length <= 5;
   function Copy_Window (N : Count; Offset : Natural) return String
   with
     Pre  => Offset <= Max_Data,
     Post =>
       Copy_Window'Result'First = 1 and Copy_Window'Result'Length in 8 .. 32;

   procedure Write_Literal (Data : String; W : in out String)
   with
     Pre  =>
       Image_OK (Data)
       and then Data'Length in Count
       and then Safe (W)
       and then W'Length
                = Add_Head (Data'Length)'Length
                  + Data'Length
                  + Add_Tail (Data'Length)'Length,
     Post =>
       (declare
          H : constant Natural := Add_Head (Data'Length)'Length;
          E : constant Natural := W'First + H + Data'Length;
        begin
          W (W'First .. W'First - 1 + H) = Add_Head (Data'Length)
          and W (W'First + H .. E - 1) = Data
          and W (E .. W'Last) = Add_Tail (Data'Length));

   function Fits
     (C : Chunk; Source_Length, Wire_Length : Natural) return Boolean
   is (C.Op /= Other
       and then C.Size in Count
       and then C.Width in 8 .. Wire_Length
       and then (if C.Op = Source_Copy
                 then C.Offset <= Source_Length - C.Size
                 else C.Offset <= C.Width - C.Size));

   function Scan (Source_Length : Natural; W : String) return Chunk
   with
     Pre  => Source_Length <= Max_Data and Safe (W),
     Post =>
       Scan'Result = Invalid
       or else Fits (Scan'Result, Source_Length, W'Length);

   procedure Lemma_Same_Scan (L : Natural; A, B : String)
   with
     Ghost,
     Pre  =>
       L <= Max_Data and Safe (A) and Safe (B) and A'First = B'First and A = B,
     Post => Scan (L, A) = Scan (L, B);

   procedure Lemma_Literal (W : String; N : Count; Source_Length : Natural)
   with
     Ghost,
     Pre  =>
       Safe (W)
       and then Source_Length <= Max_Data
       and then W'Length >= Add_Head (N)'Length + N + Add_Tail (N)'Length
       and then W (W'First .. W'First - 1 + Add_Head (N)'Length) = Add_Head (N)
       and then W
                  (W'First
                   + Add_Head (N)'Length
                   + N
                   .. W'First
                      - 1
                      + Add_Head (N)'Length
                      + N
                      + Add_Tail (N)'Length)
                = Add_Tail (N),
     Post =>
       Scan (Source_Length, W)
       = (Literal,
          N,
          Add_Head (N)'Length,
          Add_Head (N)'Length + N + Add_Tail (N)'Length);

   procedure Lemma_Copy
     (W : String; N : Count; Offset, Source_Length : Natural)
   with
     Ghost,
     Pre  =>
       Safe (W)
       and then Source_Length <= Max_Data
       and then Offset <= Source_Length - N
       and then W'Length >= Copy_Window (N, Offset)'Length
       and then W (W'First .. W'First - 1 + Copy_Window (N, Offset)'Length)
                = Copy_Window (N, Offset),
     Post =>
       Scan (Source_Length, W)
       = (Source_Copy, N, Offset, Copy_Window (N, Offset)'Length);
end VCDIFF.Windows;
