//
//  VODSeasonPicker.swift
//  DispatcherPVR
//
//  The row of seasons on a series page; one is listed at a time (#17)
//

#if DISPATCHERPVR
import SwiftUI

struct VODSeasonPicker: View {
    let seasons: [VODSeason]
    @Binding var selection: Int?
    /// The On Demand page's focus: a season chip has neighbors to its left,
    /// so a left press only goes to the sidebar from the first one.
    let focus: FocusState<String?>.Binding

    #if os(tvOS)
    private let spacing: CGFloat = 16
    private let verticalPadding: CGFloat = 12
    #else
    private let spacing: CGFloat = 8
    private let verticalPadding: CGFloat = 2
    #endif

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: spacing) {
                ForEach(seasons) { season in
                    Button {
                        selection = season.number
                    } label: {
                        VODSeasonChip(title: season.title, isSelected: season.number == selection)
                    }
                    #if os(tvOS)
                    .buttonStyle(TVMidnightButtonStyle(focusScale: 1.04))
                    #else
                    .buttonStyle(.plain)
                    #endif
                    .accessibilityIdentifier("vod-season-\(season.number)")
                    .focused(focus, equals: "vod-focus-season-\(season.number)")
                }
            }
            .padding(.vertical, verticalPadding)
        }
        #if os(tvOS)
        .focusSection()
        #endif
        .accessibilityIdentifier("vod-season-picker")
    }
}
#endif
