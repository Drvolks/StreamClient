//
//  NetworkRetryPolicyTests.swift
//  NexusPVRTests
//
//  Which failed requests are worth sending again
//

import Foundation
import Testing
@testable import NextPVR

@MainActor
struct NetworkRetryPolicyTests {
    @Test("Lost connections are retried, even wrapped in another error; the rest isn't")
    func transientErrors() {
        func isTransient(_ error: Error) -> Bool { NetworkRetryPolicy.isTransient(error) { _ in } }
        #expect(isTransient(URLError(.timedOut)))
        #expect(!isTransient(URLError(.cancelled)))
        #expect(isTransient(NSError(domain: NSPOSIXErrorDomain, code: Int(POSIXErrorCode.ECONNRESET.rawValue))))
        #expect(!isTransient(NSError(domain: NSPOSIXErrorDomain, code: Int(POSIXErrorCode.ENOENT.rawValue))))
        let wrapped = NSError(domain: "Other", code: 1, userInfo: [NSUnderlyingErrorKey: URLError(.networkConnectionLost)])
        #expect(isTransient(wrapped))
        #expect(!isTransient(NSError(domain: "Other", code: 1)))
    }

    @Test("Each attempt waits longer, up to a limit")
    func delays() {
        let delays = (1...8).map(NetworkRetryPolicy.delay)
        #expect(delays == delays.sorted())
        #expect(delays[0] == .seconds(0.65))
        #expect(delays[7] < .seconds(8))
    }

    @Test("The log says what failed, and whether it is tried again")
    func description() {
        let error = NSError(domain: "Other", code: 4, userInfo: [NSLocalizedDescriptionKey: "Broken"])
        #expect(NetworkRetryPolicy.describe(error, attempt: 2, willRetry: false) == "Other(4) Broken")
        #expect(NetworkRetryPolicy.describe(error, attempt: 2, willRetry: true) == "Other(4) Broken (retrying 2/5)")
        #expect(NetworkRetryPolicy.describe(URLError(.timedOut), attempt: 1, willRetry: false).hasPrefix("URLError(-1001"))
    }
}
