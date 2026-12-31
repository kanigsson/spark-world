with FS_Codecs.UTF16_Scalar; use FS_Codecs.UTF16_Scalar;
with FS_Codecs.Vectors;      use FS_Codecs.Vectors;
with FS_Codecs.Layouts;      use FS_Codecs.Layouts;
with FS_Codecs.UTF16_Lanes;  use FS_Codecs.UTF16_Lanes;

package FS_Codecs.UTF16_Pack
  with SPARK_Mode, Always_Terminates
is
   type Form is (Scalar, One_Group, Two_Groups);
   subtype Extra_Count is Natural range 0 .. 8;

   function Packed
     (X     : Words;
      F     : Natural;
      Pairs : Boolean;
      P     : Stops;
      T     : Octets;
      N     : Natural) return Boolean
   is ((if Pairs then F = 0 else F in 0 | 4)
       and then P (0) = 0
       and then P (Group_Length (Pairs)) = N
       and then (for all J in 1 .. Group_Length (Pairs) =>
                   P (J) <= N
                   and then Emitted
                              (T, P (J - 1), P (J), Code (X, F + (J - 1)))))
   with Ghost;

   --  Scalar leaves the entire group to the caller. Otherwise K1 and
   --  K2 identify the output boundaries for the proof of each store.
   procedure Encode_Group
     (X              : Words;
      Head, Tail     : out Octets;
      Kind           : out Form;
      Extra1, Extra2 : out Extra_Count;
      K1, K2         : out Pack_Key)
   with
     Inline_Always,
     Post =>
       (case Kind is
          when Scalar     => True,
          when One_Group  =>
            Packed (X, 0, True, Offsets (K1, True), Head, 8 + Extra1),
          when Two_Groups =>
            Packed (X, 0, False, Offsets (K1, False), Head, 4 + Extra1)
            and Packed (X, 4, False, Offsets (K2, False), Tail, 4 + Extra2));
end FS_Codecs.UTF16_Pack;
