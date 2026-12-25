//
//  DispatcharrRecording.swift
//  DispatcherPVR
//
//  Dispatcharr recording API model
//

import Foundation

nonisolated struct DispatcharrRecording: Decodable {
    let id: Int
    let startTime: String
    let endTime: String
    let channel: Int
    let taskId: String?
    let customProperties: DispatcharrCustomProperties?

    enum CodingKeys: String, CodingKey {
        case id
        case startTime = "start_time"
        case endTime = "end_time"
        case channel
        case taskId = "task_id"
        case customProperties = "custom_properties"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.lenientID(forKey: .id).id
        startTime = try container.decode(String.self, forKey: .startTime)
        endTime = try container.decode(String.self, forKey: .endTime)
        taskId = try container.decodeIfPresent(String.self, forKey: .taskId)
        customProperties = try container.decodeIfPresent(DispatcharrCustomProperties.self, forKey: .customProperties)
        channel = container.lenientInt(forKey: .channel) ?? 0
    }

    /// `positions` holds the resume positions — Dispatcharr has none of its
    /// own. Pass one store when converting a list, so it is loaded once.
    func toRecording(positions: RecordingPositionStore = .load()) -> Recording {
        let startDate = EPGDate.iso8601(startTime) ?? Date()
        let endDate = EPGDate.iso8601(endTime) ?? Date()
        let duration = Int(endDate.timeIntervalSince(startDate))
        let now = Date()
        let status: String
        if endDate < now {
            status = "ready"
        } else if startDate <= now && endDate > now {
            status = "recording"
        } else {
            status = "pending"
        }

        let program = customProperties?.program
        return Recording(
            id: id,
            name: program?.title ?? "Recording",
            subtitle: program?.subTitle,
            desc: program?.description,
            startTime: Int(startDate.timeIntervalSince1970),
            duration: duration,
            channel: nil,
            channelId: channel,
            status: status,
            file: customProperties?.fileURL?.nonBlank,
            recurring: 0,
            recurringParent: nil,
            epgEventId: program?.id,
            size: nil,
            quality: nil,
            genres: nil,
            playbackPosition: positions.resumePosition(for: id),
            season: customProperties?.season,
            episode: customProperties?.episode,
            seriesBannerURL: customProperties?.seriesBannerURL ?? program?.bannerURL
        )
    }
}
