# FON reference for Swift

## Format

Each line is one record: a comma-separated list of `key=type:value` pairs. A `.fon` file is a sequence of records. When a dump is loaded, each record id is the 0-based line number of its record, so an empty line is an empty record.

Parsing is strict: malformed text is an error, never a guess. An integer with trailing characters, a bool other than `0` or `1`, a missing, doubled or trailing comma, a repeated key and an unknown escape are all rejected, and an error in a dump names the line (`line 12: ...`).

```
name=s:"John",age=i:30,balance=d:1234.56
scores=i:[95,87,92],tags=s:["admin","user"]
user=o:{id=i:42,name=s:"Bob",addr=o:{city=s:"NY",zip=i:10001}}
items=o:[{id=i:1,qty=i:5},{id=i:2,qty=i:3}]
```

### Type codes

| Code | Swift type | Example                      |
|------|------------|------------------------------|
| `e`  | `UInt8`    | `count=e:255`                |
| `t`  | `Int16`    | `year=t:2024`                |
| `i`  | `Int32`    | `id=i:42`                    |
| `u`  | `UInt32`   | `flags=u:12345`              |
| `l`  | `Int64`    | `ts=l:1700000000`            |
| `g`  | `UInt64`   | `big=g:18446744073709551615` |
| `f`  | `Float`    | `ratio=f:3.14`               |
| `d`  | `Double`   | `pi=d:3.141592653589793`     |
| `s`  | `String`   | `name=s:"Hello"`             |
| `b`  | `Bool`     | `active=b:1`                 |
| `r`  | `[UInt8]`  | `data=r:"00i911"`            |
| `o`  | `FonCollection` | `user=o:{id=i:1}`       |

Every primitive and string type also has an array form (`xs=i:[1,2,3]`). `o` holds either a nested object (`{...}`) or an array of objects (`[{...},{...}]`). Raw bytes have no array form.

## Install

### Requirements

- Swift 5.9 or later.
- A stable Rust toolchain, used to build the native library from source.
- macOS 12 or later, Linux, or Windows with the MSVC toolchain.

### SwiftPM dependency

```swift
// In Package.swift
.package(url: "https://github.com/FastObjectNotation/FON.swift", from: "0.7.0"),
```

SwiftPM does not build the native library `fon_native`. Build it once from a clone:

```bash
git clone --recurse-submodules https://github.com/FastObjectNotation/FON.swift
cargo build --release --manifest-path FON.swift/native/Cargo.toml
```

Then pass the library directory to the linker, and make it visible to the loader at
run time (`DYLD_LIBRARY_PATH` on macOS, `LD_LIBRARY_PATH` on Linux, `PATH` on Windows):

```bash
swift build -Xlinker -L/path/to/FON.swift/native/target/release
```

A path dependency on that clone, `.package(path: "../FON.swift")`, finds the library
directory without the linker flag.

## API

### FonCollection

| Member | Description |
|--------|-------------|
| `init()` | Creates an empty owned collection. |
| `count: Int` | Number of fields. |
| `contains(key:) -> Bool` | `true` when `key` is present. |
| `kind(key:) -> FonKind?` | Type and array flag of a field, or `nil` when absent. |
| `keys() throws -> [String]` | Keys in insertion order. |
| `remove(key:) throws -> Bool` | Removes a field; `false` when absent. |
| `clone() throws -> FonCollection` | Returns an owned deep copy. |
| `serialize() throws -> String` | Serializes the collection to one FON line. |
| `FonCollection.deserialize(from:) throws -> FonCollection` | Parses one FON line into an owned collection. |

Each field kind has an `add`, `set` and `get` method. `add` and `set` take `key:` and `value:` and return the collection, so calls can be chained. `get` takes `key:`.

