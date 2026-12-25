with Pattern_Bytes.Runs;
with Pattern_Bytes;          use Pattern_Bytes;
with Spark_Regpat.Semantics; use Spark_Regpat.Semantics;

package body Spark_Regpat.Literals
  with SPARK_Mode
is
   function Length (P : Pattern_Matcher) return Address is
   begin
      for I in 1 .. P.Used loop
         if Codec.Read (P.Code, I) < 32 then
            return I - 1;
         end if;
         pragma Loop_Invariant (Static => Prefix (P, I));
      end loop;
      return P.Used;
   end Length;

   procedure Skip
     (P    : Pattern_Matcher;
      Data : String;
      W    : Span;
      Base : Natural;
      N    : Positive)
   with
     Ghost => Static,
     Pre   =>
       Within (Data, W, Base)
       and then Base <= Last_Start (Data, W)
       and then N <= P.Used
       and then not Caseless (P.Flags)
       and then Straight (P)
       and then Prefix (P, N)
       and then (N > W.Hi - Base
                 or else Byte (Data, Base + (N - 1))
                         /= Character'Val (Codec.Read (P.Code, N))),
     Post  => Try_From (P, Data, W, Base) = Try_From (P, Data, W, Base + 1)
   is
      V : constant Verdict := From_PC (P, Data, W, 0, Base);
   begin
      Open_Chain (P, Data, W, Base);
      for I in 0 .. N - 1 loop
         pragma Loop_Invariant (I <= W.Hi - Base);
         pragma Loop_Invariant (Same (V, From_PC (P, Data, W, I, Base + I)));
         Consume (P, Data, W, I, Base + I);
         if not Literal_Hit (P, Data, W, I, Base + I) then
            pragma Assert (Same (V, Miss));
            return;
         end if;
         pragma Assert (I < N - 1);
      end loop;
   end Skip;

   function Seek
     (P    : Pattern_Matcher;
      Data : String;
      W    : Span;
      Base : Natural;
      N    : Positive) return Natural
   is
      Last    : constant Natural := Last_Start (Data, W);
      C       : constant Character := Character'Val (Codec.Read (P.Code, N));
      End_Pos : constant Natural :=
        (if N > W.Hi - Base
         then W.Hi
         else Runs.First (Data, Base + (N - 1), W.Hi, C));
      Next    : constant Natural :=
        (if End_Pos = W.Hi then Last + 1 else End_Pos - (N - 1));
   begin
      for I in Base .. Next - 1 loop
         Skip (P, Data, W, I, N);
         pragma
           Loop_Invariant
             (Static =>
                Try_From (P, Data, W, Base) = Try_From (P, Data, W, I + 1));
      end loop;
      return Next;
   end Seek;
end Spark_Regpat.Literals;
