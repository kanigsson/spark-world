with Spark_Regpat.Codec;
with Regpat_Syntax; use Regpat_Syntax;

private package Spark_Regpat.Segments
  with SPARK_Mode, Preelaborate, Always_Terminates
is
   --  Byte intervals are half-open. Stepping off the end of an
   --  incomplete instruction consumes the remainder of the interval.
   function Next (PC, Stop : Address; H : Instruction) return Address
   is (Natural'Min (Stop, PC + Cost (H)))
   with Inline, Pre => PC < Stop, Post => Next'Result in PC + 1 .. Stop;

   type Target is (Alternative, Closing);
   function Delimits
     (Op : Opcode; Depth : Address; Mode : Target) return Boolean
   is (Depth = 0 and then (Op = Close or (Mode = Alternative and Op = Bar)))
   with Inline;

   function Nesting (Op : Opcode; Depth : Address) return Address
   is (case Op is
         when Open   => Depth + 1,
         when Close  => Depth - 1,
         when others => Depth)
   with
     Inline,
     Pre  => Depth < Max_Code and (if Op = Close then Depth > 0),
     Post => Nesting'Result <= Depth + 1;

   function Delimiter
     (Code : Tape; PC, Stop, Depth : Address; Mode : Target) return Address
   is (if PC = Stop
       then Stop
       else
         (declare
            H : constant Instruction := Codec.Decode (Code, PC);
          begin
            (if Delimits (H.Op, Depth, Mode)
             then PC
             else
               Delimiter
                 (Code,
                  Next (PC, Stop, H),
                  Stop,
                  Nesting (H.Op, Depth),
                  Mode))))
   with
     Ghost              => Static,
     Pre                => PC <= Stop and Depth <= PC,
     Post               => Delimiter'Result in PC .. Stop,
     Subprogram_Variant => (Decreases => Stop - PC);

   function Find
     (Code : Tape; First, Stop : Address; Mode : Target) return Address
   with Pre => First <= Stop, Post => Find'Result in First .. Stop;
   pragma
     Postcondition
       (Static => Find'Result = Delimiter (Code, First, Stop, 0, Mode));
end Spark_Regpat.Segments;
