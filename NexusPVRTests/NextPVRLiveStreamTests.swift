//
//  NextPVRLiveStreamTests.swift
//  NexusPVRTests
//
//  Releasing the live stream a player leaves, without touching the one that
//  has been opened since. Every opening signs in again, and the server only
//  knows a stream under the SID that opened it.
//

import Testing
import Foundation
@testable import NextPVR

@MainActor
struct NextPVRLiveStreamTests {

    private let server: FakeNextPVRServer
    private let client: NextPVRClient

    init() async throws {
        server = try FakeNextPVRServer()
        client = try await server.start()
        client.streamQualityOverride = .original
    }

    @Test("Leaving a channel stops its stream, once")
    func stopsItsStream() async throws {
        defer { server.stop() }
        let url = try await client.liveStreamURL(channelId: 1)
        #expect(client.hasActiveLiveStream)

        await client.stopLiveStream(openedAt: url)
        await client.stopLiveStream(openedAt: url)

        #expect(server.streamRequests == ["channel.stream.start sid1", "channel.stream.stop sid1"])
        #expect(!client.hasActiveLiveStream)
    }

    @Test("A player that closes after the next channel opened leaves that one playing")
    func leavesTheNextStreamAlone() async throws {
        defer { server.stop() }
        let first = try await client.liveStreamURL(channelId: 1)
        let second = try await client.liveStreamURL(channelId: 2)
        #expect(first != second)

        await client.stopLiveStream(openedAt: first)

        // The first was released when the second opened.
        #expect(server.streamRequests == [
            "channel.stream.start sid1", "channel.stream.stop sid1", "channel.stream.start sid2",
        ])
        #expect(client.hasActiveLiveStream)
    }

    /// A picture-in-picture window has to let go of the stream first.
    @Test("Opening the next channel announces the stop before asking the server for it")
    func announcesTheStop() async throws {
        defer { server.stop() }
        let first = try await client.liveStreamURL(channelId: 1)
        var requestsWhenAnnounced: [String]?
        let observer = NotificationCenter.default.addObserver(
            forName: .liveStreamWillStop, object: nil, queue: nil
        ) { note in
            guard note.object as? URL == first else { return }
            MainActor.assumeIsolated { requestsWhenAnnounced = server.streamRequests }
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        _ = try await client.liveStreamURL(channelId: 2)

        #expect(requestsWhenAnnounced == ["channel.stream.start sid1"])
    }

    @Test("A recording opened meanwhile doesn't keep the channel from being released")
    func stopsUnderTheSIDThatOpenedIt() async throws {
        defer { server.stop() }
        let url = try await client.liveStreamURL(channelId: 1)
        _ = try await client.recordingStreamURL(recordingId: 9)

        await client.stopLiveStream(openedAt: url)

        #expect(server.streamRequests == ["channel.stream.start sid1", "channel.stream.stop sid1"])
    }

    /// Picture in picture goes on while a recording is being prepared.
    @Test("A channel is renewed under the SID that opened it")
    func renewsUnderTheSIDThatOpenedIt() async throws {
        defer { server.stop() }
        _ = try await client.liveStreamURL(channelId: 1)
        _ = try await client.recordingStreamURL(recordingId: 9)

        _ = try await client.renewLiveStream()

        #expect(server.streamRequests == ["channel.stream.start sid1", "channel.transcode.lease sid1"])
    }

    @Test("A transcoded channel that is slow to stop doesn't take the next one with it")
    func slowTranscodeStop() async throws {
        defer { server.stop() }
        client.streamQualityOverride = .p720
        let transcoded = try await client.liveStreamURL(channelId: 1)
        client.streamQualityOverride = .original

        server.heldMethod = "channel.transcode.stop"
        async let stop: Void = client.stopLiveStream(openedAt: transcoded)
        while !server.streamRequests.contains("channel.transcode.stop sid1") { await Task.yield() }
        _ = try await client.liveStreamURL(channelId: 2)
        server.release()
        await stop

        #expect(server.streamRequests == [
            "channel.transcode.initiate sid1", "channel.transcode.stop sid1", "channel.stream.start sid2",
        ])
        #expect(client.hasActiveLiveStream)
    }
}
