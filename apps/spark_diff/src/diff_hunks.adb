package body Diff_Hunks
  with SPARK_Mode
is
   procedure Mark (S : Script; Context : Natural; Visible : out Mask) is
      Previous  : Natural := 0;
      Following : Natural := S'Last + 1;
   begin
      Visible := (others => False);
      for I in S'Range loop
         pragma Loop_Invariant (Previous < I);
         pragma
           Loop_Invariant (if Previous > 0 then S (Previous).Kind /= Keep);
         pragma
           Loop_Invariant
             (for all J in Previous + 1 .. I - 1 => S (J).Kind = Keep);
         pragma
           Loop_Invariant
             (for all K in 1 .. I - 1 =>
                Visible (K)
                = (for some J in 1 .. K =>
                     S (J).Kind /= Keep and then K - J <= Context));
         if S (I).Kind /= Keep then
            Previous := I;
         end if;
         Visible (I) := Previous > 0 and then I - Previous <= Context;
      end loop;
      for I in reverse S'Range loop
         pragma Loop_Invariant (Following in I + 1 .. S'Last + 1);
         pragma
           Loop_Invariant
             (if Following <= S'Last then S (Following).Kind /= Keep);
         pragma
           Loop_Invariant
             (for all J in I + 1 .. Following - 1 => S (J).Kind = Keep);
         pragma
           Loop_Invariant
             (for all K in 1 .. I =>
                Visible (K)
                = (for some J in 1 .. K =>
                     S (J).Kind /= Keep and then K - J <= Context));
         pragma
           Loop_Invariant
             (for all K in I + 1 .. S'Last =>
                Visible (K) = Selected (S, K, Context));
         if S (I).Kind /= Keep then
            Following := I;
         end if;
         Visible (I) :=
           Visible (I)
           or else (Following <= S'Last and then Following - I <= Context);
      end loop;
   end Mark;

   procedure Group (Visible : Mask; H : out Hunks; Last : out Natural) is
      P : Natural := 1;
   begin
      H := (others => (0, 0));
      Last := 0;
      while P <= Visible'Last loop
         pragma Loop_Invariant (P in 1 .. Visible'Last + 1);
         pragma Loop_Invariant (Last < P and then Last <= H'Length);
         pragma
           Loop_Invariant
             (for all K in 1 .. Last =>
                H (K).First in 1 .. H (K).Last
                and then H (K).Last < P
                and then (for all I in H (K).First .. H (K).Last =>
                            Visible (I))
                and then (H (K).First = 1
                          or else not Visible (H (K).First - 1))
                and then (H (K).Last = Visible'Last
                          or else not Visible (H (K).Last + 1))
                and then (if K > 1 then H (K - 1).Last + 1 < H (K).First));
         pragma
           Loop_Invariant
             (for all I in 1 .. P - 1 =>
                Visible (I)
                = (for some K in 1 .. Last => I in H (K).First .. H (K).Last));
         pragma
           Loop_Invariant
             (P = 1
                or else not Visible (P - 1)
                or else (Last > 0 and then H (Last).Last = P - 1));
         pragma Loop_Variant (Increases => P);
         if not Visible (P) then
            P := P + 1;
         else
            declare
               First : constant Positive := P;
            begin
               while P < Visible'Last and then Visible (P + 1) loop
                  pragma Loop_Invariant (P in First .. Visible'Last);
                  pragma
                    Loop_Invariant (for all I in First .. P => Visible (I));
                  pragma Loop_Variant (Increases => P);
                  P := P + 1;
               end loop;
               Last := Last + 1;
               H (Last) := (First, P);
               P := P + 1;
            end;
         end if;
      end loop;
   end Group;
end Diff_Hunks;
