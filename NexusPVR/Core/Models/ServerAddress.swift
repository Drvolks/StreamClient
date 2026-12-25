//
//  ServerAddress.swift
//  PVR Client
//
//  The parts of an address typed by the user, such as "192.168.1.5:9191" or
//  "https://pvr.example.com/tv"
//

import Foundation

nonisolated struct ServerAddress {
    /// "http" or "https", when one was typed.
    let scheme: String?
    /// Keeps a port that isn't a number.
    let host: String
    let port: Int?
    /// Without the trailing slashes.
    let path: String

    init(_ text: String) {
        var rest = text.trimmingCharacters(in: .whitespacesAndNewlines)[...]
        let typed = ["https", "http"].first { rest.lowercased().hasPrefix("\($0)://") }
        if let typed { rest = rest.dropFirst(typed.count + 3) }
        while rest.last == "/" { rest.removeLast() }
        let authority = rest.prefix { $0 != "/" }
        let parts = authority.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        scheme = typed
        port = parts.count == 2 ? Int(parts[1]) : nil
        host = String(port == nil ? authority : parts[0])
        path = String(rest[authority.endIndex...])
    }

    static func defaultPort(_ scheme: String?) -> Int { scheme == "https" ? 443 : 80 }
}
