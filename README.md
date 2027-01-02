# FON for Swift

[![CI](https://github.com/FastObjectNotation/FON.swift/actions/workflows/ci.yml/badge.svg)](https://github.com/FastObjectNotation/FON.swift/actions/workflows/ci.yml)

Fast Object Notation (FON) is a text format for typed records. Each line is one record, and each
field uses `key=type:value`. A file can contain different kinds of records.

```text
id=i:42,name=s:"Ada",active=b:1
id=i:43,name=s:"Lin",active=b:0
```

Here `i` means a 32-bit integer, `s` a string, and `b` a boolean. FON also
supports other numeric types, nested records, arrays and binary data encoded
as Z85. Separate lines let Git merge edits to different records.

## Install

Add the Swift package to your dependencies in `Package.swift`.

```swift
.package(url: "https://github.com/FastObjectNotation/FON.swift", from: "0.7.0")
```

Build and link the native Rust library once using the
[platform setup instructions](https://github.com/FastObjectNotation/FON.swift/blob/master/guide/reference.md#install).
The package requires Swift 5.9 or later.

## Read and write a record

```swift
import FON


let record: FonCollection = try FonCollection.deserialize(from: #"id=i:42,name=s:"Ada",active=b:1"#)
print(try record.getString(key: "name"))
try record.setBool(key: "active", value: false)
print(try record.serialize())
```

Use `FonDump` to load and edit a whole file. For selective reads,
`FonIndexedFile` builds an index in memory and leaves the file unchanged.

Use `try FonLazyFile(path: path)` to leave RAW fields on disk after an initial scan.
[Deferred fields](https://github.com/FastObjectNotation/FON.swift/blob/master/guide/queries.md#deferred-fields)
can also be selected by name or size. Load them on demand and save edits
without loading the remaining values into memory.

## Documentation

- [Reading, writing and editing records](https://github.com/FastObjectNotation/FON.swift/blob/master/guide/records.md)
- [Queries and indexed reads](https://github.com/FastObjectNotation/FON.swift/blob/master/guide/queries.md)
- [Format, API and build instructions](https://github.com/FastObjectNotation/FON.swift/blob/master/guide/reference.md)
