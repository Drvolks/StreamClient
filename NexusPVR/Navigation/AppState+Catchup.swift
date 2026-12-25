//
//  AppState+Catchup.swift
//  PVR Client
//
//  Plays a program from its channel's archive (#119)
//

import Foundation

extension AppState {
    /// `fromBeginning` only matters when the program is already playing in
    /// picture in picture, where it goes on otherwise.
    func playCatchup(
        _ program: Program, on channel: Channel, fromBeginning: Bool, guideReturnTime: Date? = nil,
        using client: some PVRClientProtocol
    ) async throws {
        guard let channelUuid = client.channelUUID(forChannelId: channel.id) else { throw PVRClientError.catchupUnavailable }
        let session = try await preparingStream {
            try await client.startCatchupSession(channelUuid: channelUuid, start: program.startDate)
        }
        playStream(
            url: session.url,
            title: "\(channel.name) - \(program.name)",
            channelId: channel.id,
            channelName: channel.name,
            catchupSessionId: session.id,
            catchupProgram: CatchupProgramContext(
                channelUuid: channelUuid, programStart: program.startDate, programEnd: program.endDate
            ),
            catchupGuideReturnTime: guideReturnTime,
            fromBeginning: fromBeginning
        )
    }
}
