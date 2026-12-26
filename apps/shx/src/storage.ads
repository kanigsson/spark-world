with Drafts;
with Editing; use Editing;

package Storage
  with SPARK_Mode => Off
is
   File_Error : exception;
   Conflict   : exception;
   subtype Recovery is Drafts.Recovery;
   procedure Open
     (Name : String; B : out Text; N : out Length; Found : out Recovery);
   procedure Restore (B : out Text; N : out Length; S : out Selection);
   procedure Snapshot (B : Text; N : Length; S : Selection);
   procedure Discard;
   procedure Save (B : Text; N : Length);
end Storage;
