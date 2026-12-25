//
//  CalendarControls.swift
//  PVR Client
//
//  What the calendar's header, or its toolbar on iOS, shows and changes
//

import SwiftUI

#if !os(tvOS)
struct CalendarControls {
    let span: CalendarSpan
    let canGoBack: Bool
    let keywords: [String]
    @Binding var mode: CalendarMode
    /// Empty for every topic.
    @Binding var keyword: String
    @Binding var scheduledOnly: Bool
    /// By that many days or weeks.
    let move: (Int) -> Void
}
#endif
