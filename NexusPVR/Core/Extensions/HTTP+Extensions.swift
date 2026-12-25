//
//  HTTP+Extensions.swift
//  PVR Client
//
//  Shortcuts for reading HTTP responses
//

import Foundation

extension URLResponse {
    /// The HTTP status code; nil for a non-HTTP response.
    nonisolated var httpStatus: Int? { (self as? HTTPURLResponse)?.statusCode }

    /// Whether this is an HTTP response with a 2xx status.
    nonisolated var isHTTPSuccess: Bool { httpStatus?.isHTTPSuccess ?? false }

    nonisolated func header(_ name: String) -> String? {
        (self as? HTTPURLResponse)?.value(forHTTPHeaderField: name)
    }
}

extension Int {
    /// Whether this status code is a 2xx.
    nonisolated var isHTTPSuccess: Bool { (200...299).contains(self) }
}

extension String {
    /// Percent-encoded for a URL query or, with `.urlPathAllowed`, a path.
    nonisolated func urlEncoded(_ allowed: CharacterSet = .urlQueryAllowed) -> String {
        addingPercentEncoding(withAllowedCharacters: allowed) ?? self
    }

    /// Trimmed of white space, or nil when nothing is left.
    nonisolated var nonBlank: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Itself, or nil when empty.
    nonisolated var nonEmpty: String? { isEmpty ? nil : self }
}
