import CFonNative


/// Read-only access to FON records. Offsets and requested field indexes stay in memory.
/// Keep the source unchanged while this object is open. Use it from one thread at a time.
public final class FonIndexedFile {

    /// Number of records in the indexed source, including empty records.
    public var count: Int {
        return Int(fon_indexed_size(handle))
    }

    private let handle: UnsafeMutableRawPointer


    /// Opens a file read-only, scanning its offsets and the requested top-level scalar fields.
    public convenience init(path: String, fields: [String] = []) throws {
        try self.init(source: Array(path.utf8), isPath: true, fields: fields)
    }


    /// Copies the bytes and scans their offsets and the requested top-level scalar fields.
    public convenience init(bytes: [UInt8], fields: [String] = []) throws {
        try self.init(source: bytes, isPath: false, fields: fields)
    }


    deinit {
        fon_indexed_free(handle)
    }


    /// Reads one owned record, or returns nil when its original line ID is absent.
    public func get(at id: UInt64) throws -> FonCollection? {
        var err: NativeError = NativeError()
        guard let record: UnsafeMutableRawPointer = fon_indexed_get(handle, id, &err) else {
            if err.code == FON_ERROR_NOT_FOUND {
                return nil
            }
            throw FonError.from(code: err.code, nativeError: err)
        }
        return FonCollection(ownedHandle: record)
    }


    /// Returns the half-open byte range of a record including its line ending, if present.
    public func byteRange(at id: UInt64) throws -> Range<UInt64>? {
        var start: UInt64 = 0
        var end: UInt64 = 0
        var err: NativeError = NativeError()
        let code: Int32 = fon_indexed_range(handle, id, &start, &end, &err)
        if code == FON_ERROR_NOT_FOUND {
            return nil
        }
        try throwOnFailure(code, err)
        return start..<end
    }


    /// Returns matching IDs in file order. Nil indicates no usable index for the probe.
    public func lookup(field: String, value: FonScalar) throws -> [UInt64]? {
        let probe: FonCollection = try value.makeProbe()
        let target: UnsafeMutableRawPointer = try probe.resolve()
        return try withExtendedLifetime(probe) { () throws -> [UInt64]? in
            do {
                return try withNativeString(field) { pointer, length in
                    try readNativeIds { buffer, capacity, actual, err in
                        fon_indexed_lookup(handle, pointer, length, target, buffer, capacity, &actual, &err)
                    }
                }
            } catch FonError.notFound {
                return nil
            }
        }
    }


    /// Runs a SELECT and returns owned projections with their original IDs in query order.
    public func select(_ sql: String, maxThreads: Int32 = 0) throws -> [FonDump.Element] {
        return try select(FonSelect(sql), maxThreads: maxThreads)
    }


    /// Runs a reusable SELECT without loading the full dump. 0 uses all worker threads.
    public func select(_ query: FonSelect, maxThreads: Int32 = 0) throws -> [FonDump.Element] {
        return try withNativeRows({ err in
            fon_indexed_select(handle, query.handle, maxThreads, &err)
        }, read: takeRows)
    }


    /// Scans the source to add an index on one top-level scalar field.
    public func createIndex(field: String) throws {
        try addIndex(field, isField: true)
    }


    /// Executes CREATE INDEX ON field. The index is kept in memory.
    public func execute(_ sql: String) throws {
        try addIndex(sql, isField: false)
    }


    /// Releases the source while keeping the record count, byte ranges and field indexes.
    public func detach() throws {
        var err: NativeError = NativeError()
        let code: Int32 = fon_indexed_detach(handle, &err)
        try throwOnFailure(code, err)
    }


    /// Reopens a detached source using the existing indexes. Supply identical file contents.
    public func rebind(path: String) throws {
        try rebind(source: Array(path.utf8), isPath: true)
    }


    /// Copies identical bytes into a detached source. Only the total length is checked.
    public func rebind(bytes: [UInt8]) throws {
        try rebind(source: bytes, isPath: false)
    }


    private init(source: [UInt8], isPath: Bool, fields: [String]) throws {
        for field in fields {
            if field.isEmpty || field.utf8.contains(10) || field.utf8.contains(13) {
                throw FonError.invalidArgument("indexed fields must be nonempty and contain no line endings")
            }
        }
        let fieldList: String = fields.joined(separator: "\n")
        var err: NativeError = NativeError()
        let raw: UnsafeMutableRawPointer? = source.withUnsafeBufferPointer { buffer in
            withNativeString(fieldList) { pointer, length in
                fon_indexed_open(buffer.baseAddress, Int64(buffer.count), isPath ? 1 : 0, pointer, length, &err)
            }
        }
        guard let handle: UnsafeMutableRawPointer = raw else {
            throw FonError.from(code: err.code, nativeError: err)
        }
        self.handle = handle
    }


    private func addIndex(_ text: String, isField: Bool) throws {
        var err: NativeError = NativeError()
        let code: Int32 = withNativeString(text) { pointer, length in
            fon_indexed_execute(handle, pointer, length, isField ? 1 : 0, &err)
        }
        try throwOnFailure(code, err)
    }


    private func rebind(source: [UInt8], isPath: Bool) throws {
        var err: NativeError = NativeError()
        let code: Int32 = source.withUnsafeBufferPointer { buffer in
            fon_indexed_rebind(handle, buffer.baseAddress, Int64(buffer.count), isPath ? 1 : 0, &err)
        }
        try throwOnFailure(code, err)
    }
}
