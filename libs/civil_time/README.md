# Civil_Time

The proleptic Gregorian calendar for years 1 through 9999. The same
leap-year rule applies before and after the historical calendar change.
There is no year zero. Validate untrusted components with `Valid_Date`
before constructing a `Date`. [Ion](../../libs/ion) uses the same month
lengths for its binary timestamps.

Run `make test prove` with the [pinned FSF tools](../../tools/toolchain.mk).
