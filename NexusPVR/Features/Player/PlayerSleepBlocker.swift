//
//  PlayerSleepBlocker.swift
//  nextpvr-apple-client
//
//  Keeps the screen on, and a Mac awake, while the player needs it
//

#if os(macOS)
import IOKit.pwr_mgt
#else
import UIKit
#endif

@MainActor
final class PlayerSleepBlocker {
    #if os(macOS)
    private var assertionID: IOPMAssertionID = 0
    private var held: PlayerPowerAssertion = .none

    /// Takes whatever assertion the current playback state calls for, swapping the
    /// held one when the requirement changes. Idempotent, so it's safe to call from
    /// every state change.
    func update(isLiveStream: Bool, isPlaying: Bool) {
        let required = PlayerPowerAssertion.required(isLiveStream: isLiveStream, isPlaying: isPlaying)
        guard required != held else { return }
        release()
        guard let type = required.ioKitType else { return }

        let reason = required == .noIdleSleep ? "StreamClient paused live stream" : "StreamClient video playback"
        let result = IOPMAssertionCreateWithName(
            type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), reason as CFString, &assertionID
        )
        guard result == kIOReturnSuccess else {
            print("[Player] Failed to take \(type) assertion: \(result)")
            return
        }
        held = required
    }

    func release() {
        if held != .none { IOPMAssertionRelease(assertionID) }
        held = .none
    }
    #else
    func update(isLiveStream: Bool, isPlaying: Bool) {
        UIApplication.shared.isIdleTimerDisabled = true
    }

    func release() {
        UIApplication.shared.isIdleTimerDisabled = false
    }
    #endif
}
