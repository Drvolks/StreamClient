//
//  PosterGrid.swift
//  PVR Client
//
//  The grid of PosterCards of a page
//

import SwiftUI

struct PosterGrid<Content: View>: View {
    @ViewBuilder let content: Content

    #if os(tvOS)
    private let columns = [GridItem(.adaptive(minimum: 240, maximum: 300), spacing: 36, alignment: .top)]
    private let spacing: CGFloat = 40
    private let insets = EdgeInsets(top: 24, leading: 24, bottom: 0, trailing: 24)
    #elseif os(macOS)
    private let columns = [GridItem(.adaptive(minimum: 170, maximum: 230), spacing: 16, alignment: .top)]
    private let spacing: CGFloat = 16
    private let insets = EdgeInsets(top: 18, leading: 20, bottom: 0, trailing: 20)
    #else
    private let columns = [GridItem(.adaptive(minimum: 150, maximum: 220), spacing: 14, alignment: .top)]
    private let spacing: CGFloat = 14
    private let insets = EdgeInsets(top: 16, leading: 16, bottom: 0, trailing: 16)
    #endif

    var body: some View {
        LazyVGrid(columns: columns, spacing: spacing) { content }
            .padding(insets)
    }
}
