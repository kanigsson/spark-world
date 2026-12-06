with VCDIFF.Wire; use VCDIFF.Wire;

package body VCDIFF.Windows
  with SPARK_Mode
is
   Zero : constant Character := Octet (0);
   function Add_Tail (N : Count) return String
   is (Octet (1) & Pack (N));
   function Body_Head (N : Count; Copy : Boolean) return String
   is (Pack (N)
       & Zero
       & Pack (if Copy then 0 else N)
       & Octet (1 + Pack (N)'Length)
       & Octet (if Copy then 1 else 0));
   function Delta_Size (N : Count; Copy : Boolean) return Number
   is (Body_Head (N, Copy)'Length
       + 1
       + Pack (N)'Length
       + (if Copy then 1 else N));
   function Add_Head (N : Count) return String
   is (Zero & Pack (Delta_Size (N, False)) & Body_Head (N, False));
   function Copy_Window (N : Count; Offset : Natural) return String
   is (Octet (1)
       & Pack (N)
       & Pack (Offset)
       & Pack (Delta_Size (N, True))
       & Body_Head (N, True)
       & Octet (19)
       & Pack (N)
       & Zero);

   procedure Write_Literal (Data : String; W : in out String) is
      H   : constant String := Add_Head (Data'Length);
      T   : constant String := Add_Tail (Data'Length);
      Mid : constant Positive := W'First + H'Length;
   begin
      W (W'First .. Mid - 1) := H;
      W (Mid .. Mid - 1 + Data'Length) := Data;
      W (Mid + Data'Length .. W'Last) := T;
   end Write_Literal;

   function Scan_Add (W : String; N : Count) return Chunk
   is (declare
         H     : constant String := Add_Head (N);
         T     : constant String := Add_Tail (N);
         Width : constant Positive := H'Length + N + T'Length;
       begin
         (if Width <= W'Length
            and then W (W'First .. W'First - 1 + H'Length) = H
            and then W (W'First + H'Length + N .. W'First - 1 + Width) = T
          then (Literal, N, H'Length, Width)
          else Invalid))
   with Pre => Safe (W);
   function Scan_Copy (W : String; N : Count; Offset : Natural) return Chunk
   is (declare
         C : constant String := Copy_Window (N, Offset);
       begin
         (if C'Length <= W'Length
            and then W (W'First .. W'First - 1 + C'Length) = C
          then (Source_Copy, N, Offset, C'Length)
          else Invalid))
   with Pre => Safe (W) and Offset <= Max_Data;

   function Scan (Source_Length : Natural; W : String) return Chunk
   is (if W'Length < 3
       then Invalid
       else
         (declare
            A : constant Integer_Field := Read (W, W'First + 1);
            B : constant Integer_Field := Read (W, W'First + 1 + A.Width);
          begin
            (if A.Width = 0 or B.Width = 0
             then Invalid
             elsif W (W'First) = Zero and then B.Value in Count
             then Scan_Add (W, B.Value)
             elsif W (W'First) = Octet (1)
               and then A.Value in Count
               and then B.Value <= Source_Length - A.Value
             then Scan_Copy (W, A.Value, B.Value)
             else Invalid)));

   procedure Lemma_Same_Scan (L : Natural; A, B : String) is
   begin
      if A'Length >= 3 then
         declare
            F : constant Integer_Field := Read (A, A'First + 1);
            G : constant Integer_Field := Read (A, A'First + 1 + F.Width);
         begin
            Lemma_Same_Read (A, B, A'First + 1);
            Lemma_Same_Read (A, B, A'First + 1 + F.Width);
            if F.Width > 0 and G.Width > 0 then
               if A (A'First) = Zero and then G.Value in Count then
                  declare
                     H : constant Natural := Add_Head (G.Value)'Length;
                     K : constant Natural := H + G.Value;
                     E : constant Natural := K + Add_Tail (G.Value)'Length;
                  begin
                     if E <= A'Length then
                        pragma
                          Assert
                            (A (A'First .. A'First - 1 + H)
                               = B (B'First .. B'First - 1 + H));
                        pragma
                          Assert
                            (A (A'First + K .. A'First - 1 + E)
                               = B (B'First + K .. B'First - 1 + E));
                     end if;
                     pragma
                       Assert (Scan_Add (A, G.Value) = Scan_Add (B, G.Value));
                  end;
               elsif A (A'First) = Octet (1)
                 and then F.Value in Count
                 and then G.Value <= L - F.Value
               then
                  declare
                     N : constant Natural :=
                       Copy_Window (F.Value, G.Value)'Length;
                  begin
                     if N <= A'Length then
                        pragma
                          Assert
                            (A (A'First .. A'First - 1 + N)
                               = B (B'First .. B'First - 1 + N));
                     end if;
                     pragma
                       Assert
                         (Scan_Copy (A, F.Value, G.Value)
                            = Scan_Copy (B, F.Value, G.Value));
                  end;
               end if;
            end if;
         end;
      end if;
   end Lemma_Same_Scan;

   procedure Lemma_Literal (W : String; N : Count; Source_Length : Natural) is
      D : constant Number := Delta_Size (N, False);
   begin
      Lemma_Read_Pack (W, W'First + 1, D);
      Lemma_Read_Pack (W, W'First + 1 + Pack (D)'Length, N);
   end Lemma_Literal;

   procedure Lemma_Copy
     (W : String; N : Count; Offset, Source_Length : Natural) is
   begin
      pragma Assert (W (W'First) = Octet (1));
      Lemma_Read_Pack (W, W'First + 1, N);
      Lemma_Read_Pack (W, W'First + 1 + Pack (N)'Length, Offset);
      pragma
        Assert
          (Scan_Copy (W, N, Offset)
             = (Source_Copy, N, Offset, Copy_Window (N, Offset)'Length));
   end Lemma_Copy;
end VCDIFF.Windows;
