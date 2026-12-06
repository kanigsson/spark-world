with Repo_Text;

package Repo_Edit_IO is
   procedure Edit
     (Directory, Path, Old : String;
      First, Stop          : Repo_Text.Offset;
      Replacement_File     : String;
      Apply                : Boolean);
end Repo_Edit_IO;
