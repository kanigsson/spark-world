package Pattern_Bytes.Runs
  with Pure, SPARK_Mode, Always_Terminates
is
   --  Return the first offset in [Base, Limit) where equality with
   --  Target has the desired truth value. Limit denotes absence.
   function First
     (S           : String;
      Base, Limit : Natural;
      Target      : Character;
      Equal       : Boolean := True) return Natural
   with
     Inline,
     Pre  => Base <= Limit and Limit <= S'Length,
     Post => First'Result in Base .. Limit;
   pragma
     Postcondition
       (Static =>
          (for all I in Base .. First'Result - 1 =>
             (Byte (S, I) = Target) /= Equal)
          and then (First'Result = Limit
                    or else (Byte (S, First'Result) = Target) = Equal));
end Pattern_Bytes.Runs;
