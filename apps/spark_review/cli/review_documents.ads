with Ada.Containers.Vectors;
with Ada.Strings.Unbounded;
with Source_Syntax.Lexing;
with Review_Assembly;
with Text_Diffs;

package Review_Documents
  with SPARK_Mode => Off
is
   type Tokens_Ref is access Source_Syntax.Lexing.Tokens;
   package Token_Vectors is new Ada.Containers.Vectors (Positive, Tokens_Ref);
   subtype Row is Review_Assembly.Row;
   type Document is record
      Rows   : Review_Assembly.Rows_Ref;
      Styles : Token_Vectors.Vector;
      Bytes  : Ada.Strings.Unbounded.Unbounded_String;
   end record;
   function Safe (Text : String) return String;

   type Builder is limited private;
   procedure Start
     (Work : out Builder; Count : Natural; Message : String := "");
   procedure Add_File
     (Work                              : in out Builder;
      Old, New_Text, Old_Name, New_Name : String;
      Context                           : Natural;
      Method                            : Text_Diffs.Algorithm;
      Force_Header                      : Boolean := False;
      Binary                            : Boolean := False;
      Diagnostic                        : Boolean := False;
      Extra                             : String := "";
      View                              : Review_Assembly.Comparison_View :=
        Review_Assembly.Ordinary);
   procedure Finish (Work : in out Builder; D : out Document);
private
   type Files_Ref is access Review_Assembly.Changes;
   type Builder is limited record
      Message : Ada.Strings.Unbounded.Unbounded_String;
      Lines   : Natural := 0;
      Used    : Natural := 0;
      Files   : Files_Ref;
      Styles  : Token_Vectors.Vector;
      Bytes   : Natural := 0;
   end record;
end Review_Documents;
