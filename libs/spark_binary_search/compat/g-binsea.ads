with Spark_Binary_Search;

--  A package renaming would conflict with the installed g-binsea.adb.

package GNAT.Binary_Search
  with SPARK_Mode, Elaborate_Body
is
   generic function Index renames Spark_Binary_Search.Index;
   generic function Leftmost renames Spark_Binary_Search.Leftmost;
   generic function Rightmost renames Spark_Binary_Search.Rightmost;
end GNAT.Binary_Search;
