//
//  Recording+Display.swift
//  PVR Client
//
//  What the lists show about a recording
//

import Foundation

extension Recording {
    /// Whether play picks up where it was left, rather than starting over.
    var isResumable: Bool { hasResumePosition && !isWatched }

    /// Inside a series, lead with the episode title: the recording's own name
    /// is just the series name again.
    func displayTitle(inSeries: Bool) -> String {
        (inSeries ? episodeTitle : nil) ?? cleanName
    }

    /// The first thing worth reading about it that isn't already its title.
    func displayDescription(inSeries: Bool) -> String? {
        let showsEpisodeTitle = inSeries && episodeTitle != nil
        return (showsEpisodeTitle ? nil : subtitle?.nonBlank) ?? desc?.nonBlank
    }

    /// When and where it aired.
    var airingText: String? {
        [startDate?.airTimeText, channel].dotted
    }

    /// The button that removes it.
    var deleteTitle: String { recordingStatus.isScheduled ? "Cancel Recording" : "Delete" }

    var lengthText: String? { durationMinutes.map { "\($0) min" } }

    /// How much of a recording in progress is done at `date`, from 0 to 1.
    func recordedFraction(at date: Date) -> Double? {
        guard let start = recordingStartTime, let total = totalRecordingDuration, total > 0 else { return nil }
        return min(max((date.timeIntervalSince1970 - Double(start)) / Double(total), 0), 1)
    }
}
