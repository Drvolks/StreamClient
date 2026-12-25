//
//  DispatcharrRecordingRequest.swift
//  DispatcherPVR
//
//  Body of a request to schedule a recording
//

import Foundation

nonisolated struct DispatcharrRecordingRequest: Encodable {
    let startTime: String
    let endTime: String
    let channel: Int
    let customProperties: DispatcharrCustomProperties

    enum CodingKeys: String, CodingKey {
        case startTime = "start_time"
        case endTime = "end_time"
        case channel
        case customProperties = "custom_properties"
    }
}
