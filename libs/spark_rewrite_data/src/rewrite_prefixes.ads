--  A pending match is represented by its length. The pending bytes
--  are exactly the corresponding prefix of P.
with Ada.Streams; use Ada.Streams;
package Rewrite_Prefixes with SPARK_Mode, Always_Terminates is
   subtype Offset is Stream_Element_Offset;
   subtype Count is Offset range 0 .. Offset (Natural'Last);
   subtype Bytes is Stream_Element_Array;

   function Has_Prefix (P : Bytes; N : Count) return Boolean is
     (P'First = 1 and then P'Last in N .. Count'Last)
   with Ghost => Static;

   function Border (P : Bytes; N, K : Count) return Boolean is
     (K <= N and then (for all I in 1 .. K => P (I) = P (N - K + I)))
   with Ghost => Static, Pre => Has_Prefix (P,N);

   --  Minimal positive shift exposing a reusable prefix. The empty
   --  prefix has period zero. The direct search is used on short keys.
   function Period (P : Bytes; N : Count) return Count
     with Pre => (Static => Has_Prefix (P,N)),
          Post => (Static =>
             (if N = 0 then Period'Result = 0
              else Period'Result in 1 .. N
                 and then Border (P,N,N - Period'Result)
                 and then (for all K in N - Period'Result + 1 .. N-1 =>
                             not Border (P,N,K))));

   --  Is a suffix of P (1 .. N) followed by X a prefix of length K?
   function Fits (P : Bytes; N : Count; X : Stream_Element; K : Count) return Boolean is
     (K = 0 or else (K <= N + 1 and then P (K) = X and then Border (P,N,K-1)))
   with Ghost => Static, Pre => Has_Prefix (P,N) and then N < P'Last;

   function Longest (P : Bytes; N : Count; X : Stream_Element; K : Count) return Boolean is
     (Fits (P,N,X,K) and then (for all J in K + 1 .. N + 1 => not Fits (P,N,X,J)))
   with Ghost => Static, Pre => Has_Prefix (P,N) and then N < P'Last;

   function Blocks (Length : Count) return Natural is
     (if Length <= 8 then 0 else Natural ((Length - 2) / 16) + 1);

   type Block is private;
   type Table is array (Positive range <>) of Block;
   function Valid (P : Bytes; T : Table) return Boolean
   with Ghost => Static;
   procedure Build (P : Bytes; T : out Table)
   with Pre => (Static => Has_Prefix (P,0) and then T'First = 1 and then T'Length = Blocks (P'Last)),
        Post => (Static => Valid (P,T));

   function Extend (P : Bytes; T : Table; N : Count; X : Stream_Element) return Count
   with Pre => (Static => Has_Prefix (P,N) and then N < P'Last and then Valid (P,T)),
        Post => (Static => Extend'Result <= N+1 and then Longest (P,N,X,Extend'Result));

private
   type Markers is array (Offset range 0 .. 31) of Boolean with Pack;
   type Block is record
      Anchor : Natural;
      Mark : Markers;
   end record;
end Rewrite_Prefixes;
