//
//  NetworkRetryPolicy.swift
//  PVR Client
//
//  Which failures of a request are worth another try, and when
//

import Foundation

nonisolated enum NetworkRetryPolicy {
    static let maxAttempts = 5
    private static let delays: [Double] = [0.5, 1.0, 2.0, 4.0, 6.0]
    static let httpStatusCodes: Set<Int> = [408, 425, 429, 500, 502, 503, 504]
    private static let urlErrorCodes: Set<URLError.Code> = [
        .timedOut, .cannotFindHost, .cannotConnectToHost, .networkConnectionLost, .dnsLookupFailed,
        .notConnectedToInternet, .internationalRoamingOff, .callIsActive, .dataNotAllowed,
        .cannotLoadFromNetwork, .secureConnectionFailed, .badServerResponse, .cannotParseResponse
    ]
    private static let posixErrorCodes: Set<POSIXErrorCode> = [
        .ECONNABORTED, .ECONNREFUSED, .ECONNRESET, .EPIPE, .ETIMEDOUT
    ]

    static func delay(afterAttempt attempt: Int) -> Duration {
        .seconds(delays[min(attempt - 1, delays.count - 1)] + Double(attempt) * 0.15)
    }

    /// Whether `error`, or an error underneath it, is transient. `inspect` is
    /// told about each error that isn't a plain `URLError`, for the log.
    static func isTransient(_ error: Error, inspect: (String) -> Void) -> Bool {
        if let urlError = error as? URLError { return urlErrorCodes.contains(urlError.code) }

        let error = error as NSError
        inspect("Inspecting NSError domain=\(error.domain) code=\(error.code) desc=\(error.localizedDescription)")
        if error.domain == NSURLErrorDomain, urlErrorCodes.contains(URLError.Code(rawValue: error.code)) {
            return true
        }
        if error.domain == NSPOSIXErrorDomain,
           let code = POSIXErrorCode(rawValue: Int32(error.code)), posixErrorCodes.contains(code) {
            return true
        }
        if let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError {
            return isTransient(underlying, inspect: inspect)
        }
        inspect("NSError is not retryable; returning false for domain=\(error.domain) code=\(error.code)")
        return false
    }

    /// What the Event Log says about a failed attempt.
    static func describe(_ error: Error, attempt: Int, willRetry: Bool) -> String {
        let nsError = error as NSError
        var parts: [String] = []

        if nsError.domain == NSURLErrorDomain {
            parts.append("URLError(\(nsError.code): \(URLError.Code(rawValue: nsError.code)))")
        } else {
            parts.append("\(nsError.domain)(\(nsError.code))")
        }
        if let nwPath = nsError.userInfo["NSURLErrorNWPathKey"] ?? nsError.userInfo["_NSURLErrorNWPathKey"] {
            parts.append("nwPath=\(nwPath)")
        }
        if let url = nsError.userInfo[NSURLErrorFailingURLErrorKey] ?? nsError.userInfo["NSErrorFailingURLStringKey"] {
            parts.append("url=\(url)")
        }
        parts.append(error.localizedDescription)
        if willRetry { parts.append("(retrying \(attempt)/\(maxAttempts))") }
        return parts.joined(separator: " ")
    }
}
