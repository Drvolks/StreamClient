//
//  DispatcharrEPGGridResponse.swift
//  DispatcherPVR
//
//  Answer of the EPG grid endpoint
//

import Foundation

/// `data` is required: an answer without it isn't a grid, whatever its status.
nonisolated struct DispatcharrEPGGridResponse: Decodable, Sendable {
    let data: [DispatcharrProgram]
}
