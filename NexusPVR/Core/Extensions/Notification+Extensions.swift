//
//  Notification+Extensions.swift
//  nextpvr-apple-client
//
//  Notification names for app events
//

import Foundation

nonisolated extension Notification.Name {
    static let preferencesDidSync = Notification.Name("preferencesDidSync")
    static let recordingsDidChange = Notification.Name("recordingsDidChange")
    /// Posted by the player when a downloaded file's playback position moves.
    /// `DownloadManager` listens and writes it to the item's sidecar — the
    /// player has no business knowing where downloads are stored, and the
    /// server has no record of a local file's position.
    /// userInfo: `downloadId: UUID`, `position: Double` (seconds).
    static let downloadPositionDidChange = Notification.Name("downloadPositionDidChange")
    /// Posted after a VOD movie's or episode's local playback position was
    /// saved, so open On Demand pages refresh their watch state (#17).
    static let vodProgressDidChange = Notification.Name("vodProgressDidChange")
    /// Posted when a recording or VOD position was saved on this device (not
    /// merged in from elsewhere), so `DispatcharrPositionSync` sends it to the
    /// server (#199).
    static let playbackPositionSaved = Notification.Name("playbackPositionSaved")
    /// Posted by the client right before it stops a live stream on the server
    /// to open another, while a picture-in-picture window may still be playing
    /// it. object: the `URL` the stream was opened at.
    static let liveStreamWillStop = Notification.Name("liveStreamWillStop")
}
