with Ada.Text_IO;          use Ada.Text_IO;
with Character_Diffs;      use Character_Diffs;
with Character_Alignments; use Character_Alignments;

procedure Alignments_CLI is
begin
   while not End_Of_File loop
      declare
         A        : constant Sequence := Sequence (Get_Line);
         B        : constant Sequence := Sequence (Get_Line);
         Match    : constant Integer := Integer'Value (Get_Line);
         Mismatch : constant Integer := Integer'Value (Get_Line);
         Gap      : constant Natural := Natural'Value (Get_Line);
         Steps    : Moves (1 .. A'Length + B'Length);
         Item     : Alignment;
      begin
         for Mode in Algorithm loop
            Align (A, B, Mode, (Match, Mismatch, Gap), Steps, Item);
            Put
              (Item.Start.X'Image
               & Item.Start.Y'Image
               & Item.Finish.X'Image
               & Item.Finish.Y'Image
               & " "
               & Item.Value'Image
               & " ");
            for Step of Steps (Item.First .. Steps'Last) loop
               Put
                 (Character'
                    (case Step is
                       when Pair   => 'P',
                       when Delete => 'D',
                       when Insert => 'I'));
            end loop;
            New_Line;
         end loop;
      end;
   end loop;
end Alignments_CLI;
