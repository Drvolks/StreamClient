//
//  FakeNetworkPath.swift
//  NexusPVRTests
//
//  A network whose cost and Wi-Fi name a test chooses
//

import Foundation
import Testing
@testable import NextPVR

final class FakeNetworkPath: NetworkPathReporting, @unchecked Sendable {
    private let lock = NSLock()
    private var reduced = false
    private var expensive = false
    private var ssid: String?
    var prefersReducedData: Bool {
        get { lock.withLock { reduced } }
        set { lock.withLock { reduced = newValue } }
    }
    var isExpensive: Bool {
        get { lock.withLock { expensive } }
        set { lock.withLock { expensive = newValue } }
    }
    var currentWiFiSSID: String? {
        get { lock.withLock { ssid } }
        set { lock.withLock { ssid = newValue } }
    }
}
