//
//  StreamStatusProviding.swift
//  PVR Client
//
//  What the Status page asks the server
//

import Foundation

@MainActor
protocol StreamStatusProviding {
    func getProxyStatus() async throws -> ProxyStatusResponse
    func getM3UAccounts() async throws -> [M3UAccount]
    func channelId(forUUID uuid: String) async -> Int?
    func getChannelStreams(channelId: Int) async throws -> [ChannelStream]
    func switchStream(channelUUID: String, streamId: Int) async throws
}

extension DispatcherClient: StreamStatusProviding {}
