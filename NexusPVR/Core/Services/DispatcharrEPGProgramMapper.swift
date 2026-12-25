//
//  DispatcharrEPGProgramMapper.swift
//  DispatcherPVR
//
//  Sorts Dispatcharr guide data by channel
//

import Foundation

nonisolated enum DispatcharrEPGProgramMapper {
    static func map(programs: [DispatcharrProgram], index: DispatcharrChannelIndex, sortByStart: Bool) -> [Int: [Program]] {
        var mapped = [Int: [Program]]()
        for program in programs {
            for channelId in index.channelIds(for: program) {
                guard let mappedProgram = program.toProgram(channelId: channelId) else { continue }
                mapped[channelId, default: []].append(mappedProgram)
            }
        }
        return sortByStart ? mapped.mapValues { $0.sorted { $0.start < $1.start } } : mapped
    }
}
