# Records in Swift

## A single record

```swift
import FON

let record = FonCollection()
try record.addInt(key: "id", value: 42)
try record.addString(key: "name", value: "Widget")
try record.addDouble(key: "price", value: 9.99)

// Serialize to a single FON line.
let line = try record.serialize()
// id=i:42,name=s:"Widget",price=d:9.99

// Deserialize back.
let restored = try FonCollection.deserialize(from: line)
let id    = try restored.getInt(key: "id")       // 42
let name  = try restored.getString(key: "name")  // "Widget"
let price = try restored.getDouble(key: "price") // 9.99
```

## Many records

```swift
import FON

let dump = FonDump()
for i in 0..<1000 {
    let record = FonCollection()
    try record.addInt(key: "id", value: Int32(i))
    try record.addString(key: "label", value: "row\(i)")
    // Ownership of `record` transfers to the dump here.
    try dump.add(id: UInt64(i), collection: record)
}

// Serialize the entire dump; maxThreads 0 uses all cores.
let text = try dump.serialize(maxThreads: 0)

// Deserialize back and enumerate the records as (id, record) pairs.
let loaded = try FonDump.deserialize(from: text)
for (id, record) in loaded {
    let label = try record.getString(key: "label")
    print("\(id): \(label)")
}
```

## Nested objects and arrays of objects

```swift
import FON

let address = FonCollection()
try address.addString(key: "city", value: "NY")
try address.addInt(key: "zip", value: 10001)

let user = FonCollection()
try user.addInt(key: "id", value: 42)
try user.addString(key: "name", value: "Bob")
// Ownership of `address` transfers to `user`.
try user.addCollection(key: "addr", value: address)
// id=i:42,name=s:"Bob",addr=o:{city=s:"NY",zip=i:10001}

let row1 = FonCollection()
try row1.addInt(key: "id", value: 1)
try row1.addInt(key: "qty", value: 5)
let row2 = FonCollection()
try row2.addInt(key: "id", value: 2)
try row2.addInt(key: "qty", value: 3)

let order = FonCollection()
try order.addCollectionArray(key: "items", value: [row1, row2])
// items=o:[{id=i:1,qty=i:5},{id=i:2,qty=i:3}]

// Reading nested values returns views of the stored data.
let restored = try FonCollection.deserialize(from: user.serialize())
let city = try restored.getCollection(key: "addr").getString(key: "city")  // "NY"

let items = try FonCollection.deserialize(from: order.serialize())
for row in try items.getCollectionArray(key: "items") {
    print(try row.getInt(key: "qty"))
}
```

## Editing records

Fields can be added, set, read and removed. `add` fails when the key already exists, `set` adds or replaces, and `remove` returns `false` when the key is absent:

```swift
import FON

let record = FonCollection()
try record.addInt(key: "w", value: 3)
try record.addString(key: "name", value: "Box")
try record.setInt(key: "w", value: 6)         // replaces the value
let removed = try record.remove(key: "name")  // true
// try record.addInt(key: "w", value: 1)      // throws FonError.alreadyExists
```

Keys cannot contain `=`, `"`, `{`, `}`, `[`, `]`, carriage return or line feed. A key with any of these characters throws `FonError.invalidArgument`.

Records in a dump are changed the same way:

```swift
import FON

let dump = FonDump()

let a = FonCollection()
try a.addInt(key: "v", value: 1)
try dump.add(id: 1, collection: a)      // throws alreadyExists if id 1 is present

let b = FonCollection()
try b.addInt(key: "v", value: 2)
try dump.replace(id: 1, collection: b)  // throws notFound if id 1 is absent

let c = FonCollection()
try c.addInt(key: "v", value: 3)
try dump.set(id: 2, collection: c)      // adds or replaces

if let record = dump.get(at: 2) {
    try record.setInt(key: "v", value: 30)  // edits the record in place
}

let existed = try dump.remove(id: 1)          // true
let removed = try dump.removeMany(ids: [2, 7]) // 1; absent ids are ignored
```

Ids are stable while the dump is in memory. Serializing the dump writes the records in ascending id order, one per line, so ids are renumbered from 0 when the text is loaded again.

## Binary data and parse options

Raw bytes are stored as `[UInt8]` and written in the `r` form:

```swift
import FON

let blob = FonCollection()
try blob.addRaw(key: "data", value: [0x00, 0x01, 0xFF])
let bytes = try blob.getRaw(key: "data")  // [0, 1, 255]
// data=r:"00i911"
```

Dump serialization, deserialization and query calls take an optional `maxThreads` worker budget. Indexed SELECT takes the same argument. `0` uses all cores and a positive value caps the worker threads.

`setRawUnpack(_:)` turns decoding of raw blobs during parsing on or off; it is off by default. `setMaxDepth(_:)` sets the maximum nesting depth, which is 64 by default, at least 1 and at most 128. Both settings are process-wide.

## Memory and lifetime

**Owned collections and dumps** own their native memory. This includes collections created by `FonCollection()`, `clone()`, `deserialize`, `select` and indexed `get(at:)`. Deallocation releases native handles, including those of parsed queries and indexed sources. Indexed sources can also be detached explicitly.

**Views** are collections read from a dump (`dump.get(at:)`, iteration over the dump) or from another collection (`getCollection(key:)`, `getCollectionArray(key:)`). A view never owns native memory. It keeps the dump or collection it was read from alive, so that owner is not freed while the view is in use.

**Stale views.** Every access to a view checks that the data it points to is unchanged, and throws `FonError.staleView` when it is not:

- A record view goes stale when its record is removed or replaced. It stays valid through repeated `set` calls on itself, and a view of another id is unaffected.
- A nested view goes stale when any field inside its record changes, including a change made through another view of the same record. A change made through a nested view keeps that view valid.
- A nested view of an owned collection goes stale after that collection is changed.

Read the value again from the owner after a view becomes stale.

**Threads.** The types are not thread-safe. Use one dump or collection tree from one thread at a time.

**Ownership transfer.** Storing a collection with `addCollection`, `setCollection`, `addCollectionArray`, `setCollectionArray`, or a dump's `add`, `set` or `replace` transfers ownership of the stored argument:

- The argument must be an owned collection. Storing a view throws `FonError.invalidArgument`; call `clone()` on the view first.
- A collection cannot be stored inside itself or inside a view of itself, and the same collection cannot appear twice in one array.
- On success the argument is consumed, and any later use of it throws `FonError.nullHandle`.
- On failure the argument stays owned and usable.

**Copies.** `clone()` returns an owned deep copy of a collection, whether it is owned or a view. Changes to the copy do not affect the original.

**Errors.** Failed calls throw a `FonError` case, each carrying a message: `notFound` (key or id absent), `typeMismatch` (key holds another type), `alreadyExists` (`add` on an existing key or id), `staleView`, `invalidArgument`, `nullHandle`, `bufferTooSmall`, `fileNotFound`, `parseFailed` and `writeFailed`.
