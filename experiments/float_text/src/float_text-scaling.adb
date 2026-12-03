--  Adapted from Zig PR 37793 (MIT, see comparison/LICENSE-Zig).

package body Float_Text.Scaling
  with SPARK_Mode
is
   use Interfaces;
   subtype Wide is Unsigned_128;
   type Table is array (Powers.Decimal_Power) of Power;
   function Build_Table return Table is
      T : Table;
   begin
      for Q in T'Range loop
         declare
            V        : constant Powers.Entry_Value := Powers.Lookup (Q);
            Fraction : constant Bits :=
              Shift_Left (Bits (V.M mod 8), 61) + Shift_Right (V.Tail, 3);
            Low      : constant Bits :=
              Fraction
              + Boolean'Pos (V.Tail mod 8 /= 0 or else not V.Tail_Exact);
            H        : constant Bits := Bits (V.M / 8);
         begin
            T (Q) :=
              (H + Boolean'Pos (V.M mod 8 /= 0 or else not V.Integral),
               0 - Low);
         end;
      end loop;
      return T;
   end Build_Table;
   Cache : constant Table := Build_Table;

   function Cached (Q : Powers.Decimal_Power) return Power
   is (Cache (Q));

   function High (V : Wide) return Bits
   is (Bits (Shift_Right (V, 64)));
   function Low (V : Wide) return Bits
   is (Bits (V and Wide (Bits'Last)));
   function Mask (S : Shift_Count) return Bits
   is (Shift_Left (Bits'(1), S) - 1);

   function Boundary_Code (K : Wide; S : Shift_Count) return Bits
   is (declare
         Boundary       : constant Natural := 65 + S;
         Remainder_Mask : constant Wide := Shift_Left (Wide'(1), Boundary) - 1;
       begin
         2
         * Bits (Shift_Right (K, Boundary))
         + Boolean'Pos ((K and Remainder_Mask) > 1))
   with Ghost;

   function Jam (V : Wide; S : Shift_Count) return Bits
   is (Shift_Right (High (V), S)
       or Boolean'Pos ((High (V) and Mask (S)) /= 0 or else Low (V) > 1))
   with Post => Jam'Result = Boundary_Code (V, S);

   function Full_Scale (X : Bits; C : Power; S : Shift_Count) return Bits
   is (Boundary_Code
         (Wide (X)
          * Wide (C.High)
          - Wide (High (Wide (X) * Wide (C.Correction))),
          S));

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
