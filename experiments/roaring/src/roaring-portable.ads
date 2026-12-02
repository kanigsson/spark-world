with Interfaces;

package Roaring.Portable
  with SPARK_Mode
is
   subtype Byte is Interfaces.Unsigned_8;
   subtype Address is Long_Long_Integer range 0 .. 2**40 - 1;
   type Bytes is array (Address range <>) of Byte;

   function Valid (Data : Bytes) return Boolean
   with Ghost;
   function Member (Data : Bytes; V : Value) return Boolean
   with Ghost;

   function Encode (B : Bitmap) return Bytes
   with
     Post =>
       Valid (Encode'Result)
       and then (for all V in Value =>
                   Member (Encode'Result, V) = Contains (B, V));

   -- Consume exactly one portable bitmap. Failure leaves B untouched.
   procedure Decode (Data : Bytes; B : in out Bitmap; Success : out Boolean)
   with
     Post =>
       Success = Valid (Data)
       and then (for all V in Value =>
                   Contains (B, V)
                   = (if Success
                      then Member (Data, V)
                      else Contains (B'Old, V)));
end Roaring.Portable;
