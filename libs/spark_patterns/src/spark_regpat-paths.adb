package body Spark_Regpat.Paths
  with SPARK_Mode
is
   function Equal_Frames (L, R : Frame_Array) return Boolean
   is (L'First = R'First and L'Last = R'Last and L = R)
   with Ghost => Static, Annotate => (GNATprove, Logical_Equal);

   function Equal_Registers (L, R : Registers) return Boolean
   is (L'First = R'First and L'Last = R'Last and L = R)
   with Ghost => Static, Annotate => (GNATprove, Logical_Equal);

   function Identical (L, R : State) return Boolean
   is (L.Depth = R.Depth
       and L.Count = R.Count
       and L.Here = R.Here
       and L.Top = R.Top
       and Equal_Frames (L.Frames, R.Frames)
       and Equal_Registers (L.Captures, R.Captures));

   procedure Lemma_Same (L, R : State) is
   begin
      pragma Assert (L.Depth = R.Depth and L.Count = R.Count);
      pragma Assert (L.Top = R.Top and L.Here = R.Here);
      pragma Assert (L.Frames = R.Frames and L.Captures = R.Captures);
      pragma Assert (Equal_Frames (L.Frames, R.Frames));
      pragma Assert (Equal_Registers (L.Captures, R.Captures));
   end Lemma_Same;

   procedure Apply (S : in out State; J : Jump) is
      Final : constant State := Updated (S, J)
      with Ghost => Static;
   begin
      case J.Edit is
         when Stay =>
            null;

         when Push =>
            S.Top := S.Top + 1;
            S.Frames (S.Top) := Suspended (S.Here);

         when Pop  =>
            declare
               T : constant Point := Head (S);
            begin
               if T.Slot in S.Captures'Range then
                  S.Captures (T.Slot) := (T.Pos, S.Here.Pos);
               end if;
            end;
            S.Top := S.Top - 1;
      end case;
      S.Here := J.Dest;
      pragma Assert (Static => S.Top = Final.Top);
      pragma
        Assert
          (Static =>
             (for all I in S.Frames'Range => S.Frames (I) = Final.Frames (I)));
      pragma
        Assert
          (Static =>
             (for all I in S.Captures'Range =>
                S.Captures (I) = Final.Captures (I)));
      pragma Assert (Static => Equal_Frames (S.Frames, Final.Frames));
      pragma Assert (Static => Equal_Registers (S.Captures, Final.Captures));
   end Apply;
end Spark_Regpat.Paths;
