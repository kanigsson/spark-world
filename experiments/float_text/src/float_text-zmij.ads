--  Portable shortest-decimal conversion from the upstream Żmij formatter.

package Float_Text.Zmij
  with SPARK_Mode, Always_Terminates
is
   function Format (P : Precision; Raw : Bits) return String
   with
     Pre  => Is_Finite (P, Raw),
     Post =>
       Format'Result'Length > 0
       and then (if Raw = 0
                 then Format'Result = "0"
                 elsif Raw = Sign_Bit (P)
                 then Format'Result = "-0"
                 else
                   (Format'Result (Format'Result'First) = '-')
                   = (Raw >= Sign_Bit (P)));
end Float_Text.Zmij;