| Kind | Swift type | Methods |
|------|------------|---------|
| byte | `UInt8` | `addByte`, `setByte`, `getByte` |
| short | `Int16` | `addShort`, `setShort`, `getShort` |
| int | `Int32` | `addInt`, `setInt`, `getInt` |
| uint | `UInt32` | `addUInt`, `setUInt`, `getUInt` |
| long | `Int64` | `addLong`, `setLong`, `getLong` |
| ulong | `UInt64` | `addULong`, `setULong`, `getULong` |
| float | `Float` | `addFloat`, `setFloat`, `getFloat` |
| double | `Double` | `addDouble`, `setDouble`, `getDouble` |
| bool | `Bool` | `addBool`, `setBool`, `getBool` |
| string | `String` | `addString`, `setString`, `getString` |
| raw | `[UInt8]` | `addRaw`, `setRaw`, `getRaw` |
| byte array | `[UInt8]` | `addByteArray`, `setByteArray`, `getByteArray` |
| short array | `[Int16]` | `addShortArray`, `setShortArray`, `getShortArray` |
| int array | `[Int32]` | `addIntArray`, `setIntArray`, `getIntArray` |
| uint array | `[UInt32]` | `addUIntArray`, `setUIntArray`, `getUIntArray` |
| long array | `[Int64]` | `addLongArray`, `setLongArray`, `getLongArray` |
| ulong array | `[UInt64]` | `addULongArray`, `setULongArray`, `getULongArray` |
| float array | `[Float]` | `addFloatArray`, `setFloatArray`, `getFloatArray` |
| double array | `[Double]` | `addDoubleArray`, `setDoubleArray`, `getDoubleArray` |
| bool array | `[Bool]` | `addBoolArray`, `setBoolArray`, `getBoolArray` |
| string array | `[String]` | `addStringArray`, `setStringArray`, `getStringArray` |
| collection | `FonCollection` | `addCollection(key:value:)`, `setCollection(key:value:)`, `getCollection(key:)` |
| collection array | `[FonCollection]` | `addCollectionArray(key:value:)`, `setCollectionArray(key:value:)`, `getCollectionArray(key:)` |

`getCollection` and `getCollectionArray` return views. The `add` and `set` methods for collections transfer ownership of their argument (see Memory and lifetime).

### FonDump

| Member | Description |
|--------|-------------|
| `init()` | Creates an empty dump. |
| `count: Int` | Number of records. |
| `contains(id:) -> Bool` | `true` when a record with `id` exists. |
| `ids() throws -> [UInt64]` | Ids in ascending order. |
| `get(at:) -> FonCollection?` | Returns a view of the record with `id`, or `nil`. |
| `for (id, record) in dump` | Enumerates the records as `(id, view)` pairs in ascending id order. |
| `add(id:collection:) throws` | Adds a record. Throws `alreadyExists` when `id` is present. |
| `set(id:collection:) throws` | Adds a record, or replaces the record under `id`. |
| `replace(id:collection:) throws` | Replaces an existing record. Throws `notFound` when `id` is absent. |
| `remove(id:) throws -> Bool` | Removes a record; `false` when absent. |
| `removeMany(ids:) throws -> Int` | Removes the records that exist and returns how many were removed. |
| `select(_:maxThreads:) throws -> [Element]` | Runs a string or parsed SELECT and returns owned projections in query order. |
| `selectIds(_:maxThreads:) throws -> [UInt64]` | Runs a string or parsed SELECT and returns ordered original IDs. |
| `execute(_:maxThreads:) throws -> Int` | Applies an UPDATE or DELETE and returns the matched count. |
| `serialize(maxThreads:) throws -> String` | Serializes the dump, one record per line. |
| `serialize(toFile:maxThreads:) throws` | Writes the dump to a `.fon` file. |
| `FonDump.deserialize(from:maxThreads:) throws -> FonDump` | Parses FON text into a dump. |
| `FonDump.deserialize(fromFile:maxThreads:) throws -> FonDump` | Reads a `.fon` file. Throws `fileNotFound` when the file does not exist. |

### FonSelect and FonIndexedFile

