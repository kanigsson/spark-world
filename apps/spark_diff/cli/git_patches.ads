with Ada.Strings.Unbounded;

package Git_Patches is
   Rejected : exception;
   type File_Action is (Modify, Create, Delete);
   type File_Change is record
      Action             : File_Action := Modify;
      Old_Name, New_Name : Ada.Strings.Unbounded.Unbounded_String;
      Old_Mode, New_Mode : Natural := 0;
      First, Last        : Natural := 0;
   end record;

   function Is_Git (Patch : String) return Boolean;

   --  Read one unified or default-prefix Git file section. First .. Last indexes the
   --  unified payload in Patch. An empty payload denotes a metadata-only edit.
   procedure Next
     (Patch : String; Cursor : in out Positive; File : out File_Change);

   function Apply (Old, Patch : String) return String;
   function Apply (Old, Patch : String; File : File_Change) return String;
end Git_Patches;
