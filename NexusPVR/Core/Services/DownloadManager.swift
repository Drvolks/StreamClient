//
//  DownloadManager.swift
//  NexusPVR
//
//  Queues, runs and tracks offline downloads
//

import Combine
import Foundation

/// The Downloads feature's view-facing state and engine.
///
/// Downloads run one at a time. The bottleneck is the server, and a catch-up
/// session holds a tuner-like resource on it for as long as it is open, so
/// there is nothing to gain from running two at once and a real risk in it.
@MainActor
final class DownloadManager: ObservableObject {
    /// Newest first.
    @Published private(set) var items: [DownloadItem] = [] {
        didSet { publishActiveCount() }
    }
    /// The downloads directory, cached from the store so views can build file
    /// URLs without awaiting the actor.
    @Published private(set) var directory: URL?
    /// Set when starting a download fails outright (no space, unwritable
    /// folder); the view shows it in an alert and clears it.
    @Published var startError: String?

    /// Set once at startup so the sidebar badge can track activity without
    /// observing this manager (and so re-rendering on every progress tick).
    weak var appState: AppState?

    private let store: DownloadStore
    /// The download in progress, and what stops it.
    private var running: (id: UUID, remuxer: MediaRemuxer)?

    init(store: DownloadStore = DownloadStore()) {
        self.store = store
        // The player doesn't know where downloads live, so it announces the
        // position and this writes it down.
        //
        // The token is deliberately not kept for removal: a `@MainActor` type's
        // `deinit` is nonisolated and can't touch the non-`Sendable` token, and
        // the app holds exactly one manager for its whole lifetime. The weak
        // capture makes an outlived registration a no-op.
        NotificationCenter.default.addObserver(
            forName: .downloadPositionDidChange, object: nil, queue: .main
        ) { [weak self] notification in
            guard let id = notification.userInfo?["downloadId"] as? UUID,
                  let position = notification.userInfo?["position"] as? Double else { return }
            Task { @MainActor [weak self] in
                await self?.recordPlaybackPosition(position, for: id)
            }
        }
    }

    // MARK: - Library

    /// Loads the library from disk. Cheap enough to call on every appearance.
    ///
    /// Anything this manager is currently downloading is kept as it stands in
    /// memory: on disk a running item still reads as `queued` (progress isn't
    /// written per packet), so a plain re-read would mistake a live download
    /// for one the app abandoned and report it as interrupted.
    func refresh() async {
        do {
            directory = try? await store.directory()
            let inFlight = items.filter(\.state.isActive)
            let inFlightIds = Set(inFlight.map(\.id))
            let stored = try await store.scan(preserving: inFlightIds)
            items = (inFlight + stored.filter { !inFlightIds.contains($0.id) }).sorted { $0.createdAt > $1.createdAt }
        } catch {
            startError = error.localizedDescription
        }
    }

    /// Whether this source is already downloading or downloaded, so the UI can
    /// say "Downloaded" instead of offering it again. A failed attempt doesn't
    /// count — that one is worth offering again.
    func hasDownload(for source: DownloadSource) -> Bool {
        items.contains { $0.source == source && ($0.state.isActive || $0.state == .completed) }
    }

    /// Local file URL for a finished download. Synchronous because the rows
    /// need it while building their body — `ShareLink` wants the URL up front,
    /// not from a task.
    func fileURL(for item: DownloadItem) -> URL? {
        directory?.appendingPathComponent(item.fileName)
    }

    /// Stores how far playback got, so the next Play resumes there.
    func recordPlaybackPosition(_ position: Double, for id: UUID) async {
        guard items.contains(where: { $0.id == id && $0.state == .completed }) else { return }
        await save(id) { $0.playbackPosition = position }
    }

    /// Forgets the position, so playback starts from the beginning again.
    func clearPlaybackPosition(for item: DownloadItem) async {
        await save(item.id) { $0.playbackPosition = nil }
    }

    /// Takes a download out of the library, file included, stopping it first if
    /// it is running: a half-written file is of no use to anyone.
    func remove(_ item: DownloadItem) async {
        if let running, running.id == item.id {
            running.remuxer.cancel()
        } else {
            await discard(item.id)
        }
    }

    private func discard(_ id: UUID) async {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        try? await store.delete(items.remove(at: index))
    }

