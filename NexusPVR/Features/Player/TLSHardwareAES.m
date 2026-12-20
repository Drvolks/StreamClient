// Lets mpv decrypt HTTPS streams with the CPU's AES instructions.
//
// The GnuTLS inside MPVKit only detects them on Linux and OpenBSD; on Apple systems it falls back
// to plain C code, which MPVKit's dependency build also leaves unoptimized. Decrypting a 56 Mb/s
// film then takes 15% of an M4 Max core instead of 1%, and far more of an Apple TV's: it was the
// largest CPU cost of playback.
//
// GnuTLS reads this variable once, in a constructor that runs before main(). Objective-C calls
// +load before the constructors of the same binary, and MPVKit is linked statically: no Swift
// code runs early enough. Remove this file once MPVKit ships a GnuTLS that detects them itself.

#import <Foundation/Foundation.h>

#if defined(__arm64__)

@interface TLSHardwareAES : NSObject
@end

@implementation TLSHardwareAES

+ (void)load {
    // Bits of GnuTLS's lib/accelerated/aarch64/aarch64-common.h: AES (4), SHA-1 (8), SHA-256 (16)
    // and PMULL (32), present in every 64-bit Apple chip. Not SHA-512 (64): it came with the A13,
    // the Apple TVs with an A10X or A12 would crash.
    setenv("GNUTLS_CPUID_OVERRIDE", "0x3c", 0);
}

@end

#endif
