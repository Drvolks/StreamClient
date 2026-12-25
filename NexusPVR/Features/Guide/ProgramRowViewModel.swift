//
//  ProgramRowViewModel.swift
//  PVR Client
//
//  State and actions of a program's row in Topics and Search: its recording,
//  and an earlier airing's
//

import Foundation
import Combine

@MainActor
final class ProgramRowViewModel: ObservableObject {
    @Published private(set) var isScheduled = false
    @Published private(set) var isRecording = false
    @Published private(set) var isProcessing = false
    /// An earlier airing that was recorded in the last two days.
    @Published private(set) var existingRecording: Recording?
    /// An earlier airing that is set to record.
    @Published private(set) var earlierScheduled: Recording?
    private var recordingId: Int?

    let program: Program
    let channel: Channel

    init(program: Program, channel: Channel) {
        self.program = program
        self.channel = channel
    }

    var detail: ProgramDetail {
        ProgramDetail(
            program: program, channel: channel, recordingId: recordingId, completedRecording: existingRecording
        )
    }

    /// When it airs, and where.
    var airingText: String {
        let times = GuideCellTimeLabel.text(
            start: program.startDate, end: program.endDate, width: GuideCellTimeLabel.fullWidth
        )
        return "\(times) · \(channel.name)"
    }

    var description: String? {
        program.subtitle?.nonBlank ?? program.desc?.nonBlank
    }

    /// Says when this program was already recorded, or is set to record at
    /// an earlier airing, so the user can skip this one.
    var earlierRecordingNote: String? {
        func note(_ text: String, _ recording: Recording?) -> String? {
            recording?.startDate.map {
                "\(text) · \($0.formatted(date: .abbreviated, time: .omitted)) \(GuideCellTimeLabel.time($0))"
            }
        }
        return note("Already recorded", existingRecording) ?? note("Recording an earlier airing", earlierScheduled)
    }

    func checkIfScheduled(using client: PVRClient) async {
        guard let (completed, active, scheduled) = try? await client.getAllRecordings() else { return }

        if let recording = (completed + active + scheduled).first(where: { $0.epgEventId == program.id }) {
            isScheduled = true
            isRecording = recording.recordingStatus == .recording
            recordingId = recording.id
        }

        let name = Self.normalizeProgramName(program.name)
        let cutoff = Date().addingTimeInterval(-48 * 3600)
        existingRecording = completed.first {
            $0.recordingStatus == .ready
                && ($0.startDate ?? .distantPast) > cutoff
                && Self.normalizeProgramName($0.name) == name
        } ?? existingRecording
        earlierScheduled = scheduled.first {
            $0.recordingStatus == .pending
                && $0.epgEventId != program.id
                && ($0.startTime ?? 0) < program.start
                && Self.normalizeProgramName($0.name) == name
        } ?? earlierScheduled
    }

    /// Records the program, or cancels its recording.
    func toggleRecording(using client: PVRClient, onChanged: @escaping () -> Void) {
        isProcessing = true
        Task {
            defer { isProcessing = false }
            do {
                if isScheduled, let recordingId {
                    try await client.cancelRecording(recordingId: recordingId)
                    isScheduled = false
                    self.recordingId = nil
                } else {
                    try await client.scheduleRecording(program: program, channel: channel)
                    isScheduled = true
                    await checkIfScheduled(using: client)
                }
                onChanged()
            } catch {
                // The row keeps showing the state it had.
            }
        }
    }

    /// For matching airings of the same program: without the "New" marker,
    /// case or extra spaces.
    nonisolated static func normalizeProgramName(_ name: String) -> String {
        name
            .replacingOccurrences(of: " \(EPGTitleMarkers.new)", with: "")
            .lowercased()
            .split(separator: " ")
            .joined(separator: " ")
    }
}
