with BWT;

--  Experimental circular induced sorter. The functional postcondition below
--  is a proof obligation, not yet a completed theorem. The public BWT API
--  does not use this prototype.

package BWT_Induced
  with SPARK_Mode
is
   function Encode (S : String) return String
   with
     Pre  => BWT.Supported (S),
     Post =>
       Encode'Result'First = 1
       and then Encode'Result'Length = S'Length
       and then BWT.Is_Bijective_BWT (S, Encode'Result);
private
   type Numbers is array (Positive range <>) of Natural;
end BWT_Induced;
