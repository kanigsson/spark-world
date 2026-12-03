with Ada.Text_IO;       use Ada.Text_IO;
with Geometry;          use Geometry;
with Geometry.Delaunay; use Geometry.Delaunay;
with Geometry.Hulls;    use Geometry.Hulls;
with Geometry.Pairs;    use Geometry.Pairs;
with Geometry.Polygons; use Geometry.Polygons;

procedure Review_Contracts is
   A         : constant Point := (0, 0);
   B         : constant Point := (4, 0);
   C         : constant Point := (4, 4);
   D         : constant Point := (0, 4);
   E         : constant Point := (2, 0);
   Sites     : constant Point_Array (8 .. 12) := [A, B, C, D, A];
   Square    : constant Point_Array := [A, B, C, D];
   Edge_Site : constant Point_Array := [A, B, C, D, E];
   Empty     : constant Point_Array (2 .. 1) := [];
   Lo        : constant Coordinate := Coordinate'First;
   Hi        : constant Coordinate := Coordinate'Last;
   Moving    : constant Point_Array (Positive'Last - 2 .. Positive'Last) :=
     [A, B, (5, 0)];
   Enabled   : Boolean := False;
   function Mark return Boolean is
   begin
      Enabled := True;
      return True;
   end Mark;
begin
   pragma Assert (Mark);
   if not Enabled then
      raise Program_Error with "enable assertion checking";
   end if;

   pragma Assert (In_Circle (A, B, C, (2, 2)) = Positive_Sign);
   pragma Assert (In_Circle (C, B, A, (2, 2)) = Negative);
   pragma Assert (In_Circle (A, B, C, D) = Zero);
   pragma
     Assert
       (Orientation ((Lo, Lo), (Hi, Hi - 1), (Hi - 1, Hi - 2)) = Negative);
   pragma Assert (not Intersects ((0, 0), (1, 1), (2, 2), (3, 3)));
   pragma Assert (Intersects (A, A, A, B) and not Intersects (A, A, D, C));
   pragma
     Assert
       (Locate (Empty, A) = Outside
          and Locate ([A], A) = Geometry.Polygons.Boundary);
   pragma
     Assert
       (Locate (Square, (2, 2)) = Inside
          and Locate (Square, E) = Geometry.Polygons.Boundary);
   pragma Assert (Signed_Twice_Area ([A, D, C, B]) = -32);

   pragma Assert (Is_Closest (Sites, (8, 12)));
   pragma
     Assert
       (not Is_Closest (Sites, (8, 8)) and not Is_Closest (Sites, (9, 10)));
   pragma Assert (Is_Closest (Square, (1, 2)) and Is_Closest (Square, (1, 4)));
   pragma Assert (not Valid (Sites, (1, 2)));
   pragma Assert (Separation (Moving, Closest (Moving)) = 1);
   pragma Assert (Separation (Moving, Reference (Moving)) = 1);

   pragma Assert (Is_Envelope (Edge_Site, [A, B, C], Lower));
   pragma Assert (not Is_Envelope (Edge_Site, Empty, Lower));
   pragma Assert (not Is_Envelope (Edge_Site, [A, C], Lower));
   pragma Assert (not Is_Envelope (Edge_Site, [A, E, B, C], Lower));
   pragma Assert (not Is_Envelope (Edge_Site, [A, (4, -1), C], Lower));
   pragma Assert (Convex_Hull (Empty).Lower_Count = 0);
   pragma Assert (Envelope ([A, A, A], Upper) = [A]);

   pragma
     Assert (Is_Face (Sites, (8, 9, 10)) and Is_Face (Sites, (8, 10, 11)));
   pragma
     Assert
       (not Is_Face (Sites, (8, 9, 11)) and not Is_Face (Sites, (9, 10, 11)));
   pragma
     Assert
       (not Is_Face (Sites, (12, 9, 10)) and not Is_Face (Sites, (8, 10, 9)));
   pragma Assert (not Is_Face ([A, B, C, (2, 2)], (1, 2, 3)));
   pragma Assert (not Is_Face ([A, E, B], (1, 2, 3)));
   declare
      Mesh : constant Triangle_Array := Triangulate (Sites);
   begin
      pragma Assert (Mesh'Length = 2);
      pragma Assert (Geometry.Delaunay.Model.Complete (Sites, 0, Mesh));
      pragma Assert (not Geometry.Delaunay.Model.Complete (Sites, 0, []));
      pragma
        Assert (not Geometry.Delaunay.Model.Complete (Sites, 0, [Mesh (1)]));
      pragma
        Assert
          (not Geometry.Delaunay.Model.Complete
                 (Sites, 0, [Mesh (1), Mesh (1)]));
      pragma
        Assert
          (not Geometry.Delaunay.Model.Complete
                 (Sites, 0, [Mesh (2), Mesh (1)]));
   end;
   pragma
     Assert
       (Triangulate (Moving)'Length = 0 and Triangulate (Empty)'Length = 0);
   Put_Line ("Contract witnesses passed");
end Review_Contracts;
