//
//  TVGuideGrid.swift
//  PVR Client
//
//  The tvOS guide: a window of a few hours that the remote moves through. It is
//  a single focusable view, which draws its own focus (see `GuideCursor`).
//

import SwiftUI

#if os(tvOS)
struct TVGuideGrid: View {
    @EnvironmentObject private var client: PVRClient
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var epgCache: EPGCache
    @Environment(\.requestSidebarFocus) private var requestSidebarFocus
    @ObservedObject var viewModel: GuideViewModel
    @Binding var cursor: GuideCursor
    @Binding var detail: ProgramDetail?
    let onRefresh: () -> Void

    @FocusState private var hasFocus: Bool
    @State private var isSearching = false
    @State private var requestsKeyboard = false
    @State private var openFilter: ChannelFilterKind?
    @State private var highlightedOption = 0

    private var options: [ChannelFilterOption] {
        openFilter.map(epgCache.filterOptions) ?? []
    }

    var body: some View {
        GeometryReader { geometry in
            let channels = viewModel.channels
            let scale = GuideTimeScale(
                start: cursor.windowStart, hours: GuideCursor.windowHours,
                hourWidth: (geometry.size.width - Theme.channelColumnWidth) / GuideCursor.windowHours
            )
            let drawerHeight = openFilter == nil ? 0 : min(320, max(170, 60 + CGFloat(options.count) * 52))
            let gridHeight = geometry.size.height - TVGuideHeader.height - drawerHeight - GuideTimeRuler.height
            let visibleRows = Int(gridHeight / Theme.cellHeight)

            VStack(spacing: 0) {
                TVGuideHeader(
                    viewModel: viewModel,
                    focusedItem: hasFocus && cursor.isInHeader ? cursor.headerItem : nil,
                    isSearching: isSearching,
                    requestsKeyboard: $requestsKeyboard
                ) { isEditing in
                    isSearching = isEditing
                    if !isEditing {
                        takeFocus()
                        cursor.moveToFirstChannel()
                    }
                }
                if let openFilter {
                    TVFilterDrawer(kind: openFilter) {
                        ForEach(Array(options.enumerated()), id: \.element.id) { index, option in
                            TVFilterDrawerRow(title: option.name, isFocused: index == highlightedOption)
                        }
                    }
                    .frame(height: drawerHeight)
                }
                GuideTimeRuler(scale: scale)
                rows(channels, scale: scale, visibleRows: visibleRows)
            }
            .contentShape(Rectangle())
            .focusable(true)
            .onChange(of: cursor.row) {
                cursor.keepInView(visibleRows: visibleRows, rowCount: channels.count)
            }
            .focused($hasFocus)
            .onTapGesture(perform: select)
            .onPlayPauseCommand(perform: select)
            .onMoveCommand(perform: move)
        }
        .onChange(of: viewModel.selectedDate) { previous, day in
            cursor.show(day, insteadOf: previous)
            endSearch()
            openFilter = nil
        }
    }

    /// Only the rows on screen are built, and a few around them.
    private func rows(_ channels: [Channel], scale: GuideTimeScale, visibleRows: Int) -> some View {
        let built = max(0, cursor.topRow - 3)..<min(channels.count, cursor.topRow + visibleRows + 3)
        return ZStack(alignment: .top) {
            ForEach(built.isEmpty ? [] : Array(built), id: \.self) { index in
                TVGuideRow(
                    viewModel: viewModel,
                    channel: channels[index],
                    programs: cursor.visible(viewModel.programs(for: channels[index])),
                    scale: scale,
                    focusedColumn: hasFocus && index == cursor.row ? cursor.column : nil
                )
                .id(channels[index].id)
                .offset(y: CGFloat(index - cursor.topRow) * Theme.cellHeight)
            }
        }
        .animation(.easeInOut(duration: 0.15), value: cursor.topRow)
        .frame(maxHeight: .infinity, alignment: .top)
        .clipped()
        .overlay(alignment: .topLeading) {
            GuideNowLine(scale: scale).padding(.leading, Theme.channelColumnWidth)
        }
    }

    // MARK: - Remote

    private func move(_ direction: MoveCommandDirection) {
        if openFilter != nil { return moveInDrawer(direction) }
        if isSearching {
            endSearch()
            if direction == .down { return cursor.moveToFirstChannel() }
        }
        let channels = viewModel.channels
        func programs(_ row: Int) -> [Program] {
            channels.indices.contains(row) ? viewModel.programs(for: channels[row]) : []
        }
        let headerItems = GuideHeaderItem.all(filters: epgCache.filterKinds)
        switch direction {
        case .up:
            if !cursor.moveUp(programs: programs) { requestSidebarFocus() }
        case .down:
            cursor.moveDown(rowCount: channels.count, programs: programs)
        case .left where cursor.isInHeader:
            cursor.moveInHeader(by: -1, items: headerItems)
        case .right where cursor.isInHeader:
            cursor.moveInHeader(by: 1, items: headerItems)
        case .left:
            let moved = cursor.moveLeft(programs: programs(cursor.row), browsesPast: viewModel.allowsPastDates)
            if !moved { requestSidebarFocus() }
        case .right:
            cursor.moveRight(programs: programs(cursor.row))
        @unknown default:
            break
        }
    }

    private func moveInDrawer(_ direction: MoveCommandDirection) {
        switch direction {
        case .up: highlightedOption = max(0, highlightedOption - 1)
        case .down: highlightedOption = min(options.count - 1, highlightedOption + 1)
        default: openFilter = nil
        }
    }

    private func select() {
        if let openFilter {
            viewModel.selectChannelFilter(openFilter, options[highlightedOption].value)
            cursor.moveToFirstChannel()
            self.openFilter = nil
        } else if isSearching {
            endSearch()
            cursor.moveToFirstChannel()
        } else if cursor.isInHeader {
            select(cursor.headerItem)
        } else {
            selectProgram()
        }
    }

    private func select(_ item: GuideHeaderItem) {
        switch item {
        case .previousDay:
            if viewModel.canGoToPreviousDay { viewModel.navigate(using: client, viewModel.previousDay) }
        case .nextDay:
            viewModel.navigate(using: client, viewModel.nextDay)
        case .search:
            hasFocus = false
            requestsKeyboard = true
        case .filter(let kind):
            openFilter = kind
            let current = viewModel.channelFilter(kind)
            highlightedOption = epgCache.filterOptions(kind).firstIndex { $0.value == current } ?? 0
        case .refresh:
            if !epgCache.isRefreshing { onRefresh() }
        }
    }

    private func selectProgram() {
        let channels = viewModel.channels
        guard channels.indices.contains(cursor.row) else { return }
        let channel = channels[cursor.row]
        let programs = cursor.visible(viewModel.programs(for: channel))
        if programs.indices.contains(cursor.column) {
            detail = viewModel.detail(of: programs[cursor.column], on: channel)
        } else {
            // Nothing listed: play the channel.
            viewModel.playLive(channel, in: appState, using: client)
        }
    }

    private func endSearch() {
        requestsKeyboard = false
        isSearching = false
        takeFocus()
    }

    private func takeFocus() {
        DispatchQueue.main.async { hasFocus = true }
    }
}
#endif
