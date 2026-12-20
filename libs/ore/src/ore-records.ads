--  A chunk may start or end in the middle of a record. The payload starts
--  at Data'First. Consume Count bytes and one more if Terminated is true.

package Ore.Records
  with Pure, SPARK_Mode, Always_Terminates
is
   type Fragment is record
      Count      : Natural;
      Terminated : Boolean;
   end record;

   function Scan (Data : String; Delimiter : Character) return Fragment
   with
     Post =>
       Scan'Result.Count <= Data'Length
       and then Scan'Result.Terminated = (Scan'Result.Count < Data'Length)
       and then (if Scan'Result.Terminated
                 then Data (Data'First + Scan'Result.Count) = Delimiter)
       and then (for all K in 0 .. Scan'Result.Count - 1 =>
                   Data (Data'First + K) /= Delimiter);

   --  Account for a pending prefix before copying payload. The delimiter
   --  does not count towards Limit. A negative result means overlong.
   function Combined_Length
     (Pending : Natural; Part : Fragment; Limit : Natural := Natural'Last)
      return Integer
   is (if Pending > Limit or else Part.Count > Limit - Pending
       then -1
       else Pending + Part.Count);
end Ore.Records;
