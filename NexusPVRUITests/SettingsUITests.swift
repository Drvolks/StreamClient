//
//  SettingsUITests.swift
//  NexusPVRUITests
//
//  Settings that change what the app shows
//

import XCTest

#if !os(macOS)
final class SettingsUITests: DemoAppTestCase {
    func testSettingsCanUnlinkServer() {
        launch()
        openSettings("server")
        #if os(tvOS)
        activate(expect(row("settings-server-row"), "Settings should show the server"))
        activate(expect(app.buttons["Unlink Server"].firstMatch, "The server should offer to unlink"))
        #else
        activate(expect(row("unlink-server-button"), "Settings should offer to unlink the server"))
        activate(expect(row("confirm-unlink-button"), "Unlinking should ask for confirmation"))
        #endif
        let setUp = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Configure Server'")).firstMatch
        expect(setUp, "The app should be back on the start screen")
    }
}
#endif
