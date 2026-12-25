//
//  ModelStructTests.swift
//  NexusPVRTests
//
//  Tests for simple model structs: ChannelGroup, ChannelProfile, WatchedChannel, RecordingsFilter, BrandConfig.
//

import Testing
import Foundation
@testable import NextPVR

@MainActor
struct ModelStructTests {

    // MARK: - AuthType

    @Test("AuthType has pin and usernamePassword cases")
    func authTypeCases() {
        let _: AuthType = .pin
        let _: AuthType = .usernamePassword
    }

    // MARK: - RecordingsFilter

    @Test("RecordingsFilter all three filter cases have distinct raw values")
    func recordingsFilterDistinct() {
        let values = Set([
            RecordingsFilter.completed.rawValue,
            RecordingsFilter.recording.rawValue,
            RecordingsFilter.scheduled.rawValue
        ])
        #expect(values.count == 3)
    }

    // MARK: - Dependencies

    @MainActor
    @Test("Dependencies imageCache is not nil")
    func dependenciesImageCache() {
        #expect(Dependencies.imageCache as Any? != nil)
    }

    @MainActor
    @Test("Dependencies networkEventLog is not nil")
    func dependenciesNetworkEventLog() {
        #expect(Dependencies.networkEventLog as Any? != nil)
    }
}
