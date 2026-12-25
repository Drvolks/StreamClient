//
//  GuideSearchField.swift
//  nextpvr-apple-client
//
//  The search field over the guide
//

import SwiftUI

#if !os(tvOS)
struct GuideSearchField: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var search: GuideSearchViewModel
    @FocusState.Binding var isFocused: Bool

    #if os(iOS)
    // Brighter than the default prompt, which fades into the glass.
    private let prompt = Text("Search...").foregroundStyle(Theme.textSecondary)
    private let font = Font.archivo(14, .semibold)
    private let iconColor = Theme.textSecondary
    #else
    private let prompt = Text("Search programs")
    private let font = Font.archivo(12.5)
    private let iconColor = Theme.textTertiary
    #endif

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13))
                .foregroundStyle(iconColor)

            TextField("Search", text: $search.text, prompt: prompt)
                .font(font)
                .textFieldStyle(.plain)
                .accessibilityIdentifier("global-search-field")
                .focused($isFocused)
                .submitLabel(.search)
                .onSubmit {
                    if search.submit(in: appState) { isFocused = false }
                }

            if !search.text.isEmpty {
                Button {
                    search.clear(in: appState)
                    isFocused = false
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.textTertiary)
                }
                #if os(macOS)
                .buttonStyle(.plain)
                #endif
            }
        }
        #if os(iOS)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .midnightFloatingGlass(in: Capsule(), interactive: true)
        #else
        .padding(.horizontal, 10)
        .frame(height: MacGuideHeaderMetrics.searchHeight)
        // Closure form: a plain colour background would bleed up into the
        // title bar's safe area.
        .background { MidnightControlShape().fill(MidnightPalette.inputBg) }
        .overlay { MidnightControlShape().strokeBorder(MidnightPalette.line, lineWidth: 1) }
        #endif
    }
}
#endif
