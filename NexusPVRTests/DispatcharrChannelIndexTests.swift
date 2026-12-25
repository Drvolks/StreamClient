//
//  DispatcharrChannelIndexTests.swift
//  NexusPVRTests
//
//  Finding channels from what programmes and streams refer to
//

import Foundation
import Testing
@testable import NextPVR

@MainActor
struct DispatcharrChannelIndexTests {
    private let channels = try! JSONDecoder().decode([DispatcharrChannel].self, from: Data("""
    [{"id": 1, "name": "A", "tvg_id": "a.ca", "logo_id": 10, "uuid": "u1", "epg_data_id": 100},
     {"id": 2, "name": "B", "tvg_id": "a.ca", "uuid": "u2", "epg_data_id": 100},
     {"id": 3, "name": "C", "tvg_id": "", "uuid": "u3", "epg_data_id": 101}]
    """.utf8))

    private func program(_ fields: String) throws -> DispatcharrProgram {
        try JSONDecoder().decode(DispatcharrProgram.self, from: Data("""
        {"id": 1, "title": "T", "start_time": "", "end_time": "", \(fields)}
        """.utf8))
    }

    @Test("A programme airs on its channel, else on those of its EPG source, else of its tvg_id", arguments: [
        (#""channel": 9, "epg_data_id": 100"#, [9]), (#""epg_data_id": 100, "tvg_id": "u3""#, [1, 2]),
        (#""epg_data_id": 5, "tvg_id": "u3""#, [3]), (#""tvg_id": "a.ca""#, [1, 2]), (#""tvg_id": """#, [])
    ])
    func channelIds(fields: String, expected: [Int]) throws {
        #expect(DispatcharrChannelIndex(channels: channels).channelIds(for: try program(fields)) == expected)
    }

    @Test("Channels are found by stream id, and also by their EPG source's tvg_id")
    func lookups() async throws {
        let index = await DispatcharrChannelIndex(channels: channels)
            .addingEPGSources(of: channels) { $0 == 101 ? "source.ca" : nil }
        #expect(index.channelIdsByUUID == ["u1": 1, "u2": 2, "u3": 3])
        #expect(index.uuids[2] == "u2")
        #expect(index.logoIds == [1: 10])
        #expect(index.channelIds(for: try program(#""tvg_id": "source.ca""#)) == [3])
    }
}
