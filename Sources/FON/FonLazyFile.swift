import CFonNative


/// A single-owner document with explicit field residency. Serialize access to each instance.
public final class FonLazyFile {
    public var count: Int {
        return Int(fon_lazy_size(handle))
    }

    private let handle: UnsafeMutableRawPointer


    public convenience init(
        path: String, types: String = "r", fields: [String] = [], aboveBytes: Int64 = -1
    ) throws {
        try self.init(source: Array(path.utf8), path: true, types: types, fields: fields, limit: aboveBytes)
    }


    public convenience init(
        bytes: [UInt8], types: String = "r", fields: [String] = [], aboveBytes: Int64 = -1
    ) throws {
        try self.init(source: bytes, path: false, types: types, fields: fields, limit: aboveBytes)
    }


    deinit {
        fon_lazy_free(handle)
    }


    public func get(at id: UInt64) throws -> FonCollection {
        return try read(id: id, key: "", mode: 0)
    }


    public func fields(at id: UInt64) throws -> FonCollection {
        return try read(id: id, key: "", mode: 2)
    }


    public func load(at id: UInt64, field: String) throws -> FonCollection {
        return try read(id: id, key: field, mode: 1)
    }


    public func unload(at id: UInt64, field: String) throws {
        var err: NativeError = NativeError()
        let code: Int32 = withNativeString(field) { key, length in
            fon_lazy_unload(handle, id, key, length, &err)
        }
        try throwOnFailure(code, err)
    }


    public func update(at id: UInt64, changes: FonCollection) throws {
        let pointer: UnsafeMutableRawPointer = try changes.resolve()
        var err: NativeError = NativeError()
        let code: Int32 = withExtendedLifetime(changes) {
            fon_lazy_update(handle, id, pointer, &err)
        }
        try throwOnFailure(code, err)
    }


    @discardableResult
    public func preload(
        types: String = "", fields: [String] = [], maxBytes: Int64 = -1, maxThreads: Int = 0
    ) throws -> Int {
        let policy: String = try Self.rules(types: types, fields: fields)
        var err: NativeError = NativeError()
        var loaded: Int64 = 0
        let code: Int32 = withNativeString(policy) { pointer, length in
            fon_lazy_preload(handle, pointer, length, maxBytes, Int32(clamping: maxThreads), &loaded, &err)
        }
        try throwOnFailure(code, err)
        return Int(loaded)
    }


    public func verify() throws {
        var err: NativeError = NativeError()
        let code: Int32 = fon_lazy_verify(handle, &err)
        try throwOnFailure(code, err)
    }


    public func saveNew(path: String) throws {
        var err: NativeError = NativeError()
        let code: Int32 = withNativeString(path) { pointer, length in
            fon_lazy_save_new(handle, pointer, length, &err)
        }
        try throwOnFailure(code, err)
    }


    public func serialize() throws -> String {
        return try takeNativeBuffer { out, length, err in
            fon_lazy_serialize(handle, &out, &length, &err)
        }
    }


    private init(source: [UInt8], path: Bool, types: String, fields: [String], limit: Int64) throws {
        let policy: String = try Self.rules(types: types, fields: fields)
        var err: NativeError = NativeError()
        let raw: UnsafeMutableRawPointer? = source.withUnsafeBufferPointer { buffer in
            withNativeString(policy) { pointer, length in
                fon_lazy_open(buffer.baseAddress, Int64(buffer.count), path ? 1 : 0, pointer, length, limit, &err)
            }
        }
        guard let result: UnsafeMutableRawPointer = raw else {
            throw FonError.from(code: err.code, nativeError: err)
        }
        self.handle = result
    }


    private static func rules(types: String, fields: [String]) throws -> String {
        for key in [types] + fields {
            if key.utf8.contains(10) || key.utf8.contains(13) {
                throw FonError.invalidArgument("unexpected line ending in lazy policy")
            }
        }
        return ([types] + fields).joined(separator: "\n")
    }


    private func read(id: UInt64, key: String, mode: Int32) throws -> FonCollection {
        var err: NativeError = NativeError()
        let raw: UnsafeMutableRawPointer? = withNativeString(key) { pointer, length in
            fon_lazy_get(handle, id, pointer, length, mode, &err)
        }
        guard let result: UnsafeMutableRawPointer = raw else {
            throw FonError.from(code: err.code, nativeError: err)
        }
        return FonCollection(ownedHandle: result)
    }
}
