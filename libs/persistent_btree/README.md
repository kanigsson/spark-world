# Persistent B+ tree

`B_Plus_Trees` stores up to 4,096 distinct unsigned 32-bit keys with unsigned
32-bit values. Zero is a valid key and value. `B_Plus_Trees.Files` publishes a
whole transaction with one selector write. Readers can keep an immutable
snapshot while preparing the next one. The file package manages one open
database per process and requires serialized calls.

## Example

Use `with "../../libs/persistent_btree/persistent_btree.gpr";` in a project
at the repository's usual depth. This example inserts a pair into an existing
file. Use `Files.Create` once for a new path. Creation fails if the file exists.

```ada
with Ada.Command_Line;
with B_Plus_Trees; use B_Plus_Trees;
with B_Plus_Trees.Files;

procedure Example is
   M      : Map;
   Status : Outcome;
   N      : Count;
   OK     : Boolean;
begin
   Files.Open ("example.db", OK);
   if not OK then
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
      return;
   end if;
   M := Contents (Files.Snapshot);
   Put (M, 42, 0, Status, N);
   if Status /= Full then
      Files.Commit (M, OK);
   end if;
   if Files.Is_Open then
      Files.Close;
   end if;
   if Status = Full or not OK then
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
   end if;
end Example;
```

- Start from `Contents (Files.Snapshot)` to edit the current data. A default
  `Map` is empty. Discarding an edit requires no file operation. Committing
  a stale map replaces the whole file's logical contents, so the caller owns
  transaction ordering.
- `Put` reports `Inserted`, `Replaced` or `Full`. Replacement works even at
  capacity. `Full` leaves the map untouched. `Delete` reports whether the key
  existed. Both return the number of smaller keys before the operation.
- `Pack` builds an in-memory tree from a map. `Find` returns presence, value
  and rank. `Files.Find` queries the published tree directly. For a range
  scan, take a snapshot, start at `Lower_Bound (T, K) + 1` and read `Item`
  from its contents through `Length`. Ranks are zero-based, items one-based.
- On success `Commit` publishes the exact input map. An I/O error closes the
  file and returns `OK = False`. Reopen to learn which version survived.
  In particular a failed final flush can leave the new version visible.

[Pair_Client](tests/pair_client.adb) is a proved client that updates two
existing keys and preserves all other bindings.

## Layout and costs

The sorted leaf records occupy a contiguous array. Each internal entry is
the inclusive maximum key of a child. Child locations and the next leaf are
implicit in the packed layout. Pages hold up to 16 entries. If the last
page of a level would be less than half full, it borrows enough entries from
its predecessor to reach eight. A lone page needs no redistribution. The
tree has one level through 16 entries, two through 256, and three thereafter.

A lookup visits at most two arrays of 16 separators and binary searches
one leaf. The open file keeps the data in memory. Edits shift a suffix of
the transaction's sorted array, so inserting or deleting can take linear
time. Commit bulk-loads the index, rebalancing all pages at once. It writes
32,768 bytes of leaf storage, 1,096 bytes of metadata and a one-byte selector
even for a single replacement. This is intended for small maps with batched
updates. Space is bounded by two banks plus the selector block, 77,824 bytes
on disk. The inactive bank may contain earlier values after deletion.

## Commit and recovery

The Linux adapter uses native-endian words and a nonblocking exclusive
advisory file lock. The first 4,096 bytes are reserved for the selector.
Each bank has one metadata block followed by eight blocks of leaf storage.

1. Write the new leaf records and index to the inactive bank.
2. Flush the file to make the new bank durable before publishing it.
3. Publish the one-byte selector and flush it before returning success.

Opening the file flushes any pending selector from an interrupted writer
before the old bank can be reused. It reads only the selected bank, checks
the version, bounds, key order and active separators, and rejects malformed
images. No replay or reconstruction of the other bank is needed.

The proof assumes a previously initialized valid file, writes confined to
their addressed regions, a durable ordering barrier on successful flush,
and a selector that survives interruption as its old or new value. The bulk
writes can tear. File creation and directory durability, storage corruption,
concurrent external writers and the actual behavior of the OS and hardware
are outside this model. The format has no checksum. Structural validation
cannot detect arbitrary value changes.

## Verification

Run `make build`, `make test`, `make test-contracts`, `make flow`, `make prove`
and `make format-check` here. Tests use Python 3, Linux, a C compiler and
GNU linker wrapping.

SPARK proves the exact ordered sequence after each edit, page occupancy,
separator construction, rank and lookup, and the index header round trip.
The [commit contract](src/b_plus_trees-files.ads) uses `Program_Exit` to
prove that recovery observes either the entire old snapshot or the entire
new map in a valid tree. The client proves the same property for its pair
of replacements. The [file adapter](src/b_plus_trees-files-io.adb) is trusted
to implement the device contracts, including loading the selected bank.

Tests compare edits and queries with a Python map and decode the persisted
rows and separators independently. Only the normal build runs the full
4,096-key sweep because executable ghost contracts add substantial work.
Both builds interrupt processes before and after writes and flushes, inject
short writes and errors, reopen the file and reuse the inactive bank. These
are process and I/O fault tests. They do not simulate a physical power cut.
