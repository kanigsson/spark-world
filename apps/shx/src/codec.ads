with Editing; use Editing;
with Tui.UTF8;

package Codec
  with SPARK_Mode, Always_Terminates
is
   Max_Bytes : constant := 4 * Max + 128;
   subtype Bytes is String (1 .. Max_Bytes);
   type Ending is (Unknown, Unix, Windows);
   type Status is (OK, Invalid_UTF8, Bad_Endings, Too_Large);
   type Cursor is record
      Used  : Natural range 0 .. Max_Bytes := 0;
      Style : Ending := Unknown;
      Glyph : Wide_Wide_Character := ' ';
      Error : Status := OK;
   end record;
   function Octet (Data : String; I : Positive) return Tui.Byte
   is (if I in Data'Range then Character'Pos (Data (I)) else 0);

   --  A CRLF pair consumes two bytes for one LF. After the first line
   --  break a different convention is an error, even at the end of input.
   function Step (Data : String; P : Cursor) return Cursor
   is (if P.Used >= Data'Length or P.Error /= OK
       then P
       else
         (declare
            I    : constant Positive := Data'First + P.Used;
            Left : constant Positive := Data'Length - P.Used;
            A    : constant Tui.Byte := Octet (Data, I);
            B    : constant Tui.Byte := Octet (Data, I + 1);
            C    : constant Tui.Byte := Octet (Data, I + 2);
            D    : constant Tui.Byte := Octet (Data, I + 3);
            Size : constant Natural :=
              Tui.UTF8.Sequence_Length (A, B, C, D, Left);
          begin
            (if Data (I) = ASCII.CR
             then
               (if Left < 2
                  or else Data (I + 1) /= ASCII.LF
                  or else P.Style = Unix
                then (P with delta Error => Bad_Endings)
                else (P.Used + 2, Windows, LF, OK))
             elsif Data (I) = ASCII.LF
             then
               (if P.Style = Windows
                then (P with delta Error => Bad_Endings)
                else (P.Used + 1, Unix, LF, OK))
             elsif Size = 0 or Data (I) = ASCII.NUL
             then (P with delta Error => Invalid_UTF8)
             else
               (P.Used + Size,
                P.Style,
                Wide_Wide_Character'Val (Tui.UTF8.Value (A, B, C, D, Left)),
                OK))))
   with
     Pre  => Data'Last <= Max_Bytes and P.Used <= Data'Length,
     Post =>
       Step'Result.Used <= Data'Length
       and (if P.Used < Data'Length and Step'Result.Error = OK
            then Step'Result.Used > P.Used);

   function Prefix (Data : String; N : Length) return Cursor
   is (if N = 0 then (others => <>) else Step (Data, Prefix (Data, N - 1)))
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => N),
     Pre                => Data'Last <= Max_Bytes,
     Post               => Prefix'Result.Used <= Data'Length;

   function Stopped (Data : String; P : Cursor; N : Length) return Status
   is (if P.Used = Data'Length
       then OK
       elsif N = Max
       then Too_Large
       else Step (Data, P).Error)
   with Pre => Data'Last <= Max_Bytes and P.Used <= Data'Length;

   function Decoded
     (Data : String; B : Text; N : Length; CRLF : Boolean; Error : Status)
      return Boolean
   is (declare
         P : constant Cursor := Prefix (Data, N);
       begin
         P.Error = OK
         and CRLF = (P.Style = Windows)
         and Error = Stopped (Data, P, N)
         and (if Error = OK then P.Used = Data'Length)
         and (for all I in 1 .. N =>
                Prefix (Data, I).Used > Prefix (Data, I - 1).Used
                and Element (B, I) = Prefix (Data, I).Glyph))
   with Ghost => Static, Pre => Data'Last <= Max_Bytes;

   procedure Decode
     (Data  : String;
      B     : out Text;
      N     : out Length;
      CRLF  : out Boolean;
      Error : out Status)
   with
     Pre  => Data'Last <= Max_Bytes,
     Post => (Static => Decoded (Data, B, N, CRLF, Error));

   function Unit (C : Wide_Wide_Character; CRLF : Boolean) return String
   is (if CRLF and C = LF then ASCII.CR & ASCII.LF else Tui.UTF8.Encode (C))
   with Post => Unit'Result'First = 1 and Unit'Result'Length in 1 .. 4;
   function Encoded (B : Text; N : Length; CRLF : Boolean) return String
   is (if N = 0
       then ""
       else Encoded (B, N - 1, CRLF) & Unit (Element (B, N), CRLF))
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => N),
     Post               =>
       Encoded'Result'First = 1 and Encoded'Result'Length <= 4 * N;

   procedure Encode
     (B    : Text;
      N    : Length;
      CRLF : Boolean;
      Raw  : in out Bytes;
      Size : in out Natural)
   with
     Pre  => Size <= 128,
     Post =>
       (Runtime => Size in Size'Old .. Size'Old + 4 * N,
        Static  =>
          Raw (1 .. Size'Old) = Raw'Old (1 .. Size'Old)
          and Raw (Size'Old + 1 .. Size) = Encoded (B, N, CRLF));
end Codec;
