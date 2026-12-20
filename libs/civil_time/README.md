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
