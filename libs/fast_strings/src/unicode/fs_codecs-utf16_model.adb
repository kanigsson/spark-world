package body FS_Codecs.UTF16_Model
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
            and then Match
                       (S (S'First .. S'First - 1 + (I - W)),
                        T (T'First .. T'Last - N),
                        I - W)))
   with Ghost, Pre => I <= S'Length, Subprogram_Variant => (Decreases => I);

   function Decoded
     (S : String; T : Wide_String; I, O : Natural) return Boolean
   is (Match
         (S (S'First .. S'First - 1 + I), T (T'First .. T'First - 1 + O), I));

   --  Bytes beyond a complete scalar affect neither its value nor its
   --  width. Both conversion directions can therefore extend a slice.
   procedure Cut (S : String; I : Natural; W : Size)
   with
     Ghost,
     Pre  => S'Length - I >= W,
     Post =>
       Value (S, Position (I), W)
       = Value (S (S'First .. S'First - 1 + I + W), Position (I), W)
       and (Next (S, Position (I)) = W)
           = (Next (S (S'First .. S'First - 1 + I + W), Position (I)) = W)
       and Last (S, I + W) = Last (S (S'First .. S'First - 1 + I + W), I + W)
   is
      B : constant String := S (S'First .. S'First - 1 + I + W);
      F : constant Position := Position (I);
      use type Octet;
   begin
      pragma Assert (Raw (B, F) = Raw (S, F));
      pragma Assert (if W >= 2 then Raw (B, F + 1) = Raw (S, F + 1));
      pragma Assert (if W >= 3 then Raw (B, F + 2) = Raw (S, F + 2));
      pragma Assert (if W = 4 then Raw (B, F + 3) = Raw (S, F + 3));
      case W is
         when 1 =>
            pragma Assert (Value (S, F, 1) = Value (B, F, 1));

         when 2 =>
            pragma Assert (Value (S, F, 2) = Value (B, F, 2));

         when 3 =>
            pragma Assert (Value (S, F, 3) = Value (B, F, 3));

         when 4 =>
            pragma Assert (Value (S, F, 4) = Value (B, F, 4));
      end case;
   end Cut;

   procedure Unfold (S : String; T : Wide_String; W : out Size)
   with
     Ghost,
     Pre  => S'Length > 0 and then Match (S, T, S'Length),
     Post =>
       W = Last (S, S'Length)
       and then W <= S'Length
       and then Length (W) <= T'Length
       and then Next (S, Position (S'Length - W)) = W
       and then Encodes
                  (T,
                   T'Length - Length (W),
                   Value (S, Position (S'Length - W), W),
                   W)
       and then Match
                  (S (S'First .. S'Last - W),
                   T (T'First .. T'Last - Length (W)),
                   S'Length - W)
   is
   begin
      W := Last (S, S'Length);
   end Unfold;

   procedure Last_Scalar
     (S : String; T : Wide_String; I, O : Natural; W : out Size) is
   begin
      Unfold
        (S (S'First .. S'First - 1 + I), T (T'First .. T'First - 1 + O), W);
      pragma
        Assert
          (Match
             (S (S'First .. S'First - 1 + (I - W)),
              T (T'First .. T'First - 1 + O - Length (W)),
              I - W));
      pragma Assert (W = Last (S (S'First .. S'First - 1 + I), I));
      pragma
        Assert
          (Match
             (S (S'First .. S'First - 1 + I),
              T (T'First .. T'First - 1 + O),
              I));
      pragma Assert (W <= I and then Length (W) <= O);
      Cut (S, I - W, W);
      pragma Assert (Next (S, Position (I - W)) = W);
      pragma
        Assert
          (Value (S, Position (I - W), W)
             = Value (S (S'First .. S'First - 1 + I), Position (I - W), W));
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
      Cut (S, I, W);
      pragma Assert (Last (S, I + W) = W);
      pragma Assert (Last (S (S'First .. S'First - 1 + I + W), I + W) = W);
      pragma
        Assert (Next (S (S'First .. S'First - 1 + I + W), Position (I)) = W);
      pragma
        Assert
          (Value (S, Position (I), W)
             = Value (S (S'First .. S'First - 1 + I + W), Position (I), W));
      pragma
        Assert
          (Match
             (S (S'First .. S'First - 1 + I),
              T (T'First .. T'First - 1 + O),
              I));
      pragma
        Assert
          (Encodes
             (T (T'First .. T'First - 1 + O + Length (W)),
              O,
              Value (S, Position (I), W),
              W));
      pragma
        Assert
          (Encodes
             (T (T'First .. T'First - 1 + O + Length (W)),
              O,
              Value (S (S'First .. S'First - 1 + I + W), Position (I), W),
              W));
      pragma
        Assert
          (Match
             (S (S'First .. S'First - 1 + I + W),
              T (T'First .. T'First - 1 + O + Length (W)),
              I + W));
   end Append;

   procedure Preserve (S : String; A, B : Wide_String; I, O : Natural) is
   begin
      null;
   end Preserve;

   procedure Preserve_Bytes (A, B : String; T : Wide_String; I, O : Natural) is
   begin
      null;
   end Preserve_Bytes;

   procedure Well_Formed (S : String; T : Wide_String; I, O : Natural) is
      W : Size;
   begin
      if I > 0 then
         Last_Scalar (S, T, I, O, W);
         Well_Formed (S, T, I - W, O - Length (W));
         Consume (S, Position (I - W), W);
         pragma Assert (not High (T (T'First + (O - 1))));
         pragma
           Assert
             (if W = 4
                then
                  Low (T (T'First + (O - 1)))
                  and High (T (T'First + (O - 2))));
      end if;
   end Well_Formed;

   procedure Complete (S : String; T : Wide_String; I, O : Natural) is
      B : constant String := S (S'First .. S'First - 1 + I);
   begin
      Preserve_Bytes (S, B, T, I, O);
      Well_Formed (B, T, I, O);
      pragma Assert (Valid_At (B, Position (I)));
   end Complete;
end FS_Codecs.UTF16_Model;
