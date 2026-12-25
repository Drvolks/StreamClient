//
//  BackgroundWork.swift
//  nextpvr-apple-client
//
//  Work that must finish even when the app is in the background.
//

#if canImport(UIKit)
import UIKit
#endif

@MainActor
enum BackgroundWork {
    /// Runs `work`, asking the system not to suspend the app before it is done.
    ///
    /// Closing a picture-in-picture window from the Home Screen ends the
    /// playback that kept the app running, so without this the position and the
    /// release of the stream might only reach the server at the next launch.
    static func run(_ name: String, _ work: @escaping @MainActor () async -> Void) {
        let finish = begin(name)
        Task {
            await work()
            finish()
        }
    }

    /// Asks the system not to suspend the app until the result is called.
    static func begin(_ name: String) -> @MainActor () -> Void {
        #if canImport(UIKit)
        var identifier = UIBackgroundTaskIdentifier.invalid
        func end() {
            guard identifier != .invalid else { return }
            UIApplication.shared.endBackgroundTask(identifier)
            identifier = .invalid
        }
        identifier = UIApplication.shared.beginBackgroundTask(withName: name) { end() }
        return end
        #else
        return {}
        #endif
    }
}
