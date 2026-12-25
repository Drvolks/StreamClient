//
//  FakeStreamStatusServer.swift
//  NexusPVRTests
//
//  One channel being streamed, from two possible sources
//

import Foundation
@testable import NextPVR

@MainActor
final class FakeStreamStatusServer: StreamStatusProviding {
    /// Every request fails while set.
    var error: Error?
    var activeStreamId = 1
    private(set) var streamRequests = 0
    private(set) var switches: [Int] = []

    private func decode<Value: Decodable>(_ json: String) throws -> Value {
        if let error { throw error }
        return try JSONDecoder().decode(Value.self, from: Data(json.utf8))
    }

    func getProxyStatus() async throws -> ProxyStatusResponse {
        try decode(#"{"channels":[{"channel_id":"abc","channel_name":"News","stream_id":\#(activeStreamId),"state":"active"}]}"#)
    }

    func getM3UAccounts() async throws -> [M3UAccount] {
        try decode(#"""
        [{"id":2,"name":"Provider","status":"error","profiles":[{"id":9,"name":"Provider Default"}]},
         {"id":3,"name":"Locked","status":"error","locked":true},
         {"id":4,"name":"Unused","status":"error","is_active":false}]
        """#)
    }

    func channelId(forUUID uuid: String) async -> Int? { uuid == "abc" ? 7 : nil }

    func getChannelStreams(channelId: Int) async throws -> [ChannelStream] {
        streamRequests += 1
        return try decode(#"[{"id":1,"name":"Main"},{"id":2,"name":"Backup"}]"#)
    }

    func switchStream(channelUUID: String, streamId: Int) async throws {
        if let error { throw error }
        switches.append(streamId)
    }
}
