//
//  XMLFieldsTests.swift
//  NexusPVRTests
//
//  What NextPVR answers in XML
//

import Foundation
import Testing
@testable import NextPVR

@MainActor
struct XMLFieldsTests {
    @Test("Reads the texts and attributes by element name")
    func fields() throws {
        let xml = try #require(XMLFields(Data("<rsp stat=\"ok\"><percentage> 100 </percentage><final>true</final></rsp>".utf8)))
        #expect(xml.texts["percentage"] == "100")
        #expect(xml.attributes["rsp"]?["stat"] == "ok")
        #expect(xml.isTrue("final"))
        #expect(!xml.isTrue("percentage2"))
    }

    @Test("Refuses what isn't XML")
    func malformed() {
        #expect(XMLFields(Data("<rsp><percentage>".utf8)) == nil)
        #expect(XMLFields(Data("not found".utf8)) == nil)
    }
}