| Member | Description |
|--------|-------------|
| `FonSelect.init(_:)` | Parses a reusable SELECT. |
| `FonSelect.matches(_:) throws -> Bool` | Tests the WHERE clause against one collection. |
| `FonIndexedFile.init(path:fields:)` | Opens a read-only file and builds requested in-memory indexes. |
| `FonIndexedFile.init(bytes:fields:)` | Opens a copy of the supplied bytes and builds requested in-memory indexes. |
| `count: Int` | Number of indexed records. |
| `get(at:) throws -> FonCollection?` | Reads an owned record by ID. |
| `byteRange(at:) throws -> Range<UInt64>?` | Returns a record's byte offsets, with an exclusive end. |
| `lookup(field:value:) throws -> [UInt64]?` | Looks up a typed `FonScalar` value in an index. |
| `select(_:maxThreads:) throws -> [FonDump.Element]` | Runs a string or parsed SELECT and returns owned projections. |
| `createIndex(field:) throws` | Adds an in-memory index on one scalar field. |
| `execute(_:) throws` | Executes a CREATE INDEX ON statement. |
| `detach() throws` | Releases the source while retaining its indexes. |
| `rebind(path:)` or `rebind(bytes:)` | Reattaches the indexes to an identical source. |

### Module-level functions and types

| Name | Description |
|------|-------------|
| `nativeVersion() -> String` | Version of the native library. |
| `setRawUnpack(_ enable: Bool)` | Turns decoding of raw blobs during parsing on or off (off by default). |
| `setMaxDepth(_ depth: Int32)` | Sets the maximum nesting depth (64 by default, at least 1). |
| `FonKind` | Struct with `type: FonType` and `isArray: Bool`, returned by `kind(key:)`. |
| `FonType` | Enum of the field types: `byte`, `short`, `int`, `uint`, `long`, `ulong`, `float`, `double`, `bool`, `string`, `raw`, `object`. |
| `FonScalar` | Typed probe for an indexed lookup with the cases `byte`, `short`, `int`, `uint`, `long`, `ulong`, `float`, `double`, `bool` and `string`. |
| `FonError` | Error enum described in Memory and lifetime. |

### FonLazyFile

[Examples and load policies](queries.md#deferred-fields) cover staged loading
and editing. Opening scans the entire source once. Only selected top-level
values are deferred. Each array or nested object is a single value.

| Operation | Behavior |
| --- | --- |
| `try FonLazyFile(path: path)` | Defers RAW by default. Select by type, name or encoded size. |
| `get(at:)` | Returns an independent snapshot of loaded fields. |
| `fields(at:)` | Reports original byte ranges and types, plus loaded and dirty flags. |
| `load(at:field:)` | Reads one field on demand and returns a one-field snapshot. |
| `unload(at:field:)` | Releases a clean value. Existing snapshots remain valid. |
| `preload(maxBytes:)` | Loads matching deferred fields up to a per-value size limit and returns the count. |
| `update(at:changes:)` | Replaces existing fields in memory. |
| `verify()` | Checks all source bytes against the original checksum. |
| `saveNew(path:)` | Streams the complete document to a new path, preserving untouched bytes. |
| `serialize()` | Materializes the complete output in memory. |

Set `types` to an empty string to select only by field name or size.
`aboveBytes` defers values strictly above the threshold, including quotes or
brackets in the byte count. The application chooses when to preload.
Keep the source unchanged. Rebinding a detached record index now checks the
length and checksum before reusing offsets.

Keep each instance on a single actor or serial queue. Handle `FonError`
cases including `sourceUnavailable`, `sourceModified` and `dataCorrupted`.

## Build and test

```bash
git clone --recurse-submodules https://github.com/FastObjectNotation/FON.swift
cd FON.swift

# 1. Build the native library
cargo build --release --manifest-path native/Cargo.toml

# 2. Build and test the Swift package
swift build
swift test
```

The built library is placed in `native/target/release/`. `Package.swift` adds that directory to the linker search path and, on macOS and Linux, to the run path of the built products, so `swift test` finds the library when it starts.

On Windows with the MSVC toolchain, cargo writes `native/target/release/fon_native.dll` and its import library `fon_native.dll.lib`, and the build links against them without extra flags. The test process loads `fon_native.dll` when it starts, so put the release directory on `PATH` before running the tests. Without it, `swift test` exits before any test runs:

```powershell
cargo build --release --manifest-path native/Cargo.toml
swift build
$env:PATH = "$PWD\native\target\release;$env:PATH"
swift test
```
