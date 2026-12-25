//
//  RemuxError.swift
//  PVR Client
//
//  Why a stream could not be copied to a file
//

import Foundation
import Libavutil

nonisolated enum RemuxError: LocalizedError, Equatable {
    case openInput(String)
    case noPlayableStreams
    case openOutput(String)
    case writeFailed(String)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .openInput(let detail): "Couldn't open the stream: \(detail)"
        case .noPlayableStreams: "The stream contained no video or audio."
        case .openOutput(let detail): "Couldn't create the file: \(detail)"
        case .writeFailed(let detail): "Writing failed: \(detail)"
        case .cancelled: "Download cancelled."
        }
    }

    /// Throws `error`, with FFmpeg's description, for a failed `status`.
    static func check(_ status: Int32, _ error: (String) -> RemuxError) throws {
        guard status < 0 else { return }
        // `av_err2str` is a macro, so Swift has to call the underlying function.
        var buffer = [CChar](repeating: 0, count: 256)
        let hasDescription = av_strerror(status, &buffer, buffer.count) == 0
        throw error(hasDescription ? String(cString: buffer) : "error \(status)")
    }
}
