import Foundation
import XCTest
@testable import FON


final class QueryTests: XCTestCase {

    private let source: String = "canvasId=i:37,x=i:20,meta=o:{name=s:\"Box\"}\n"
        + "canvasId=i:1,x=i:10,meta=o:{name=s:\"Guide\"}\n"
        + "canvasId=i:40,x=i:30,meta=o:{name=s:\"Line\"}\n"
        + "canvasId=i:37,x=i:60\n"
    private let sql: String = "SELECT x, meta.name, absent WHERE canvasId IN (37, 40) "
        + "AND x BETWEEN 20 AND 30 ORDER BY x DESC LIMIT 2"


    func testDumpSelectAndIdsPreserveOrderAndOriginalIds() throws {
        let dump: FonDump = try FonDump.deserialize(from: source)
        let record: FonCollection = try XCTUnwrap(dump.get(at: 2))
        let wideId: UInt64 = UInt64.max
        try dump.add(id: wideId, collection: record.clone())

        let query: FonSelect = try FonSelect(sql)
        let rows: [FonDump.Element] = try dump.select(query, maxThreads: 2)
        XCTAssertEqual(rows.map(\.id), [2, wideId])
        XCTAssertEqual(try dump.select(sql).map(\.id), [2, wideId])
        XCTAssertEqual(try dump.selectIds(query), [2, wideId])
        XCTAssertEqual(try dump.selectIds(sql), [2, wideId])
        XCTAssertEqual(try dump.selectIds("SELECT * LIMIT 0"), [])
        XCTAssertEqual(try rows[0].collection.keys(), ["x", "meta.name"])
        XCTAssertEqual(try rows[0].collection.getString(key: "meta.name"), "Line")
        XCTAssertTrue(try query.matches(record))
        XCTAssertFalse(try query.matches(XCTUnwrap(dump.get(at: 1))))
        let noRows: FonSelect = try FonSelect("SELECT x WHERE canvasId = 37 LIMIT 0")
        let first: FonCollection = try XCTUnwrap(dump.get(at: 0))
        XCTAssertTrue(try noRows.matches(first))

        try rows[0].collection.setInt(key: "x", value: 70)
        XCTAssertEqual(try rows[1].collection.getInt(key: "x"), 30)
        XCTAssertEqual(try record.getInt(key: "x"), 30)
        XCTAssertEqual(try dump.execute("DELETE WHERE x = 30"), 2)
        XCTAssertEqual(try rows[0].collection.getInt(key: "x"), 70)
        XCTAssertEqual(try rows[1].collection.getInt(key: "x"), 30)
    }


    func testQueryEditsAreAtomicAndInvalidateAffectedViews() throws {
        let dump: FonDump = try FonDump.deserialize(from: source)
        let record: FonCollection = try XCTUnwrap(dump.get(at: 0))
        let nested: FonCollection = try record.getCollection(key: "meta")
        let other: FonCollection = try XCTUnwrap(dump.get(at: 1))
        let otherNested: FonCollection = try other.getCollection(key: "meta")
        let query: FonSelect = try FonSelect("SELECT * WHERE x > 0")

        XCTAssertThrowsError(try dump.execute("UPDATE SET x = x + 2147483627 WHERE canvasId = 37"))
        XCTAssertEqual(try record.getInt(key: "x"), 20)
        XCTAssertEqual(try nested.getString(key: "name"), "Box")
        XCTAssertEqual(try dump.execute("UPDATE SET x = x * 2 WHERE canvasId = 37 LIMIT 1"), 1)
        XCTAssertEqual(try record.getInt(key: "x"), 40)
        XCTAssertEqual(try otherNested.getString(key: "name"), "Guide")
        assertFonError("staleView") {
            try query.matches(nested)
        }
        XCTAssertEqual(try dump.execute("DELETE WHERE x = 40"), 1)
        XCTAssertEqual(try dump.execute("DELETE WHERE x = 40"), 0)

        let replacement: FonCollection = try FonCollection().addInt(key: "x", value: 40)
        try dump.add(id: 0, collection: replacement)
        assertFonError("staleView") {
            try query.matches(record)
        }
        assertFonError("nullHandle") {
            try query.matches(replacement)
        }
        XCTAssertEqual(try other.getInt(key: "x"), 10)
    }


