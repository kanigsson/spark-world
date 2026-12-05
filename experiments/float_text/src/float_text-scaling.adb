--  Adapted from Zig PR 37793 (MIT, see comparison/LICENSE-Zig).

package body Float_Text.Scaling
  with SPARK_Mode
is
   use Interfaces;
   type Table is array (Powers.Decimal_Power) of Power;
   function Packed (V : Powers.Entry_Value) return Wide
   is (V.M
       * 2**61
       + Wide (V.Tail / 8)
       + Boolean'Pos (V.Tail mod 8 /= 0 or else not V.Tail_Exact));

   function Split (V : Wide) return Power
   is (declare
         Low : constant Bits := Bits (V mod 2**64);
       begin
         (Bits (V / 2**64) + Boolean'Pos (Low /= 0), 0 - Low));

   function Entry_At (Q : Powers.Decimal_Power) return Power
   is (Split (Packed (Powers.Lookup (Q))))
   with Post => (if Q = -1 then Entry_At'Result = Tenth);

   Cache : constant Table := [for Q in Table'Range => Entry_At (Q)];

   function Cached (Q : Powers.Decimal_Power) return Power
   is (Cache (Q));

   procedure Check_Compression
     (Q : Powers.Decimal_Power; V : Powers.Entry_Value)
   with
     Ghost,
     Pre  => Powers.Stored_Numerator (V) = Cache_Math.Rounded (Q),
     Post => Numerator (Split (Packed (V))) = Cache_Math.Rounded (Q)
   is
   begin
      null;
   end Check_Compression;

   procedure Check_Cache (Q : Powers.Decimal_Power) is
      V : constant Powers.Entry_Value := Powers.Lookup (Q);
   begin
      Powers.Check_Entry (Q);
      Check_Compression (Q, V);
      pragma Assert (Cached (Q) = Split (Packed (V)));
   end Check_Cache;

   function High (V : Wide) return Bits
   is (Bits (Shift_Right (V, 64)));
   function Low (V : Wide) return Bits
   is (Bits (V and Wide (Bits'Last)));
   function Mask (S : Shift_Count) return Bits
   is (Shift_Left (Bits'(1), S) - 1);

   function Jam (V : Wide; S : Shift_Count) return Bits
   is (Shift_Right (High (V), S)
       or Boolean'Pos ((High (V) and Mask (S)) /= 0 or else Low (V) > 1))
   with Post => Jam'Result = Boundary_Code (V, S);

   procedure Lemma_Skip (First : Wide; Delta_Word : Bits; S : Shift_Count)
   with
     Ghost,
     Pre  => (High (First) and Mask (S)) /= 0 and Delta_Word < Bits'Last,
     Post =>
       (Shift_Right (High (First), S) or 1)
       = Boundary_Code (First - Wide (Delta_Word), S)
   is
      H : constant Bits := High (First);
      K : constant Wide := First - Wide (Delta_Word);
   begin
      if Low (First) < Delta_Word then
         pragma Assert (High (K) = H - 1);
         pragma Assert (Low (K) > 1);
         pragma Assert (Shift_Right (H - 1, S) = Shift_Right (H, S));
      else
         pragma Assert (High (K) = H);
      end if;
      pragma Assert ((Shift_Right (H, S) or 1) = Jam (K, S));
   end Lemma_Skip;

   function Full_Scale (X : Bits; C : Power; S : Shift_Count) return Bits
   is (Boundary_Code
         (Wide (X)
          * Wide (C.High)
          - Wide (High (Wide (X) * Wide (C.Correction))),
          S));

   procedure Expand_Full_Scale (X : Bits; C : Power; S : Shift_Count) is
      V : constant Wide := Wide (X) * Wide (C.Correction);
   begin
      pragma Assert (Wide (High (V)) = Shift_Right (V, 64));
   end Expand_Full_Scale;

   function Scale (X : Bits; C : Power; S : Shift_Count) return Bits is
      First : constant Wide := Wide (X) * Wide (C.High);
      H     : constant Bits := High (First);
   begin
      if (H and Mask (S)) /= 0 then
         Lemma_Skip (First, High (Wide (X) * Wide (C.Correction)), S);
         return Shift_Right (H, S) or 1;
      end if;
      return Jam (First - Wide (High (Wide (X) * Wide (C.Correction))), S);
   end Scale;
end Float_Text.Scaling;
