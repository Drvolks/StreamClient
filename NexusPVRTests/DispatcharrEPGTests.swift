//
//  DispatcharrEPGTests.swift
//  NexusPVRTests
//
//  Programs read from Dispatcharr's guide, and the channels they air on
//

import Foundation
import Testing
@testable import NextPVR

struct DispatcharrEPGTests {
    private func decode(_ json: String) throws -> [DispatcharrProgram] {
        try JSONDecoder().decode([DispatcharrProgram].self, from: Data(json.utf8))
    }

    /// The names of the programs mapped to each channel.
    private func map(_ json: String, _ index: DispatcharrChannelIndex) throws -> [Int: [String]] {
        let mapped = DispatcharrEPGProgramMapper.map(programs: try decode(json), index: index, sortByStart: true)
        #expect(mapped.allSatisfy { id, programs in programs.allSatisfy { $0.channelId == id } })
        return mapped.mapValues { $0.map(\.name) }
    }

    private let times = #""start_time":"2026-01-01T00:00:00Z","end_time":"2026-01-01T01:00:00Z""#

    @Test("epg_data_id comes as a number or a text")
    func epgDataId() throws {
        let programs = try decode(#"[{"id":1,"title":"A",\#(times),"epg_data_id":42},{"id":2,"title":"B",\#(times),"epg_data_id":"43"}]"#)
        #expect(programs.map(\.epgDataId) == [42, 43])
    }

    @Test("A program airs on every channel sharing its EPG source or tvg_id")
    func sharedSources() throws {
        #expect(try map(
            #"[{"id":10,"title":"Live Event",\#(times),"epg_data_id":9001}]"#,
            DispatcharrChannelIndex(channelIdsByEPGDataId: [9001: [101, 102]])
        ) == [101: ["Live Event"], 102: ["Live Event"]])
        #expect(try map(
            #"[{"id":11,"title":"Shared",\#(times),"tvg_id":"dummy-live"}]"#,
            DispatcharrChannelIndex(channelIdsByTvgId: ["dummy-live": [201, 202]])
        ) == [201: ["Shared"], 202: ["Shared"]])
    }

    @Test("Its EPG source wins over a colliding tvg_id")
    func epgDataIdFirst() throws {
        #expect(try map(
            #"[{"id":12,"title":"Dummy",\#(times),"tvg_id":"shared","epg_data_id":77}]"#,
            DispatcharrChannelIndex(channelIdsByTvgId: ["shared": [301]], channelIdsByEPGDataId: [77: [302, 303]])
        ) == [302: ["Dummy"], 303: ["Dummy"]])
    }

    @Test("Placeholder programs have a text id, and their channel's UUID as tvg_id")
    func placeholders() throws {
        let uuid = "5214c69b-97e4-4b79-ade1-18b8a5d4923e"
        #expect(try map(
            #"[{"id":"dummy-custom-596-17","title":" Velenje – Rogaska Slatina  - {date} {starttime24}",\#(times),"tvg_id":"\#(uuid)"}]"#,
            DispatcharrChannelIndex(channelIdsByTvgId: [uuid: [596]])
        ) == [596: [" Velenje – Rogaska Slatina  - {date} {starttime24}"]])
    }

    // MARK: - Server new / live flags

    private let gridFields = #""id":"1534700","title":"World Snooker Tour","start_time":"2099-12-01T13:00:00Z","end_time":"2099-12-01T16:30:00Z""#

    @Test("is_new / is_live from the Dispatcharr API give badges without title markers")
    func dispatcharrFlags() throws {
        let rows = try decode("""
        [{\(gridFields),"is_new":true,"is_live":true},
         {\(gridFields),"is_new":true,"is_live":false},
         {\(gridFields),"is_new":false,"is_live":true}]
        """)
        let programs = rows.compactMap { $0.toProgram(channelId: 1) }
        #expect(programs.map(\.shouldShowNewBadge) == [true, true, false])
        #expect(programs.map(\.shouldShowLiveBadge) == [true, false, true])
        #expect(programs.allSatisfy { $0.cleanName == "World Snooker Tour" })
    }

    @Test("Missing, null or odd flags mean no badge and never fail the row")
    func dispatcharrFlagsAbsent() throws {
        let rows = try decode("""
        [{\(gridFields)}, {\(gridFields),"is_new":null,"is_live":null}, {\(gridFields),"is_new":"x","is_live":1}]
        """)
        #expect(rows.count == 3)
        #expect(rows.allSatisfy { !$0.isNew && !$0.isLive })
    }

    @Test("A title marker still counts when the server flag is false")
    func titleMarkerWithoutFlag() throws {
        let rows = try decode("""
        [{"id":1,"title":"Match ᴺᵉʷ ᴸᶦᵛᵉ","start_time":"2099-12-01T13:00:00Z","end_time":"2099-12-01T16:30:00Z","is_new":false,"is_live":false}]
        """)
        let program = try #require(rows.first?.toProgram(channelId: 1))
        #expect(program.shouldShowNewBadge && program.shouldShowLiveBadge)
        #expect(program.cleanName == "Match")
    }

    @Test("The XMLTV fallback reads <new/> and <live/>, and resets them per programme")
    func xmltvFlags() {
        let xml = """
        <tv>
        <programme start="20991201130000 +0000" stop="20991201140000 +0000" channel="1"><title>Match</title><new /><live /></programme>
        <programme start="20991201140000 +0000" stop="20991201150000 +0000" channel="1"><title>Rerun</title></programme>
        </tv>
        """
        let delegate = XMLTVParserDelegate(channelNumberToId: ["1": 7])
        let parser = XMLParser(data: Data(xml.utf8))
        parser.delegate = delegate
        #expect(parser.parse())
        let programs = delegate.programs[7] ?? []
        #expect(programs.map(\.name) == ["Match", "Rerun"])
        #expect(programs.map(\.isNew) == [true, false])
        #expect(programs.map(\.isLiveBroadcast) == [true, false])
    }
}
