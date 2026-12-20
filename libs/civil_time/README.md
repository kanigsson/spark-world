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
