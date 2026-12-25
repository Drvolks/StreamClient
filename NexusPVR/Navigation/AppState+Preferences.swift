//
//  AppState+Preferences.swift
//  PVR Client
//
//  Settings mirrored in the app state, so that a change shows at once
//

import Foundation

extension AppState {
    /// Takes over preferences changed in Settings or on another device.
    func adopt(_ preferences: UserPreferences) {
        set(\.theme, preferences.theme)
        set(\.hideRecordings, preferences.hideRecordings)
        set(\.topicKeywords, preferences.keywords)
        #if os(tvOS)
        set(\.uiFontSize, preferences.uiFontSize)
        set(\.channelsPerRow, ChannelGridLayout.columns(preferences.channelsPerRow))
        #endif
    }

    /// Assigning an unchanged value would still re-render every view that
    /// observes the app's state.
    func set<Value: Equatable>(_ path: ReferenceWritableKeyPath<AppState, Value>, _ value: Value) {
        if self[keyPath: path] != value { self[keyPath: path] = value }
    }
}
