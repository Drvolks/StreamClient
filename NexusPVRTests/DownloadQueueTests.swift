//
//  DownloadQueueTests.swift
//  PVR Client
//
//  Downloads from the queue to the file, copied from a sound file made up here
//

import Foundation
import Testing
@testable import NextPVR

@MainActor
struct DownloadQueueTests {
    private let client = FakePVRClient()
    private let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("DownloadQueueTests-\(UUID().uuidString)", isDirectory: true)

    private func manager() -> DownloadManager {
        DownloadManager(store: DownloadStore(directory: directory))
    }

    /// `seconds` of silence in a WAV file.
    private func source(seconds: Int) throws -> URL {
        let byteCount = UInt32(seconds * 8000)
        var wav = Data()
        func append(_ text: String) { wav.append(contentsOf: text.utf8) }
        func append32(_ value: UInt32) { withUnsafeBytes(of: value.littleEndian) { wav.append(contentsOf: $0) } }
        func append16(_ value: UInt16) { withUnsafeBytes(of: value.littleEndian) { wav.append(contentsOf: $0) } }
        append("RIFF"); append32(36 + byteCount); append("WAVEfmt "); append32(16)
        append16(1); append16(1); append32(8000); append32(8000); append16(1); append16(8)
        append("data"); append32(byteCount)
        wav.append(Data(repeating: 128, count: Int(byteCount)))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("source.wav")
        try wav.write(to: url)
        return url
    }

    @Test("A recording ends up in the library, file included, and stays there")
    func recording() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        client.streamURL = try source(seconds: 8)
        let manager = manager()
        await manager.download(Recording(id: 4, name: "Concert"), using: client).value

        let item = try #require(manager.items.first)
        #expect(item.state == .completed && client.requests == ["stream 4"])
        #expect(abs((item.writtenSeconds ?? 0) - 8) < 0.5 && (item.byteSize ?? 0) > 0)
        #expect(FileManager.default.fileExists(atPath: try #require(manager.fileURL(for: item)).path))

        let reloaded = self.manager()
        await reloaded.refresh()
        #expect(reloaded.items.map(\.state) == [.completed])

        await reloaded.remove(item)
        #expect(reloaded.items.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: try #require(manager.fileURL(for: item)).path))
    }

    @Test("A catch-up program is cut a minute after its end, and its session closed")
    func catchup() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        client.streamURL = try source(seconds: 120)
        let manager = manager()
        let program = Program(id: 1, name: "News", subtitle: nil, desc: nil, start: 1_783_605_600, end: 1_783_605_610, genres: nil, channelId: 2)
        try await manager.download(program, on: Channel(id: 2, name: "News", number: 2), using: client).value

        let item = try #require(manager.items.first)
        #expect(item.state == .completed && abs((item.writtenSeconds ?? 0) - 70) < 2)
        try await Task.sleep(for: .milliseconds(100))
        #expect(client.requests == ["catch-up uuid-2 2026-07-09T14:00:00Z", "end session"])
    }

    @Test("A failed download says why, and can be started over")
    func retry() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        client.error = .sessionExpired
        let manager = manager()
        await manager.download(Recording(id: 4, name: "Concert"), using: client).value
        let failed = try #require(manager.items.first)
        #expect(failed.state == .failed(message: PVRClientError.sessionExpired.localizedDescription))

        client.error = nil
        client.streamURL = try source(seconds: 8)
        await manager.retry(failed, using: client)
        #expect(manager.items.map(\.state) == [.completed] && manager.items.first?.id == failed.id)
    }

    @Test("Too little video to be worth keeping is a failure")
    func tooShort() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        client.streamURL = try source(seconds: 2)
        let manager = manager()
        await manager.download(Recording(id: 4, name: "Concert"), using: client).value
        #expect(manager.items.map(\.state) == [.failed(message: "The server returned no usable video.")])
    }

    @Test("A download removed while it starts leaves nothing behind, and lets the next one through")
    func removedWhileStarting() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        client.streamURL = try source(seconds: 8)
        let manager = manager()
        client.onStreamRequest = { [client] in
            client.onStreamRequest = nil
            // One waits its turn while the first is taken out.
            let first = manager.items[0]
            _ = manager.download(Recording(id: 5, name: "Next"), using: client)
            while manager.items.count < 2 { await Task.yield() }
            await manager.remove(first)
        }
        await manager.download(Recording(id: 4, name: "Concert"), using: client).value
        #expect(manager.items.map(\.title) == ["Next"] && manager.items.map(\.state) == [.completed])
        #expect(client.requests == ["stream 4", "stream 5"])
    }
}
