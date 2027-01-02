import XCTest
@testable import FON


final class LazyTests: XCTestCase {
    func testSavePreservesUnloadedFields() throws {
        let text: String = "id=i:1,asset=r:\"00000\",n=i:03\r\n"
        let doc: FonLazyFile = try FonLazyFile(bytes: Array(text.utf8), fields: ["n"])
        XCTAssertEqual(try doc.get(at: 0).serialize(), "id=i:1")
        XCTAssertEqual(try doc.preload(maxBytes: 2), 1)
        XCTAssertEqual(try doc.load(at: 0, field: "asset").serialize(), "asset=r:\"00000\"")
        try doc.unload(at: 0, field: "asset")
        try doc.update(at: 0, changes: FonCollection.deserialize(from: "id=i:2"))
        try doc.verify()
        XCTAssertEqual(try doc.serialize(), "id=i:2,asset=r:\"00000\",n=i:03\r\n")
    }
}
