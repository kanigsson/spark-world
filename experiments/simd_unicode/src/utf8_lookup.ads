with Vectors;    use Vectors;
with UTF8_Model; use UTF8_Model;

package UTF8_Lookup
  with SPARK_Mode, Always_Terminates
is
   subtype Window_Index is Integer range -3 .. 15;
   function Item (Prev, X : Bytes; I : Window_Index) return Octet
   is (Canon (if I < 0 then Prev (16 + I) else X (I)))
   with Ghost;

   function Valid_Lane (Prev, X : Bytes; I : Lane) return Boolean
   is (Legal
         (Item (Prev, X, I - 3),
          Item (Prev, X, I - 2),
          Item (Prev, X, I - 1),
          Item (Prev, X, I)))
   with Ghost;

   function Valid_Lanes (Prev, X : Bytes) return Boolean
   is (for all I in Lane => Valid_Lane (Prev, X, I))
   with Ghost;

   function Errors (Prev, X : Bytes) return Bytes
   with
     Inline_Always,
     Global => null,
     Post   => (Errors'Result = Zero) = Valid_Lanes (Prev, X);
end UTF8_Lookup;
