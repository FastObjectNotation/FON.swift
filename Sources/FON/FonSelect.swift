import CFonNative


/// A parsed SELECT statement that can be reused with dumps and indexed sources.
public final class FonSelect {

    internal let handle: UnsafeMutableRawPointer


    public init(_ sql: String) throws {
        var err: NativeError = NativeError()
        let raw: UnsafeMutableRawPointer? = withNativeString(sql) { pointer, length in
            fon_select_parse(pointer, length, &err)
        }
        guard let handle: UnsafeMutableRawPointer = raw else {
            throw FonError.from(code: err.code, nativeError: err)
        }
        self.handle = handle
    }


    deinit {
        fon_select_free(handle)
    }


    /// Evaluates the WHERE clause against an owned collection or a live view.
    public func matches(_ collection: FonCollection) throws -> Bool {
        let target: UnsafeMutableRawPointer = try collection.resolve()
        var matched: Int32 = 0
        var err: NativeError = NativeError()
        let code: Int32 = fon_select_matches(handle, target, &matched, &err)
        try throwOnFailure(code, err)
        return matched != 0
    }
}


/// A typed scalar value for an indexed lookup.
public enum FonScalar {
    case byte(UInt8)
    case short(Int16)
    case int(Int32)
    case uint(UInt32)
    case long(Int64)
    case ulong(UInt64)
    case float(Float)
    case double(Double)
    case bool(Bool)
    case string(String)


    internal func makeProbe() throws -> FonCollection {
        let probe: FonCollection = FonCollection()
        let key: String = "value"
        switch self {
        case .byte(let value):
            return try probe.addByte(key: key, value: value)
        case .short(let value):
            return try probe.addShort(key: key, value: value)
        case .int(let value):
            return try probe.addInt(key: key, value: value)
        case .uint(let value):
            return try probe.addUInt(key: key, value: value)
        case .long(let value):
            return try probe.addLong(key: key, value: value)
        case .ulong(let value):
            return try probe.addULong(key: key, value: value)
        case .float(let value):
            return try probe.addFloat(key: key, value: value)
        case .double(let value):
            return try probe.addDouble(key: key, value: value)
        case .bool(let value):
            return try probe.addBool(key: key, value: value)
        case .string(let value):
            return try probe.addString(key: key, value: value)
        }
    }
}


/// Owns a temporary native result for the duration of `read`.
internal func withNativeRows<Result>(
    _ call: (inout NativeError) -> UnsafeMutableRawPointer?,
    read: (UnsafeMutableRawPointer) throws -> Result
) throws -> Result {
    var err: NativeError = NativeError()
    guard let rows: UnsafeMutableRawPointer = call(&err) else {
        throw FonError.from(code: err.code, nativeError: err)
    }
    defer {
        fon_rows_free(rows)
    }
    return try read(rows)
}


internal func readRowIds(_ rows: UnsafeMutableRawPointer) throws -> [UInt64] {
    return try readNativeIds { buffer, capacity, actual, err in
        fon_rows_ids(rows, buffer, capacity, &actual, &err)
    }
}


internal func takeRows(_ rows: UnsafeMutableRawPointer) throws -> [FonDump.Element] {
    let ids: [UInt64] = try readRowIds(rows)
    var result: [FonDump.Element] = []
    result.reserveCapacity(ids.count)
    for (position, id) in ids.enumerated() {
        var err: NativeError = NativeError()
        guard let collection: UnsafeMutableRawPointer = fon_rows_take(rows, Int64(position), &err) else {
            throw FonError.from(code: err.code, nativeError: err)
        }
        result.append((id: id, collection: FonCollection(ownedHandle: collection)))
    }
    return result
}
