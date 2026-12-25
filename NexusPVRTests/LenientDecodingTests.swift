//
//  LenientDecodingTests.swift
//  NexusPVRTests
//
//  Values servers send in more than one form
//

import Foundation
import Testing
@testable import NextPVR

@MainActor
struct LenientDecodingTests {
    private struct Keys: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(_ name: String) { stringValue = name }
        init?(stringValue: String) { self.init(stringValue) }
        init?(intValue: Int) { nil }
    }

    /// Reads the value of `{"value": …}`.
    private struct Lenient: Decodable {
        let int, positive: Int?
        let string: String?
        let bool: Bool?
        let strings: [String]

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: Keys.self)
            let key = Keys("value")
            int = container.lenientInt(forKey: key)
            positive = container.positiveInt(forKey: key)
            string = container.lenientString(forKey: key)
            bool = container.lenientBool(forKey: key)
            strings = container.lenientStrings(forKey: key)
        }
    }

    private struct ID: Decodable {
        let id: Int
        let isSynthetic: Bool

        init(from decoder: Decoder) throws {
            (id, isSynthetic) = try decoder.container(keyedBy: Keys.self).lenientID(forKey: Keys("value"))
        }
    }

    private func decode<Value: Decodable>(_ json: String, as: Value.Type = Lenient.self) throws -> Value {
        try JSONDecoder().decode(Value.self, from: Data("{\"value\": \(json)}".utf8))
    }

    @Test("Integers come as numbers, decimals or texts", arguments: [
        ("7", 7), ("7.9", 7), (#"" 7 ""#, 7), (#""7.0""#, 7), ("0", 0), (#""x""#, nil), ("null", nil)
    ] as [(String, Int?)])
    func integers(json: String, expected: Int?) throws {
        let value = try decode(json)
        #expect(value.int == expected)
        #expect(value.positive == (expected == 0 ? nil : expected))
    }

    @Test("Texts come as texts or numbers", arguments: [
        (#"" a ""#, "a"), ("7", "7"), ("7.5", "7.5"), (#"" ""#, nil), ("null", nil)
    ] as [(String, String?)])
    func texts(json: String, expected: String?) throws {
        #expect(try decode(json).string == expected)
    }

    @Test("Booleans also come as 0 and 1", arguments: [
        ("true", true), ("1", true), ("0", false), (#""x""#, nil)
    ] as [(String, Bool?)])
    func booleans(json: String, expected: Bool?) throws {
        #expect(try decode(json).bool == expected)
    }

    @Test("A list of texts may be a single one", arguments: [
        (#"["a", "", "b"]"#, ["a", "b"]), (#""a""#, ["a"]), (#""""#, []), ("null", [])
    ])
    func lists(json: String, expected: [String]) throws {
        #expect(try decode(json).strings == expected)
    }

    @Test("An id that isn't a number is marked as synthetic")
    func identifiers() throws {
        let number = try decode(#""42""#, as: ID.self)
        #expect(number.id == 42 && !number.isSynthetic)
        #expect(try decode("42", as: ID.self).id == 42)
        #expect(try decode(#""abc""#, as: ID.self).isSynthetic)
    }
}
