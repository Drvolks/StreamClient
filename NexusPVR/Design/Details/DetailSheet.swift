//
//  DetailSheet.swift
//  PVR Client
//
//  The frame of a program's or recording's details: a popover next to the tap
//  or click (see `programDetailPopover`), a centred panel on tvOS
//

import SwiftUI

struct DetailSheet<Content: View, Actions: View>: View {
    @ViewBuilder let content: Content
    @ViewBuilder let actions: Actions

    @State private var error: String?
    #if !os(tvOS)
    @Environment(\.dismiss) private var dismiss
    @State private var contentHeight: CGFloat = 320
    #endif

    var body: some View {
        sheet
            .environment(\.detailError, $error)
            .errorAlert($error)
            .streamPreparingOverlay()
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: Theme.spacingMD) {
            content
            VStack(spacing: Theme.spacingMD) { actions }
                #if !os(tvOS)
                .padding(.top, Theme.spacingMD)
                #endif
        }
    }

    #if os(tvOS)
    private var sheet: some View {
        TVDetailPanel {
            ScrollView {
                details.padding(Theme.spacingLG)
            }
        }
    }
    #else
    /// As wide as fits and as tall as its content, up to most of the screen.
    /// Done stays pinned above the scrolling content, so it is still there
    /// when the system gives the popover less height than it asked for.
    private var sheet: some View {
        #if os(iOS)
        let screen = UIScreen.main.bounds.size
        let width = min(screen.width - 24, 440)
        let maxHeight = screen.height * 0.72
        #else
        let width: CGFloat = 460
        let maxHeight: CGFloat = 640
        #endif
        let headerHeight: CGFloat = 52
        let height = min(headerHeight + contentHeight, maxHeight)

        return VStack(spacing: 0) {
            Button("Done") { dismiss() }
                .buttonStyle(MidnightOutlineButtonStyle())
                .keyboardShortcut(.cancelAction)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.horizontal, Theme.spacingMD)
                .frame(height: headerHeight)

            ScrollView {
                details
                    .padding()
                    .padding(.bottom, Theme.spacingLG)
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { contentHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .frame(width: width)
        #if os(iOS)
        // An ideal height, not a fixed one: the popover asks for this much,
        // and the content scrolls if it gets less.
        .frame(idealHeight: height, maxHeight: height)
        #else
        // A macOS popover only follows a fixed height once the content has
        // been measured.
        .frame(height: height)
        #endif
        .midnightPopoverContentGround()
    }
    #endif
}

extension EnvironmentValues {
    /// Where the actions of a `DetailSheet` say what went wrong.
    @Entry var detailError: Binding<String?> = .constant(nil)
}
