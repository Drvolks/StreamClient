//
//  EnvironmentValues+Sidebar.swift
//  nextpvr-apple-client
//
//  Reaching the sidebar from any page
//

import SwiftUI

extension EnvironmentValues {
    #if os(tvOS)
    /// Moves focus from the page to the sidebar.
    @Entry var requestSidebarFocus: @MainActor () -> Void = {}
    #elseif os(iOS)
    @Entry var openSidebar: @MainActor () -> Void = {}
    #endif
}