    private func update(_ id: UUID, _ change: (inout DownloadItem) -> Void) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        change(&items[index])
    }

    private func save(_ id: UUID, _ change: (inout DownloadItem) -> Void = { _ in }) async {
        update(id, change)
        guard let item = items.first(where: { $0.id == id }) else { return }
        try? await store.save(item)
    }

    private func publishActiveCount() {
        // No downloads UI on tvOS, so no badge to feed.
        #if !os(tvOS)
        appState?.set(\.activeDownloadCount, items.count(where: \.state.isActive))
        #endif
    }

    // MARK: - Queue

    /// Queues an aired catch-up program.
    @discardableResult
    func download(_ program: Program, on channel: Channel, using client: any PVRClientProtocol) throws -> Task<Void, Never> {
        guard let uuid = client.channelUUID(forChannelId: channel.id) else { throw PVRClientError.catchupUnavailable }
        let item = DownloadItem.catchup(program: program, channel: channel, channelUuid: uuid)
        return Task { await enqueue(item, using: client) }
    }

    /// Queues a completed server recording.
    @discardableResult
    func download(_ recording: Recording, using client: any PVRClientProtocol) -> Task<Void, Never> {
        Task { await enqueue(.recording(recording), using: client) }
    }

    /// Starts a failed download over. The source is re-resolved from scratch —
    /// a catch-up session's archive offset is fixed at mint time, so there is
    /// no byte offset worth resuming from.
    func retry(_ item: DownloadItem, using client: any PVRClientProtocol) async {
        guard !item.state.isActive else { return }
        await discard(item.id)
        var fresh = item
        fresh.state = .queued
        fresh.writtenSeconds = nil
        fresh.byteSize = nil
        fresh.fileExtension = "mp4"
        await enqueue(fresh, using: client)
    }

    private func enqueue(_ item: DownloadItem, using client: any PVRClientProtocol) async {
        if let available = await store.availableBytes(), available < DownloadPolicy.minimumFreeBytes {
            startError = "Not enough free disk space to start this download."
            return
        }
        do {
            try await store.save(item)
        } catch {
            startError = error.localizedDescription
            return
        }
        items.insert(item, at: 0)
        await runQueue(using: client)
    }

    private func runQueue(using client: any PVRClientProtocol) async {
        guard running == nil else { return }
        // The oldest queued item is the last one of the list.
        while let next = items.last(where: { $0.state == .queued }) {
            let remuxer = MediaRemuxer()
            running = (next.id, remuxer)
            do {
                let result = try await fetch(next, with: remuxer, using: client)
                guard DownloadPolicy.isUsable(writtenSeconds: result.seconds) else {
                    throw PVRClientError.apiError("The server returned no usable video.")
                }
                update(next.id) {
                    $0.state = .completed
                    $0.writtenSeconds = result.seconds
                    $0.byteSize = result.bytes
                    $0.fileExtension = result.url.pathExtension
                }
            } catch {
                update(next.id) { $0.state = .failed(message: error.localizedDescription) }
            }
            if remuxer.isCancelled { await discard(next.id) } else { await save(next.id) }
            running = nil
        }
    }

    /// Writes the source of `item` to disk.
    ///
    /// iOS suspends the app soon after the user switches away, which kills the
    /// download; the next launch reports it as interrupted (`DownloadStore.scan`).
    private func fetch(
        _ item: DownloadItem, with remuxer: MediaRemuxer, using client: any PVRClientProtocol
    ) async throws -> MediaRemuxer.Result {
        let endBackgroundTask = BackgroundWork.begin("Offline download")
        defer { endBackgroundTask() }

        let input: URL
        var sessionId: String?
        switch item.source {
        case .recording(let id):
            input = try await client.recordingStreamURL(recordingId: id)
        case .catchup(let channelUuid, let start):
            // Opened only now: the session wouldn't survive a wait in the queue.
            (input, sessionId) = try await client.startCatchupSession(channelUuid: channelUuid, start: start)
        }
        defer {
            if let sessionId {
                BackgroundWork.run("End catch-up session") { await client.endCatchupSession(sessionId) }
            }
        }

        let directory = try await store.directory()
        self.directory = directory
        update(item.id) { $0.state = .running(seconds: 0, bytes: 0) }
        return try await remuxer.run(
            input: input,
            headers: client.streamAuthHeaders(),
            outputDirectory: directory,
            baseName: item.id.uuidString,
            stopAfterSeconds: item.stopAfterSeconds,
            onProgress: { [weak self, id = item.id] seconds, bytes in
                Task { @MainActor in self?.reportProgress(of: id, seconds: seconds, bytes: bytes) }
            }
        )
    }

    /// The last report can arrive after the end of the download.
    private func reportProgress(of id: UUID, seconds: Double, bytes: Int64) {
        update(id) {
            if $0.state.isActive { $0.state = .running(seconds: seconds, bytes: bytes) }
        }
    }
}
