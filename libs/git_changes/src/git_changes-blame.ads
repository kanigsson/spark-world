with Ada.Containers.Vectors;
with Ada.Strings.Unbounded;
with Git_Changes.Snapshots;

--  Line provenance: for every line of one file in one snapshot, the commit
--  that last changed it and where the line was in that commit's version of
--  the file. Git follows the line across renames and moves within the file,
--  so the original path need not be the path that was asked about.
--
--  This is what walking back through history from a line needs: the commit
--  names the snapshot to go to, and the original path and line name the
--  position to arrive at.

package Git_Changes.Blame is

   type Annotation is private;

   function Count (Item : Annotation) return Natural;
   --  The full object name of the commit that introduced the line. A line
   --  of the working tree that no commit contains yet has the all-zero
   --  name; Is_Uncommitted says so.
   function Commit_Id (Item : Annotation; Line : Positive) return String
   with Pre => Line <= Count (Item);
   function Is_Uncommitted (Item : Annotation; Line : Positive) return Boolean
   with Pre => Line <= Count (Item);
   function Original_Line (Item : Annotation; Line : Positive) return Positive
   with Pre => Line <= Count (Item);
   function Original_Path
     (Item : Annotation; Line : Positive) return Byte_String
   with Pre => Line <= Count (Item);
   function Author (Item : Annotation; Line : Positive) return Byte_String
   with Pre => Line <= Count (Item);
   --  Author date in ISO short form, in UTC.
   function Author_Date (Item : Annotation; Line : Positive) return String
   with Pre => Line <= Count (Item);
   function Summary (Item : Annotation; Line : Positive) return Byte_String
   with Pre => Line <= Count (Item);

   --  Annotate one path of a tree or working-tree snapshot. The index has
   --  no blame of its own in Git, and is refused as an unsupported
   --  comparison rather than answered for the working tree.
   procedure Load
     (Repository : Git_Changes.Repository;
      Snapshot   : Git_Changes.Snapshots.Snapshot;
      Path       : Byte_String;
      Options    : Capture_Options := Default_Options;
      Result     : out Annotation;
      Error      : out Error_Info)
   with Pre => Is_Open (Repository);

private
   type Line_Entry is record
      Identity : Ada.Strings.Unbounded.Unbounded_String;
      Original : Positive := 1;
      Path     : Ada.Strings.Unbounded.Unbounded_String;
      Wrote    : Ada.Strings.Unbounded.Unbounded_String;
      Date     : Ada.Strings.Unbounded.Unbounded_String;
      Title    : Ada.Strings.Unbounded.Unbounded_String;
   end record;
   package Entry_Vectors is new
     Ada.Containers.Vectors
       (Index_Type   => Positive,
        Element_Type => Line_Entry);
   type Annotation is record
      Lines : Entry_Vectors.Vector;
   end record;
end Git_Changes.Blame;
