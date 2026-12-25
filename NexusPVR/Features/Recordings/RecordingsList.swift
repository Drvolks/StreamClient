//
//  RecordingsList.swift
//  PVR Client
//
//  The recordings of the current filter
//

import SwiftUI

struct RecordingsList: View {
    @ObservedObject var viewModel: RecordingsViewModel
    let recordings: [Recording]
    #if os(tvOS)
    @FocusState private var focusedID: Int?
    #endif

    var body: some View {
        MidnightList(refresh: viewModel.reload) {
            // Completed recordings keep newest-first date order; other
            // filters group by series.
            if viewModel.filter == .completed {
                rows(recordings)
            } else {
                ForEach(RecordingSection.grouped(recordings)) { section in
                    MidnightListSection(title: section.title, meta: meta(section)) {
                        rows(section.recordings, isInSeries: section.isSeries)
                    }
                }
            }
        }
        #if os(tvOS)
        .keepsFocus(on: recordings.map(\.id), $focusedID)
        #endif
    }

    private func rows(_ recordings: [Recording], isInSeries: Bool = false) -> some View {
        ForEach(recordings) { recording in
            RecordingListRow(viewModel: viewModel, recording: recording, isInSeries: isInSeries)
                #if os(tvOS)
                .focused($focusedID, equals: recording.id)
                #endif
        }
    }

    private func meta(_ section: RecordingSection) -> String {
        let count = section.recordings.count.counted("recording")
        #if os(macOS)
        return [count, section.totalBytes.fileSizeText].dotted ?? count
        #else
        return count
        #endif
    }
}
