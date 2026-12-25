//
//  DownloadItem+Display.swift
//  PVR Client
//
//  How a download reads in a list
//

import Foundation

extension DownloadItem {
    /// Same three states as a recording, read from the download's own
    /// playback position.
    var watchState: RecordingWatchState {
        if let resumeSeconds, let writtenSeconds, writtenSeconds > 0 {
            return .resume(progress: min(max(Double(resumeSeconds) / writtenSeconds, 0), 1))
        }
        return (playbackPosition ?? 0) > Self.minimumResumeSeconds ? .watched : .new
    }

    /// Where and when it aired — with the year only when it isn't this one,
    /// to leave a phone-width row to the channel's name.
    var airingText: String? {
        [channelName, programStart.map { start in
            let style = Date.FormatStyle().month(.abbreviated).day().hour().minute()
            let isThisYear = Calendar.current.isDate(start, equalTo: Date(), toGranularity: .year)
            return start.formatted(isThisYear ? style : style.year())
        }].dotted
    }

    var lengthText: String? { writtenSeconds.map { formatDuration(Int($0.rounded())) } }

    /// Its container, when it isn't the usual one.
    var formatText: String? { fileExtension == "mp4" ? nil : fileExtension.uppercased() }

    /// "42m downloaded · 1.2 GB".
    static func progressText(seconds: Double, bytes: Int64) -> String {
        ["\(formatDuration(Int(seconds.rounded()))) downloaded", bytes.fileSizeText].dotted ?? ""
    }
}
