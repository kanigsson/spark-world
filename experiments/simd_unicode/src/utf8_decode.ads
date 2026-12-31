with UTF8_Groups;
with Interfaces;    use Interfaces;
with Vectors;       use Vectors;
with UTF8_Transfer; use UTF8_Transfer;
with UTF16_Model;   use UTF16_Model;
with UTF8_Model;    use UTF8_Model;

package UTF8_Decode
  with SPARK_Mode, Always_Terminates
is
   --  Reuse the remaining length already computed by the caller.
   procedure Convert
     (S           : String;
      I           : Natural;
      T           : in out Wide_String;
      O           : Natural;
      X           : Bytes;
      L           : Positive;
      M           : Unsigned_16;
      Taken, Made : out Positive)
   with
     Inline_Always,
     Pre  =>
       L = S'Length - I
       and then Ready (S, I)
       and then Loaded (S, I, X)
       and then M < 32768
       and then UTF8_Groups.Marked (X, M)
       and then O <= I
       and then T'Length >= S'Length
       and then Decoded (S, T, I, O),
     Post =>
       Taken <= 16
       and then Taken <= S'Length - I
       and then Made <= Taken
       and then Checked (S, Position (I + Taken))
       and then Boundary (S, Position (I + Taken))
       and then Decoded (S, T, I + Taken, O + Made);
end UTF8_Decode;
