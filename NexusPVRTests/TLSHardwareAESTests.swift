//
//  TLSHardwareAESTests.swift
//  NexusPVRTests
//
//  TLSHardwareAES must act before GnuTLS's own initializer: a new MPVKit, or
//  another way of linking it, could silently bring the software decryption
//  back (about 20 times slower).
//

#if arch(arm64)

import Foundation
import Testing
@testable import NextPVR

struct TLSHardwareAESTests {
    /// GnuTLS's headers do not build as a module: its functions are looked up
    /// in the host app.
    private func function<T>(_ name: String, as type: T.Type) throws -> T {
        unsafeBitCast(try #require(dlsym(UnsafeMutableRawPointer(bitPattern: -2), name)), to: type)  // RTLD_DEFAULT
    }

    private struct Datum { var data: UnsafeMutableRawPointer?; var size: UInt32 }  // gnutls_datum_t

    @Test("GnuTLS decrypts HTTPS streams with the CPU's AES instructions")
    func gnuTLSDecryptsWithTheAESInstructions() throws {
        typealias Pointer = UnsafeMutableRawPointer
        let open = try function("gnutls_cipher_init", as: (@convention(c) (Pointer, Int32, Pointer, Pointer) -> Int32).self)
        let decrypt = try function("gnutls_cipher_decrypt", as: (@convention(c) (Pointer, Pointer, Int) -> Int32).self)
        let close = try function("gnutls_cipher_deinit", as: (@convention(c) (Pointer) -> Void).self)

        let block = Pointer.allocate(byteCount: 1 << 20, alignment: 16)
        defer { block.deallocate() }
        block.initializeMemory(as: UInt8.self, repeating: 3, count: 1 << 20)
        var key = Datum(data: block, size: 16), iv = Datum(data: block, size: 12), handle: Pointer?
        #expect(open(&handle, 10, &key, &iv) == 0)  // GNUTLS_CIPHER_AES_128_GCM
        let cipher = try #require(handle)
        defer { close(cipher) }

        let start = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
        for _ in 0..<16 { #expect(decrypt(cipher, block, 1 << 20) == 0) }
        let milliseconds = Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - start) / 1e6
        #expect(milliseconds < 120, "16 MB took \(milliseconds) ms of CPU: software AES")
    }
}

#endif
