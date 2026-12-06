with Suffixes.Arrays;

package VCDIFF
  with SPARK_Mode, Always_Terminates
is
   --  Octets are Ada Characters. Input slices can retain their lower bound.
   Max_Data : constant := 2**24 - 1;
   function Safe (S : String) return Boolean
   is (S'First in 1 .. 2**28 + 1 and then S'Last in S'First - 1 .. 2**28);
   function Image_OK (S : String) return Boolean
   is (Safe (S) and S'Length <= Max_Data);
   Magic    : constant String :=
     [Character'Val (16#D6#),
      Character'Val (16#C3#),
      Character'Val (16#C4#),
      Character'Val (0),
      Character'Val (0)];

   type Interpretation (Size : Natural) is record
      Known : Boolean;
      Bytes : String (1 .. Size);
   end record;

   --  Mathematical expansion of the encoder's single-operation windows.
   --  General default-table windows are also accepted by Apply.
   function Meaning (Source, Windows : String) return Interpretation
   with
     Ghost,
     Pre                => Image_OK (Source) and Safe (Windows),
     Post               => Meaning'Result.Size <= Max_Data,
     Subprogram_Variant => (Decreases => Windows'Length);

   function Header (Patch : String) return Boolean
   is (Patch'Length >= Magic'Length
       and then Patch (Patch'First .. Patch'First + 4) = Magic)
   with Pre => Safe (Patch);

   function Size_Bound (Length : Natural) return Natural
   is (4 * Length + 64)
   with Pre => Length <= Max_Data;

   procedure Make_Patch
     (Source, Target : String; Buffer : in out String; First : out Positive)
   with
     Pre  =>
       Image_OK (Source)
       and then Source'First = 1
       and then Image_OK (Target)
       and then Safe (Buffer)
       and then Buffer'Length >= Size_Bound (Target'Length),
     Post =>
       First in Buffer'Range
       and then Header (Buffer (First .. Buffer'Last))
       and then Meaning (Source, Buffer (First + 5 .. Buffer'Last)).Known
       and then Meaning (Source, Buffer (First + 5 .. Buffer'Last)).Bytes
                = Target;

   --  Reuse the source index across revisions. Sorted order improves match
   --  selection; the round trip only needs in-range candidate positions.
   procedure Make_Patch_Indexed
     (Source, Target : String;
      SA             : Suffixes.Arrays.Positions;
      Buffer         : in out String;
      First          : out Positive)
   with
     Pre  =>
       Image_OK (Source)
       and then Source'First = 1
       and then SA'First = 1
       and then (SA'Length = 0 or SA'Length = Source'Length)
       and then (for all P of SA => P in Source'Range)
       and then Image_OK (Target)
       and then Safe (Buffer)
       and then Buffer'Length >= Size_Bound (Target'Length),
     Post =>
       First in Buffer'Range
       and then Header (Buffer (First .. Buffer'Last))
       and then Meaning (Source, Buffer (First + 5 .. Buffer'Last)).Known
       and then Meaning (Source, Buffer (First + 5 .. Buffer'Last)).Bytes
                = Target;

   type Status is (Success, Invalid_Patch, Unsupported, Output_Too_Small);
   procedure Apply
     (Source, Patch : String;
      Target        : in out String;
      Used          : out Natural;
      Result        : out Status)
   with
     Pre  => Image_OK (Source) and Safe (Patch) and Safe (Target),
     Post =>
       Used <= Target'Length
       and then (if Header (Patch)
                 then
                   (declare
                      M : constant Interpretation :=
                        Meaning
                          (Source, Patch (Patch'First + 5 .. Patch'Last));
                    begin
                      (if M.Known and then M.Size <= Target'Length
                       then
                         Result = Success
                         and then Used = M.Size
                         and then Target
                                    (Target'First .. Target'First - 1 + Used)
                                  = M.Bytes)));
end VCDIFF;
