with BWT;

--  Experimental circular induced sorter. The encoder is not yet proved
--  equivalent to BWT.Is_Bijective_BWT and is not used by the public API.

package BWT_Induced
  with SPARK_Mode
is
   function Encode (S : String) return String
   with
     Pre  => BWT.Supported (S),
     Post => Encode'Result'First = 1 and then Encode'Result'Length = S'Length;
end BWT_Induced;
