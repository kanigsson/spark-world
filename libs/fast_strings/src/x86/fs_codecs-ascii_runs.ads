--  A fixed-size reduction followed by widening or narrowing lets GCC
--  use the full native vector width for long ASCII prefixes.

generic
   Length : Positive;
package FS_Codecs.ASCII_Runs with Pure, SPARK_Mode, Always_Terminates is
   Size : constant Positive := Length;
   subtype Narrow is String (1 .. Size);
   subtype Wide is Wide_String (1 .. Size);
   function Plain (S : Narrow) return Boolean
   with Inline, Post => Plain'Result = (for all C of S => C <= ASCII.DEL);
   function Plain (S : Wide) return Boolean
   with
     Inline,
     Post => Plain'Result = (for all C of S => Wide_Character'Pos (C) < 128);
   procedure Expand (S : Narrow; T : out Wide)
   with
     Relaxed_Initialization => T,
     Post                   =>
       T'Initialized
       and then (for all J in S'Range =>
                   Wide_Character'Pos (T (J)) = Character'Pos (S (J)));
   procedure Compress (S : Wide; T : out Narrow)
   with
     Pre                    => Plain (S),
     Relaxed_Initialization => T,
     Post                   =>
       T'Initialized
       and then (for all J in S'Range =>
                   Character'Pos (T (J)) = Wide_Character'Pos (S (J)));
end FS_Codecs.ASCII_Runs;
