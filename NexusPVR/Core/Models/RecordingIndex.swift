//
//  RecordingIndex.swift
//  PVR Client
//
//  Finds the recording of a program
//

import Foundation

nonisolated struct RecordingIndex {
    private var byEventId: [Int: Recording] = [:]
    /// For servers whose recordings don't carry the guide's event ids.
    private var byNameAndStart: [String: Recording] = [:]

    init(_ recordings: [Recording] = []) {
        for recording in recordings {
            if let id = recording.epgEventId, byEventId[id] == nil {
                byEventId[id] = recording
            }
            if let start = recording.startTime {
                let key = Self.key(name: recording.name, start: start)
                if byNameAndStart[key] == nil { byNameAndStart[key] = recording }
            }
        }
    }

    subscript(program: Program) -> Recording? {
        byEventId[program.id] ?? byNameAndStart[Self.key(name: program.name, start: program.start)]
    }

    private static func key(name: String, start: Int) -> String {
        "\(name.lowercased())_\(start)"
    }
}
