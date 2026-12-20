--  Pointwise operations on all 256 byte values. Byte sets also support
--  Ada's array logical operators for union, intersection and complement.

package Fast_Strings.Maps
  with Pure, SPARK_Mode, Always_Terminates
is
   type Byte_Set is array (Character) of Boolean;
   type Mapping is array (Character) of Character;

   function Members (Bytes : String) return Byte_Set
   with
     Post =>
       (for all C in Character =>
          Members'Result (C) = (for some B of Bytes => B = C));

   --  Return the original slice index of the first member, or zero.
   function Find (S : String; Set : Byte_Set) return Natural
   with
     Post =>
       (if Find'Result = 0
        then (for all C of S => not Set (C))
        else
          Find'Result in S'Range
          and then Set (S (Find'Result))
          and then (for all J in S'First .. Find'Result - 1 =>
                      not Set (S (J))));

   function Identity return Mapping
   is ([for C in Character => C])
   with Post => (for all C in Character => Identity'Result (C) = C);

   --  Each byte is translated once, including when mappings form cycles.
   procedure Translate (S : in out String; Table : Mapping)
   with Post => (for all I in S'Range => S (I) = Table (S'Old (I)));
end Fast_Strings.Maps;
