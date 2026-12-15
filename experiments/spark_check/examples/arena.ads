package Arena
  with SPARK_Mode
is
   Capacity   : constant := 4;
   subtype Address is Natural range 0 .. Capacity;
   subtype Cell is Address range 1 .. Capacity;
   type Table is array (Cell) of Address;
   Owner      : Table := (others => 0);
   Span       : Table := (others => 0);
   Fragmented : Boolean := False;
   function Valid return Boolean
   is (for all I in Cell =>
         (Span (I) <= Capacity - I + 1
          and (for all J in Cell =>
                 ((J >= I and J < I + Span (I)) = (Owner (J) = I)))));
   function Fits (N : Cell) return Boolean
   is (for some I in Cell =>
         (I + N <= Capacity + 1
          and (for all J in Cell =>
                 (if J >= I and J < I + N then Owner (J) = 0))));
   procedure Allocate (N : Cell; Start : out Address)
   with
     Pre  => Valid,
     Post =>
       Valid
       and (Start /= 0) = Fits (N)'Old
       and (if Start = 0
            then Owner = Owner'Old and Span = Span'Old
            else
              Span (Start) = N
              and (for all J in Cell =>
                     (if Owner'Old (J) /= 0 then Owner (J) = Owner'Old (J))));
   procedure Release (Start : Cell)
   with
     Pre  => Valid and Span (Start) > 0,
     Post =>
       Valid
       and Span (Start) = 0
       and (for all J in Cell =>
              Owner (J)
              = (if Owner'Old (J) = Start then 0 else Owner'Old (J)));
   procedure Try_Release (Start : Cell; Released : out Boolean)
   with
     Pre  => Valid,
     Post =>
       Released = (Span'Old (Start) /= 0)
       and Valid
       and (if Released
            then
              Span (Start) = 0
              and (for all J in Cell =>
                     Owner (J)
                     = (if Owner'Old (J) = Start then 0 else Owner'Old (J)))
            else Span = Span'Old and Owner = Owner'Old);
end Arena;
