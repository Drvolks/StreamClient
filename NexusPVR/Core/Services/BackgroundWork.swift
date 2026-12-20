//
//  BackgroundWork.swift
//  nextpvr-apple-client
//
//  Work that must finish even when the app is in the background.
//

#if os(iOS)
import UIKit

@MainActor
enum BackgroundWork {
    /// Runs `work`, asking iOS not to suspend the app before it is done.
    ///
    /// Closing a picture-in-picture window from the Home Screen ends the
    /// playback that kept the app running, so without this the position and the
    /// release of the stream might only reach the server at the next launch.
    static func run(_ name: String, _ work: @escaping @MainActor () async -> Void) {
        var identifier = UIBackgroundTaskIdentifier.invalid
        func end() {
            guard identifier != .invalid else { return }
            UIApplication.shared.endBackgroundTask(identifier)
            identifier = .invalid
        }
        identifier = UIApplication.shared.beginBackgroundTask(withName: name) { end() }
        Task {
            await work()
            end()
        }
    }
}
#endif
