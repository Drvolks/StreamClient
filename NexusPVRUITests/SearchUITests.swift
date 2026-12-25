//
//  SearchUITests.swift
//  NexusPVRUITests
//
//  Finding a program
//

import XCTest

#if !os(macOS)
final class SearchUITests: DemoAppTestCase {
    func testSearchFindsProgramsAndShowsDetails() {
        let program = "Extreme Ironing World Cup"
        #if os(tvOS)
        launch("--demo-tab", "Search")
        XCUIRemote.shared.press(.right)
        pause(1)
        let field = expect(row("search-view-field"), "Expected the search field")
        #else
        launch()
        let field = expect(row("global-search-field"), "The guide should have a search field")
        #endif
        activate(field)
        field.typeText(program + "\n")
        let result = expect(rows("search-result-", containing: program).firstMatch, "Expected a result for '\(program)'")
        #if os(tvOS)
        // Selecting a program to come records it: its details are in the menu.
        focus(result)
        XCUIRemote.shared.press(.select, forDuration: 1.5)
        let details = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Details'")).firstMatch
        expect(details, "The menu of a result should offer its details")
        XCUIRemote.shared.press(.select)
        let name = row("program-detail-name")
        #else
        activate(result)
        let name = row("program-detail-name")
        // While the search field is active, a first tap only leaves it.
        if !name.waitForExistence(timeout: 3) { activate(result) }
        #endif
        expect(name, "A result should open its details")
        XCTAssertTrue(name.label.contains(program))
    }
}
#endif
