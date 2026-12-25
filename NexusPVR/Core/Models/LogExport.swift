//
//  LogExport.swift
//  PVR Client
//
//  A log to share: the whole Event Log or one playback session
//

import CoreTransferable
import Foundation
import UniformTypeIdentifiers

nonisolated struct LogExport: Identifiable, Sendable {
    let id = UUID()
    let title: String
    let fileName: String
    /// Called only when the viewer actually shares it.
    let makeText: @Sendable () -> String

    static func eventLog(events: [NetworkEvent], sessions: [UUID: PlaybackSession]) -> LogExport {
        LogExport(title: "Event Log", fileName: EventLogExporter.fileName()) {
            EventLogExporter.text(events: events, sessions: sessions)
        }
    }

    static func session(_ session: PlaybackSession) -> LogExport {
        LogExport(title: "Playback Session", fileName: EventLogExporter.fileName(now: session.startedAt)) {
            EventLogExporter.text(session: session)
        }
    }
}

#if !os(tvOS)
nonisolated extension LogExport: Transferable {
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .plainText) { export in
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(export.fileName)
            try Data(export.makeText().utf8).write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
    }
}
#endif