    func testIndexedBytesSupportRangesLookupsAndRebinding() throws {
        let bytes: [UInt8] = Array(source.utf8)
        let indexed: FonIndexedFile = try FonIndexedFile(bytes: bytes, fields: ["canvasId"])
        let query: FonSelect = try FonSelect(sql)
        XCTAssertEqual(indexed.count, 4)
        XCTAssertNil(try indexed.get(at: 4))
        XCTAssertNil(try indexed.byteRange(at: 4))
        let range: Range<UInt64> = try XCTUnwrap(indexed.byteRange(at: 1))
        let line: String = String(decoding: bytes[Int(range.lowerBound)..<Int(range.upperBound)], as: UTF8.self)
        XCTAssertEqual(line, "canvasId=i:1,x=i:10,meta=o:{name=s:\"Guide\"}\n")
        XCTAssertEqual(try indexed.lookup(field: "canvasId", value: .long(37)), [0, 3])
        XCTAssertEqual(try indexed.lookup(field: "canvasId", value: .double(900)), [])
        XCTAssertNil(try indexed.lookup(field: "x", value: .int(20)))
        let rows: [FonDump.Element] = try indexed.select(query)
        XCTAssertEqual(rows.map(\.id), [2, 0])
        XCTAssertEqual(try indexed.select(sql).map(\.id), [2, 0])
        XCTAssertEqual(try rows[1].collection.getString(key: "meta.name"), "Box")
        let record: FonCollection = try XCTUnwrap(indexed.get(at: 0))
        XCTAssertTrue(try query.matches(record))
        try indexed.createIndex(field: "x")
        XCTAssertEqual(try indexed.lookup(field: "x", value: .int(20)), [0])

        try indexed.detach()
        XCTAssertEqual(indexed.count, 4)
        XCTAssertEqual(try indexed.byteRange(at: 1), range)
        XCTAssertEqual(try indexed.lookup(field: "canvasId", value: .int(37)), [0, 3])
        assertFonError("invalidArgument") {
            try indexed.get(at: 0)
        }
        assertFonError("invalidArgument") {
            try indexed.select(query)
        }
        assertFonError("invalidArgument") {
            try indexed.rebind(bytes: [])
        }
        try indexed.rebind(bytes: bytes)
        XCTAssertEqual(try indexed.get(at: 0)?.getInt(key: "x"), 20)
        XCTAssertEqual(try record.getInt(key: "x"), 20)
    }


    func testIndexedPathIsReadOnlyAndRowsOutliveIt() throws {
        let manager: FileManager = FileManager.default
        let directory: URL = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try manager.createDirectory(at: directory, withIntermediateDirectories: false)
        defer {
            try? manager.removeItem(at: directory)
        }
        let file: URL = directory.appendingPathComponent("data.fon")
        let bytes: Data = Data(source.utf8)
        try bytes.write(to: file)

        let record: FonCollection = try readIndexedRecord(path: file.path)
        XCTAssertEqual(try manager.contentsOfDirectory(atPath: directory.path), ["data.fon"])
        XCTAssertEqual(try Data(contentsOf: file), bytes)
        XCTAssertEqual(try record.getInt(key: "x"), 30)
        assertFonError("fileNotFound") {
            try FonIndexedFile(path: directory.appendingPathComponent("absent.fon").path)
        }
    }


    func testIndexedLookupPreservesScalarTypesAndIntegerWidth() throws {
        var bytes: [UInt8] = Array("wide=g:18446744073709551615,flag=b:1,name=s:\"Bob's line\",x=f:-0\n".utf8)
        let indexed: FonIndexedFile = try FonIndexedFile(bytes: bytes, fields: ["wide", "flag", "name", "x"])
        bytes.removeAll()
        XCTAssertEqual(try indexed.get(at: 0)?.getULong(key: "wide"), UInt64.max)
        XCTAssertEqual(try indexed.lookup(field: "wide", value: .ulong(UInt64.max)), [0])
        XCTAssertEqual(try indexed.lookup(field: "wide", value: .ulong(UInt64.max - 1)), [])
        XCTAssertEqual(try indexed.lookup(field: "flag", value: .bool(true)), [0])
        XCTAssertEqual(try indexed.lookup(field: "flag", value: .int(1)), [])
        XCTAssertEqual(try indexed.lookup(field: "name", value: .string("Bob's line")), [0])
        XCTAssertEqual(try indexed.lookup(field: "x", value: .uint(0)), [0])
        XCTAssertNil(try indexed.lookup(field: "x", value: .float(.nan)))
    }


    func testMalformedQueriesAndIndexedSourcesReportErrors() throws {
        XCTAssertThrowsError(try FonSelect("SELECT x WHERE x ="))
        XCTAssertThrowsError(try FonSelect("DELETE WHERE x = 2"))
        let bytes: [UInt8] = Array("x=i:1\nx=i:bad\n".utf8)
        let invalidFields: [String] = ["", "x\ny", "x\ry", "x\r\ny"]
        for field in invalidFields {
            assertFonError("invalidArgument") {
                try FonIndexedFile(bytes: bytes, fields: [field])
            }
        }
        let indexed: FonIndexedFile = try FonIndexedFile(bytes: bytes)
        XCTAssertEqual(indexed.count, 2)
        XCTAssertEqual(try indexed.get(at: 0)?.getInt(key: "x"), 1)
        assertFonError("parseFailed") {
            try indexed.get(at: 1)
        }
        XCTAssertThrowsError(try indexed.execute("DELETE WHERE x = 1"))
    }


    private func readIndexedRecord(path: String) throws -> FonCollection {
        let indexed: FonIndexedFile = try FonIndexedFile(path: path)
        try indexed.execute("CREATE INDEX ON canvasId")
        XCTAssertEqual(try indexed.lookup(field: "canvasId", value: .byte(40)), [2])
        try indexed.detach()
        try indexed.rebind(path: path)
        return try XCTUnwrap(indexed.select("SELECT x WHERE canvasId = 40").first).collection
    }
}
