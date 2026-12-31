package body UTF16_Model
  with SPARK_Mode
is
   function Last (S : String; I : Natural) return Size
   is (if I < 2 or else not Trail (Raw (S, Position (I) - 1))
       then 1
       elsif I < 3 or else not Trail (Raw (S, Position (I) - 2))
       then 2
       elsif I < 4 or else not Trail (Raw (S, Position (I) - 3))
       then 3
       else 4);

   function Match (S : String; T : Wide_String; I : Natural) return Boolean
   is (if I = 0
       then T'Length = 0
       else
         (declare
            W : constant Size := Last (S, I);
            N : constant Natural := Length (W);
          begin
            I >= W
            and then T'Length >= N
            and then Next (S, Position (I - W)) = W
            and then Encodes
                       (T, T'Length - N, Value (S, Position (I - W), W), W)
            and then Match (S, T (T'First .. T'Last - N), I - W)))
   with Pre => I <= S'Length, Subprogram_Variant => (Decreases => I);

   function Decoded
     (S : String; T : Wide_String; I, O : Natural) return Boolean
   is (Match (S, T (T'First .. T'First - 1 + O), I));

   procedure Last_Scalar
     (S : String; T : Wide_String; I, O : Natural; W : out Size) is
   begin
      W := Last (S, I);
      pragma Assert (Match (S, T (T'First .. T'First - 1 + O), I));
      pragma Assert (W <= I and then Length (W) <= O);
      pragma
        Assert
          (Encodes
             (T (T'First .. T'First - 1 + O),
              O - Length (W),
              Value (S, Position (I - W), W),
              W));
   end Last_Scalar;

   procedure Append (S : String; T : Wide_String; I, O : Natural; W : Size) is
   begin
      pragma Assert (Last (S, I + W) = W);
      pragma Assert (Match (S, T (T'First .. T'First - 1 + O), I));
      pragma
        Assert
          (Encodes
             (T (T'First .. T'First - 1 + O + Length (W)),
              O,
              Value (S, Position (I), W),
              W));
      pragma
        Assert (Match (S, T (T'First .. T'First - 1 + O + Length (W)), I + W));
   end Append;

   procedure Preserve (S : String; A, B : Wide_String; I, O : Natural) is
   begin
      null;
   end Preserve;
end UTF16_Model;
