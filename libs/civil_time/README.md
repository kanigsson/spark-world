# Civil_Time

The proleptic Gregorian calendar for years 1 through 9999. The same
leap-year rule applies before and after the historical calendar change.
There is no year zero. Validate untrusted components with `Valid_Date`
before constructing a `Date`. [Ion](../../libs/ion) uses the same month
lengths for its binary timestamps.

Run `make test prove` with the [pinned FSF tools](../../tools/toolchain.mk).

`Civil_Time.Dates` numbers days from Monday 0001-01-01 (index 0) to
Friday 9999-12-31 (index 3,652,058). Both conversions are proved inverse.
`Days_Between (Start, Finish)` is signed. `Add_Days` returns a result
with `Valid = False` for any displacement beyond the calendar. Tests
enumerate every supported date and check both conversions against a
running count.

`Civil_Time.Times` measures signed durations in integer milliseconds.
`Since_Midnight` and `From_Midnight` convert times within a day. `Ticks`
and `From_Ticks` convert complete moments relative to the start of day
zero. Each day has exactly 86,400 seconds. `Add` checks the range before
adding, even for extreme displacements. `Elapsed` assumes both moments
are in the same time frame. There are no leap seconds or clock reads.

## Date and time text

[Civil_Time.ISO_8601](src/civil_time-iso_8601.ads) supports one fixed
profile. `Parse_Date` reads `YYYY-MM-DD`, `Parse_Time` reads
`hh:mm:ss.sss` and `Parse_Offset` reads `Z` or a signed `hh:mm` up to
23:59. `Parse` reads all three together. For example,
`2000-02-29T00:01:02.003+05:45` converts to
`2000-02-28T18:16:02.003Z`. Every field is mandatory, including the
three fractional digits. Each parser consumes the whole string and
returns `Valid = False` on malformed input.

`Image` writes UTC as `Z`, including input spelled `+00:00`. The spelling
`-00:00` preserves an unknown offset. `To_UTC` fails for an unknown
offset or a result outside the supported years. Check `Offset.Known`
to distinguish the two cases. The library uses [Ore](../../libs/ore)
for ASCII digits. The contracts prove that parsing each image recovers
the exact input value, including its offset. The tests exercise all
2,879 known offsets, the unknown case and malformed fields.
