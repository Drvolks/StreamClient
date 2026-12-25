//
//  Channel+Catchup.swift
//  PVR Client
//
//  Which programs a channel can play from its archive
//

import Foundation

nonisolated extension Channel {
    /// Whether a program that already aired is still in the archive (#119).
    func hasCatchup(of program: Program) -> Bool {
        CatchupAvailability.isAvailable(program: program, channelIsCatchup: isCatchup, catchupDays: catchupDays)
    }

    /// Whether the program on now can be restarted from its beginning (#143).
    func canStartOver(_ program: Program) -> Bool {
        CatchupAvailability.isAvailableFromStart(program: program, channelIsCatchup: isCatchup, catchupDays: catchupDays)
    }
}
