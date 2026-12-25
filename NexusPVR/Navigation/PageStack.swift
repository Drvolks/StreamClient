//
//  PageStack.swift
//  PVR Client
//
//  A page's own navigation stack; on macOS the window has the only one
//

import SwiftUI

struct PageStack<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        #if os(macOS)
        content
        #else
        NavigationStack { content }
        #endif
    }
}
