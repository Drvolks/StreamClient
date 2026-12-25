//
//  NetworkEvent.swift
//  DispatcherPVR
//
//  One entry of the Event Log
//

import Foundation

struct NetworkEvent: Identifiable, Sendable {
    let id = UUID()
    let timestamp: Date
    let method: String
    let path: String
    let statusCode: Int?
    let isSuccess: Bool
    let durationMs: Int
    let responseSize: Int
    let errorDetail: String?
    /// Host the request or stream went to, with a non-default port when one
    /// was used (e.g. "pvr.example.com" or "192.168.1.50:8866"). Tells the
    /// server address and the custom host apart in the log (#165).
    var host: String? = nil
    /// Set on the row that stands for a playback session; the session itself
    /// is in `NetworkEventLog.sessions`.
    var sessionId: UUID? = nil

    /// "host" or "host:port" for `url`; nil when it has no host.
    nonisolated static func hostLabel(for url: URL?) -> String? {
        guard let url, let host = url.host, !host.isEmpty else { return nil }
        if let port = url.port { return "\(host):\(port)" }
        return host
    }
}
