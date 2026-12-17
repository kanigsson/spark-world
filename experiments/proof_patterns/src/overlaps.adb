with Frames;

package body Overlaps
  with SPARK_Mode
is
   procedure Paint (S : in out String; A, B, C, D : Positive; X, Y : Character)
   is
   begin
      Frames.Fill (S, A, B, X);
      declare
         Middle : constant String := S
         with Ghost;
      begin
         Frames.Fill (S, C, D, Y);
         pragma
           Assert
             (for all K in S'Range =>
                S (K) = (if K in C .. D then Y else Middle (K)));
      end;
   end Paint;

   procedure Shift (S : in out String; A, B : Positive)
   with
     Pre  => A in S'Range and B in S'Range and A < B,
     Post =>
       (for all K in S'Range =>
          S (K) = (if K in A + 1 .. B then S'Old (K - 1) else S'Old (K)))
   is
   begin
      S (A + 1 .. B) := S (A .. B - 1);
   end Shift;

   procedure Shift_Twice (S : in out String; A, B : Positive) is
   begin
      Shift (S, A, B);
      declare
         Middle : constant String := S
         with Ghost;
      begin
         Shift (S, A, B);
         pragma
           Assert
             (for all K in S'Range =>
                S (K)
                = (if K in A + 1 .. B then Middle (K - 1) else Middle (K)));
      end;
   end Shift_Twice;
end Overlaps;
