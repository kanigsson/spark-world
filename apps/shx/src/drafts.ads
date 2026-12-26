with Editing; use Editing;
with Codec;

package Drafts
  with SPARK_Mode, Always_Terminates
is
   subtype Digest is String (1 .. 64);
   type Recovery is (None, Available, Changed, Unreadable);
   function Classify
     (Raw : Codec.Bytes; Size : Integer; Base : Digest) return Recovery
   is (if Size = -1
       then None
       elsif Size not in 65 .. Codec.Max_Bytes
       then Unreadable
       elsif Raw (1 .. 64) = Base
       then Available
       else Changed);

   --  Wire format shared with the original shx drafts. Each endpoint
   --  starts with a space and has one to six decimal digits.
   function Number (P : Position) return String
   is (if P < 10
       then [1 => Character'Val (48 + P)]
       else Number (P / 10) & Character'Val (48 + P mod 10))
   with
     Subprogram_Variant => (Decreases => P),
     Post               =>
       Number'Result'First = 1
       and Number'Result'Length in 1 .. 6
       and (if P < 100_000 then Number'Result'Length <= 5)
       and (if P < 10_000 then Number'Result'Length <= 4)
       and (if P < 1_000 then Number'Result'Length <= 3)
       and (if P < 100 then Number'Result'Length <= 2)
       and (if P < 10 then Number'Result'Length = 1);
   function Header (Base : Digest; S : Selection) return String
   is (Base & ' ' & Number (S.Anchor) & ' ' & Number (S.Head) & ASCII.LF)
   with Post => Header'Result'Length in 69 .. 79 and Header'Result'First = 1;
   type Field is record
      Value : Natural range 0 .. Max + 1;
      Stop  : Positive range 1 .. 80;
   end record;
   function Scan
     (Raw : Codec.Bytes; I : Positive; Acc, Remaining : Natural) return Field
   is (if Raw (I) not in '0' .. '9'
       then (Acc, I)
       elsif Remaining = 0
         or else Acc * 10 + Character'Pos (Raw (I)) - 48 > Max + 1
       then (0, I)
       else
         Scan
           (Raw,
            I + 1,
            Acc * 10 + Character'Pos (Raw (I)) - 48,
            Remaining - 1))
   with
     Pre                =>
       Remaining <= 6 and Acc <= Max + 1 and I <= 80 - Remaining,
     Subprogram_Variant => (Decreases => Remaining),
     Post               => Scan'Result.Stop in I .. I + Remaining;
   type Metadata is record
      Size : Natural range 0 .. 79 := 0;
      S    : Selection;
   end record;
   function Parse (Raw : Codec.Bytes; Size : Natural) return Metadata
   is (declare
         A : constant Field := Scan (Raw, 66, 0, 6);
         H : constant Field := Scan (Raw, A.Stop + 1, 0, 6);
       begin
         (if H.Stop <= Size
            and then Raw (65) = ' '
            and then Raw (A.Stop) = ' '
            and then Raw (H.Stop) = ASCII.LF
            and then A.Value > 0
            and then H.Value > 0
          then (H.Stop, (A.Value, H.Value))
          else (others => <>)))
   with Post => Parse'Result.Size <= Size;
   function Usable (Header : Metadata; N : Length) return Boolean
   is (Header.Size /= 0 and Last (Header.S) <= N + 1);

   procedure Pack
     (Base : Digest;
      B    : Text;
      N    : Length;
      S    : Selection;
      CRLF : Boolean;
      Raw  : in out Codec.Bytes;
      Size : out Natural)
   with
     Pre  => Last (S) <= N + 1,
     Post =>
       (Runtime => Size in 69 .. Codec.Max_Bytes,
        Static  =>
          (declare
             H : constant String := Header (Base, S);
           begin
             Raw (1 .. H'Length) = H
             and Raw (H'Length + 1 .. Size) = Codec.Encoded (B, N, CRLF)));

   use type Codec.Status;
   procedure Unpack
     (Raw   : Codec.Bytes;
      Size  : Natural;
      B     : out Text;
      N     : out Length;
      S     : out Selection;
      CRLF  : out Boolean;
      Error : out Codec.Status;
      Good  : out Boolean)
   with
     Pre  => Size <= Codec.Max_Bytes,
     Post =>
       (Runtime => (if Good then Last (S) <= N + 1),
        Static  =>
          (declare
             H : constant Metadata := Parse (Raw, Size);
           begin
             Codec.Decoded (Raw (H.Size + 1 .. Size), B, N, CRLF, Error)
             and Good = (Usable (H, N) and Error = Codec.OK)
             and S = H.S));
end Drafts;
