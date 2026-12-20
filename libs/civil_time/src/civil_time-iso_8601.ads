with Civil_Time.Dates; use Civil_Time.Dates;
with Civil_Time.Times; use Civil_Time.Times;

--  One extended, millisecond-precision profile. Parsers consume the
--  entire input and accept any String lower bound.

package Civil_Time.ISO_8601
  with Pure, SPARK_Mode, Always_Terminates
is
   subtype Date_Text is String (1 .. 10);
   subtype Time_Text is String (1 .. 12);

   type Time_Result (Valid : Boolean := False) is record
      case Valid is
         when True =>
            Value : Time_Of_Day;

         when False =>
            null;
      end case;
   end record;

   --  YYYY-MM-DD and hh:mm:ss.sss
   function Parse_Date (Text : String) return Date_Result;
   function Parse_Time (Text : String) return Time_Result;

   function Image (D : Date) return Date_Text
   with Post => (Static => Parse_Date (Image'Result) = (True, D));
   function Image (T : Time_Of_Day) return Time_Text
   with Post => (Static => Parse_Time (Image'Result) = (True, T));

   --  Offset is local time minus UTC. Z and +00:00 denote UTC.
   --  -00:00 denotes an unknown offset and survives a round trip.
   type UTC_Offset (Known : Boolean := False) is record
      case Known is
         when True =>
            Minutes : Integer range -1439 .. 1439;

         when False =>
            null;
      end case;
   end record;

   type Offset_Result (Valid : Boolean := False) is record
      case Valid is
         when True =>
            Value : UTC_Offset;

         when False =>
            null;
      end case;
   end record;

   function Parse_Offset (Text : String) return Offset_Result;
   function Image (O : UTC_Offset) return String
   with
     Post =>
       (Static =>
          Image'Result'First = 1
          and then Image'Result'Length in 1 | 6
          and then Parse_Offset (Image'Result) = (True, O));

   type Timestamp is record
      Local  : Moment;
      Offset : UTC_Offset;
   end record;

   type Timestamp_Result (Valid : Boolean := False) is record
      case Valid is
         when True =>
            Value : Timestamp;

         when False =>
            null;
      end case;
   end record;

   --  YYYY-MM-DDThh:mm:ss.sss followed by Z or a signed hh:mm.
   function Parse (Text : String) return Timestamp_Result
   is (if Text'Length not in 24 | 29
       then (Valid => False)
       else
         (declare
            F : constant Positive := Text'First;
            D : constant Date_Result := Parse_Date (Text (F .. F + 9));
            T : constant Time_Result := Parse_Time (Text (F + 11 .. F + 22));
            O : constant Offset_Result :=
              Parse_Offset (Text (F + 23 .. Text'Last));
          begin
            (if Text (F + 10) = 'T'
               and then D.Valid
               and then T.Valid
               and then O.Valid
             then (True, ((D.Value, T.Value), O.Value))
             else (Valid => False))));

   function Image (X : Timestamp) return String
   with
     Post =>
       (Static =>
          Image'Result'First = 1
          and then Image'Result'Length in 24 | 29
          and then Parse (Image'Result) = (True, X));

   --  Fails if the offset is unknown or the UTC date is out of range.
   function To_UTC (X : Timestamp) return Moment_Result
   is (if X.Offset.Known
       then Add (X.Local, -(Milliseconds (X.Offset.Minutes) * 60_000))
       else (Valid => False));
end Civil_Time.ISO_8601;
