with Ada.Containers.Vectors;
with Ada.Strings.Unbounded;
with Source_Syntax.Lexing;
with Review_Style;
with Text_Diffs;

package Review_Documents
  with SPARK_Mode => Off
is
   type Tokens_Ref is access Source_Syntax.Lexing.Tokens;
   type Row is record
      Text                             :
        Ada.Strings.Unbounded.Unbounded_String;
      Styles                           : Tokens_Ref := null;
      Kind                             : Review_Style.Polarity :=
        Review_Style.Context;
      File_Start, Hunk_Start, Metadata : Boolean := False;
   end record;
   package Row_Vectors is new Ada.Containers.Vectors (Positive, Row);
   type Document is record
      Rows  : Row_Vectors.Vector;
      Bytes : Ada.Strings.Unbounded.Unbounded_String;
   end record;
   function Safe (Text : String) return String;
   procedure Append
     (D          : in out Document;
      Text       : String;
      Kind       : Review_Style.Polarity := Review_Style.Context;
      Styles     : Tokens_Ref := null;
      File_Start : Boolean := False;
      Hunk_Start : Boolean := False;
      Metadata   : Boolean := False);
   procedure Add_Message (D : in out Document; Message : String);
   procedure Add_File
     (D                                 : in out Document;
      Old, New_Text, Old_Name, New_Name : String;
      Context                           : Natural;
      Method                            : Text_Diffs.Algorithm;
      Force_Header                      : Boolean := False;
      Binary                            : Boolean := False;
      Extra                             : String := "");
end Review_Documents;
