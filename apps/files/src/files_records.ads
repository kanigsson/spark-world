with Ion; use Ion;
with Ion.Builders;

package Files_Records
  with SPARK_Mode
is
   type Entry_Kind is (Regular_File, Directory, Symlink, Special);
   function Kind_Name (Value : Entry_Kind) return String;
   procedure Encode
     (Path                 : String;
      Kind                 : Entry_Kind;
      Metadata, Size_Known : Boolean;
      Size                 : Word;
      Buffer               : in out String;
      P                    : in out Builders.State;
      Status               : in out Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       Buffer'Last < Positive'Last and then Builders.Valid (P, Buffer'Length),
     Post   => Builders.Valid (P, Buffer'Length);
   --  A tree node remains open while the caller emits nested children.
   procedure Open_Node
     (Path                 : String;
      Kind                 : Entry_Kind;
      Metadata, Size_Known : Boolean;
      Size                 : Word;
      Buffer               : in out String;
      P                    : in out Builders.State;
      Status               : in out Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       Buffer'Last < Positive'Last and then Builders.Valid (P, Buffer'Length),
     Post   => Builders.Valid (P, Buffer'Length);
   procedure Close_Node
     (Kind     : Entry_Kind;
      Complete : Boolean;
      Buffer   : in out String;
      P        : in out Builders.State;
      Status   : in out Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       Buffer'Last < Positive'Last and then Builders.Valid (P, Buffer'Length),
     Post   => Builders.Valid (P, Buffer'Length);
   procedure Describe
     (Metadata, Tree : Boolean;
      Buffer         : in out String;
      P              : in out Builders.State;
      Status         : in out Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       Buffer'Last < Positive'Last and then Builders.Valid (P, Buffer'Length),
     Post   => Builders.Valid (P, Buffer'Length);
end Files_Records;
