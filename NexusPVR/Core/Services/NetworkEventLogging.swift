//
//  NetworkEventLogging.swift
//  DispatcherPVR
//
//  Protocol for logging network events, so tests can use a double
//

import Foundation

protocol NetworkEventLogging: AnyObject, Sendable {
    nonisolated func log(_ event: NetworkEvent)
    /// Starts, adds to, or ends a playback session. Callable from any thread;
    /// updates are applied in the order they are sent.
    nonisolated func logPlayback(_ update: PlaybackSessionUpdate)
}

extension NetworkEventLogging {
    nonisolated func logPlayback(_ update: PlaybackSessionUpdate) {}
}
