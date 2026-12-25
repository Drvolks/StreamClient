//
//  RecordingsViewModel+DurationProbe.swift
//  PVR Client
//
//  Checks how long the recorded files really play (Settings › Recordings)
//

import Foundation

extension RecordingsViewModel {
    /// Recordings checked at the same time. Each check sends the server
    /// several range requests, so a library of thousands is walked a couple
    /// at a time instead of all at once.
    nonisolated static let maxConcurrentProbes = 2
    /// Most bytes a single probe request keeps, whatever the server sends:
    /// one that ignores `Range` answers with the whole recording.
    nonisolated static let maxProbeResponseBytes = 4 * 1_048_576

    func probeDurations() {
        probeTask?.cancel()
        probeTask = nil
        durationMismatches.removeAll()
        durationUnverifiable.removeAll()
        guard verifiesDurations() else { return }

        let pending = recordingsToProbe()
        guard !pending.isEmpty else { return }
        print("Duration probe: \(pending.count) completed recordings to check")
        probeTask = Task { [weak self] in
            await withTaskGroup(of: Void.self) { group in
                for (index, item) in pending.enumerated() {
                    // Wait for a check to finish before starting the next.
                    if index >= Self.maxConcurrentProbes { await group.next() }
                    guard !Task.isCancelled else { break }
                    group.addTask { [weak self] in
                        await self?.probe(item.recording, expected: item.expectedDuration)
                    }
                }
                if Task.isCancelled { group.cancelAll() }
            }
        }
    }

    /// The completed recordings whose duration still needs checking: a
    /// trusted cached result settles the others. A cached mismatch isn't
    /// trusted, since the file may have been fixed.
    func recordingsToProbe() -> [(recording: Recording, expectedDuration: Int)] {
        let cache = Self.probeCache
        return completedRecordings.compactMap { recording in
            guard recording.recordingStatus.isCompleted,
                  let expected = recording.duration, expected > 0 else { return nil }
            if let cached = cache[String(recording.id)] {
                if Self.isPlausible(cached, expected: expected) { return nil }
                Self.probeCache[String(recording.id)] = nil
            }
            return (recording, expected)
        }
    }

    private func probe(_ recording: Recording, expected: Int) async {
        do {
            let probe = RecordingDurationProbe(
                url: try await client.recordingStreamURL(recordingId: recording.id),
                headers: client.streamAuthHeaders(),
                expected: expected
            )
            #if DISPATCHERPVR
            let result = try await probe.mkvDuration()
            #else
            let fileExtension = recording.file?.lowercased().components(separatedBy: ".").last ?? ""
            let result = try await ["mp4", "m4v"].contains(fileExtension)
                ? probe.mp4Duration()
                : probe.transportStreamDuration()
            #endif
            switch result {
            case .detected(let seconds):
                record(seconds, for: recording, expected: expected)
            case .unverifiable(let reason):
                durationUnverifiable.insert(recording.id)
                print("Duration probe: '\(recording.name)' — \(reason)")
            case .inconclusive(let reason):
                print("Duration probe: '\(recording.name)' — \(reason)")
            }
        } catch {
            print("Duration probe: FAILED '\(recording.name)' — \(error.localizedDescription)")
        }
    }

    private func record(_ detected: Int, for recording: Recording, expected: Int) {
        let isPlausible = Self.isPlausible(detected, expected: expected)
        Self.probeCache[String(recording.id)] = isPlausible ? detected : nil
        guard !isPlausible else { return }
        print("Duration probe: MISMATCH '\(recording.name)' — expected \(expected)s, detected \(detected)s")
        durationMismatches[recording.id] = (expected, detected)
    }

    private static func isPlausible(_ detected: Int, expected: Int) -> Bool {
        detected >= expected * 90 / 100
    }

    /// Durations found before, by recording id, shared between devices.
    private static var probeCache: [String: Int] {
        get { NSUbiquitousKeyValueStore.default.dictionary(forKey: "DurationProbeCache") as? [String: Int] ?? [:] }
        set { NSUbiquitousKeyValueStore.default.set(newValue, forKey: "DurationProbeCache") }
    }

    /// Fetches `request`, keeping at most `maxBytes` of the body and closing
    /// the connection once that many have arrived, so a server that ignores
    /// `Range` can't stream a whole recording into memory.
    @concurrent
    nonisolated static func fetchCapped(
        _ request: URLRequest,
        maxBytes: Int = maxProbeResponseBytes,
        delegate: (any URLSessionTaskDelegate & Sendable)? = nil
    ) async throws -> (Data, URLResponse) {
        let (bytes, response) = try await URLSession.shared.bytes(for: request, delegate: delegate)
        defer { bytes.task.cancel() }
        var data = Data()
        data.reserveCapacity(min(maxBytes, 2_097_152))
        guard maxBytes > 0 else { return (data, response) }
        for try await byte in bytes {
            data.append(byte)
            if data.count >= maxBytes { break }
        }
        return (data, response)
    }
}
