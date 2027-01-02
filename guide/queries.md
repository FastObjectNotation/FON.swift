# Queries and indexed reads in Swift

## Querying and editing a dump

```swift
import FON


let source: String = "groupId=i:37,score=i:20\ngroupId=i:1,score=i:10\ngroupId=i:40,score=i:30\n"
let dump: FonDump = try FonDump.deserialize(from: source)
let query: FonSelect = try FonSelect(
    "SELECT score WHERE groupId IN (37, 40) AND score BETWEEN 20 AND 50 ORDER BY score DESC LIMIT 10"
)
let rows: [FonDump.Element] = try dump.select(query)
let ids: [UInt64] = try dump.selectIds(query)  // [2, 0]
if let first: FonDump.Element = rows.first {
    print(try first.collection.getInt(key: "score"))  // 30
}
let updated: Int = try dump.execute("UPDATE SET score = score + 5 WHERE groupId = 37")
let deleted: Int = try dump.execute("DELETE WHERE groupId = 1")
```

`select` and `selectIds` accept either a query string or a reusable `FonSelect`.
Call `query.matches(record)` to check only its `WHERE` clause on an owned collection
or a live view. `select` gives each matching row an owned projection and its original
64-bit ID. Missing projected fields are omitted. A path like `meta.score` becomes a
literal key named `meta.score` in the projection. `SELECT *` preserves the original
structure. `selectIds` skips copying field values.

Matches appear in ascending ID order unless `ORDER BY` is present. `LIMIT` applies
after ordering. Comparisons support `IN`, inclusive `BETWEEN`, `EXISTS(path)`,
`AND` and `OR`. Field names are case-sensitive. Keywords ignore case.

`execute` accepts `UPDATE` and `DELETE` with a required `WHERE` clause and returns
the matched count. Each update preserves the field type. A missing target, invalid
operand, overflow or division by zero aborts the whole edit. An update keeps record
views valid and makes nested views of affected records stale. A delete makes views
of affected records stale. Save later with `serialize(toFile:)`.

## Reading a large file with an index

```swift
import FON


let records: FonIndexedFile = try FonIndexedFile(path: "records.fon", fields: ["groupId"])
let first: FonCollection? = try records.get(at: 0)
let range: Range<UInt64>? = try records.byteRange(at: 0)
let ids: [UInt64]? = try records.lookup(field: "groupId", value: .int(37))
let matches: [FonDump.Element] = try records.select("SELECT score WHERE groupId = 37")
try records.createIndex(field: "category")
try records.detach()
try records.rebind(path: "records.fon")
```

Open a path read-only or pass `bytes: [UInt8]` to copy an in-memory source. Opening
scans the source once and keeps record offsets and optional top-level scalar indexes
in memory. It creates no sidecar files. `get(at:)` parses one owned record and returns
`nil` for an absent ID. `byteRange(at:)` returns a half-open byte range. A lookup
returns IDs in file order, `[]` for an indexed value with no matches and `nil` when
there is no usable index for the probe.

An indexed equality or `IN` condition narrows the candidate records. Queries read
whole candidate lines and parse the required values. Request `SELECT *` or use
`get(at:)` to validate an entire record. `createIndex(field:)` and
`execute("CREATE INDEX ON category")` add an in-memory index with another scan. Pass
known fields at open time to build them together.

Keep the file unchanged while it is open. `detach()` releases the source and keeps
the count, ranges and field lookups available. Rebind by path or bytes only when
the source is identical, including line endings. Rebinding verifies the length and checksum.
Reopen to rebuild the index after a change. The application decides when to open,
load records, create indexes, detach and rebind.

## Deferred fields

Use `FonLazyFile` to open a document while leaving selected values on disk.
Opening scans all bytes once and keeps an in-memory directory of top-level
fields. A byte-array source is copied in full. Use a file path for bounded
input buffering. No index or cache files are created.

```swift
let file: FonLazyFile = try FonLazyFile(path: "records.fon", fields: ["history"], aboveBytes: 1_048_576)
let first: FonCollection = try file.get(at: 0)
let loaded: Int = try file.preload(maxBytes: 65_536)
let payload: FonCollection = try file.load(at: 0, field: "payload")
try file.unload(at: 0, field: "payload")
let changes: FonCollection = try FonCollection.deserialize(from: "score=i:42")
try file.update(at: 0, changes: changes)
try file.saveNew(path: "updated.fon")
```

Confine a file to one actor or serial queue, including background calls.

The opening policy defers RAW by default. A matching type letter, a named
field or a size above the limit defers that field. Use an empty type string
to select by name or size alone. Arrays and nested objects load as a unit.
Sizes count encoded bytes, including quotes and brackets.

Preloading selects remaining fields by type or name, then applies the
inclusive size limit to each value. Omit both filters to select all types.
Call it again without a size limit to finish loading. Earlier successful
batches remain available if a later batch fails.

Use `fields` to inspect original offsets, sizes, types and current load
and edit flags. `get` returns a snapshot of loaded fields. Loading one field
returns a separate one-field snapshot. `update` replaces existing top-level
fields. Edited fields cannot be unloaded.

Keep the source unchanged. Range reads check file metadata and the selected
bytes. `verify` checks the full source checksum. A checksum detects changes
since opening. It cannot validate a payload that was already malformed.
Decoding errors may surface only on load. Reopen after a checkout or merge.

Use `saveNew` to stream the complete document to a new path. Unchanged bytes
are copied directly, including deferred values. Existing paths are refused.
Serializing the full document into memory allocates the complete output.
