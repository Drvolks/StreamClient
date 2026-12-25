//
//  KeyedDecodingContainer+Lenient.swift
//  PVR Client
//
//  Decoding of fields whose type varies between servers and versions
//

import Foundation

nonisolated extension KeyedDecodingContainer {
    /// Reads `key` into `value`, which keeps its default when the key is missing.
    func update<Value: Decodable>(_ value: inout Value, forKey key: Key) throws {
        value = try decodeIfPresent(Value.self, forKey: key) ?? value
    }

    /// An integer sent as a number, a numeric string, or a decimal.
    func lenientInt(forKey key: Key) -> Int? {
        if let value = try? decodeIfPresent(Int.self, forKey: key) { return value }
        if let value = try? decodeIfPresent(Double.self, forKey: key) { return Int(value) }
        if let value = try? decodeIfPresent(String.self, forKey: key) {
            let trimmed = value.trimmingCharacters(in: .whitespaces)
            return Int(trimmed) ?? Double(trimmed).map { Int($0) }
        }
        return nil
    }

    /// A year or a length, which servers send as 0 when they don't know it.
    func positiveInt(forKey key: Key) -> Int? {
        lenientInt(forKey: key).flatMap { $0 > 0 ? $0 : nil }
    }

    /// A list of texts, also accepting a single one on its own.
    func lenientStrings(forKey key: Key) -> [String] {
        (try? decodeIfPresent([String].self, forKey: key))?.filter { !$0.isEmpty }
            ?? lenientString(forKey: key).map { [$0] } ?? []
    }

    /// A non-empty string, also accepting a bare number.
    func lenientString(forKey key: Key) -> String? {
        if let value = try? decodeIfPresent(String.self, forKey: key) {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        if let value = try? decodeIfPresent(Int.self, forKey: key) { return String(value) }
        if let value = try? decodeIfPresent(Double.self, forKey: key) { return String(value) }
        return nil
    }

    /// A Boolean, also accepting 0 and 1.
    func lenientBool(forKey key: Key) -> Bool? {
        (try? decodeIfPresent(Bool.self, forKey: key)) ?? (try? decodeIfPresent(Int.self, forKey: key)).map { $0 != 0 }
    }

    /// An id sent as a number or a string. A string that isn't a number is
    /// hashed: such a synthetic id changes at every launch, so never save it.
    func lenientID(forKey key: Key) throws -> (id: Int, isSynthetic: Bool) {
        if let id = try? decode(Int.self, forKey: key) { return (id, false) }
        let text = try decode(String.self, forKey: key)
        return Int(text).map { ($0, false) } ?? (abs(text.hashValue), true)
    }
}
