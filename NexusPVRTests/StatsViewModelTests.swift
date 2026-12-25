//
//  StatsViewModelTests.swift
//  NexusPVRTests
//
//  Status page: active channels, M3U accounts and the source switcher (#116)
//

import Foundation
import Testing
@testable import NextPVR

@MainActor
struct StatsViewModelTests {
    private let server = FakeStreamStatusServer()
    private let appState = AppState()
    private let model = StatsViewModel()

    private func refresh() async {
        await model.refresh(client: server, appState: appState)
    }

    private func select(_ streamId: Int) async {
        await model.switchStream(
            channel: model.channels[0], to: ChannelStream(id: streamId, name: "Backup", m3uAccountId: nil),
            client: server, appState: appState
        )
    }

    @Test("A refresh lists the channels and the accounts in use, and feeds the badges")
    func refreshFillsPageAndBadges() async {
        await refresh()
        #expect(model.channels.map(\.displayName) == ["News"])
        #expect(model.accounts.map(\.name) == ["Provider"])
        #expect(model.activeCount == 1 && appState.activeStreamCount == 1)
        #expect(appState.hasM3UErrors)
        #expect(model.profileName(forId: 9) == "Provider Default")
        #expect(model.accountName(forId: 2) == "Provider" && model.accountName(forId: 5) == nil)
        #expect(!model.isLoading)
    }

    @Test("An error keeps what was on the page")
    func errorKeepsChannels() async {
        await refresh()
        server.error = PVRClientError.apiError("Down")
        await refresh()
        #expect(model.error == "Down")
        #expect(model.channels.count == 1 && model.accounts.count == 1)
    }

    @Test("Streams are asked for once, and again after a failure")
    func loadsStreamsOnce() async {
        await refresh()
        server.error = PVRClientError.apiError("Down")
        await model.loadStreams(for: model.channels[0], client: server)
        #expect(model.sources(of: model.channels[0]).streams == nil)
        server.error = nil
        await model.loadStreams(for: model.channels[0], client: server)
        await model.loadStreams(for: model.channels[0], client: server)
        #expect(model.sources(of: model.channels[0]).streams?.map(\.id) == [1, 2])
        #expect(server.streamRequests == 2)
    }

    @Test("The picked stream shows until the server reports it")
    func pickWinsUntilConfirmed() async {
        await refresh()
        await select(2)
        #expect(server.switches == [2])
        #expect(model.channels[0].streamId == 1 && model.activeStreamId(of: model.channels[0]) == 2)
        server.activeStreamId = 2
        await refresh()
        #expect(model.sources(of: model.channels[0]).pick == nil)
        #expect(model.activeStreamId(of: model.channels[0]) == 2)
    }

    @Test("A failed switch says so and keeps the server's stream")
    func failedSwitch() async {
        await refresh()
        server.error = PVRClientError.apiError("Refused")
        await select(2)
        #expect(model.switchError == "Could not switch to Backup: Refused")
        #expect(model.activeStreamId(of: model.channels[0]) == 1)
        #expect(!model.sources(of: model.channels[0]).isSwitching)
    }

    @Test("A pick the server never confirms is dropped after 20 seconds")
    func pickExpires() {
        var sources = ChannelSources()
        let now = Date()
        sources.pick(2, now: now)
        sources.settle(serverStreamId: 1, now: now.addingTimeInterval(19))
        #expect(sources.pick?.streamId == 2)
        sources.settle(serverStreamId: 1, now: now.addingTimeInterval(21))
        #expect(sources.pick == nil)
    }

    @Test("A channel's figures skip what the server doesn't report")
    func figures() throws {
        let json = #"{"state":"active","video_codec":"h264","audio_codec":"ac3","audio_channels":"5.1","source_fps":59.94,"uptime":3852,"total_bytes":1610612736}"#
        let channel = try JSONDecoder().decode(ProxyChannelStatus.self, from: Data(json.utf8))
        #expect(channel.figures.map(\.label) == ["Codecs", "FPS", "Uptime", "Total data"])
        #expect(channel.figures.map(\.value) == ["H264 / AC3 5.1", "60", "1h 4m 12s", "1.50 GB"])
        #expect(ProxyChannelStatus.dataText(1_572_864) == "1.50 MB")
        #expect(channel.displayName == "Unknown")
    }

    @Test("The profile label resolves the id and leaves \"Default\" out")
    func profileLabel() throws {
        func channel(_ json: String) throws -> ProxyChannelStatus {
            try JSONDecoder().decode(ProxyChannelStatus.self, from: Data(json.utf8))
        }
        let byId = try channel(#"{"state":"active","m3u_profile_id":9}"#)
        #expect(byId.profileLabel { $0 == 9 ? "Provider Default" : nil } == "Provider")
        #expect(byId.profileLabel { _ in nil } == nil)
        let byName = try channel(#"{"state":"active","m3u_profile_id":9,"m3u_profile_name":"Default"}"#)
        #expect(byName.profileLabel { _ in "Other" } == nil)
    }
}
