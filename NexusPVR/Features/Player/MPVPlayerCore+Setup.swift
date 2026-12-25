//
//  MPVPlayerCore+Setup.swift
//  nextpvr-apple-client
//
//  Starting mpv
//

import Foundation
import Libmpv
import SwiftUI

nonisolated extension MPVPlayerCore {
    func setup(_ options: MPVPlayerOptions, errorBinding: Binding<String?>?) -> Bool {
        self.options = options
        self.errorBinding = errorBinding

        guard let mpv = mpv_create() else {
            print("MPV: Failed to create context")
            return false
        }
        self.mpv = mpv
        let preferences = UserPreferences.load()
        for (name, value) in Self.baseOptions + Self.platformOptions + [
            ("deinterlace", preferences.deinterlaceMode.mpvValue),
            ("audio-channels", preferences.audioChannels),
            // CPU threading for software decode (MPV recommends max 16)
            ("vd-lavc-threads", "\(min(ProcessInfo.processInfo.processorCount * 2, 16))")
        ] + (options.isRecordingInProgress ? Self.growingRecordingOptions : []) {
            mpv_set_option_string(mpv, name, value)
        }

        let initResult = mpv_initialize(mpv)
        guard initResult >= 0 else {
            print("MPV: Failed to initialize, error: \(initResult)")
            return false
        }

        // Info-level logs go to the Event Log's playback session (stream
        // open, chosen tracks, AO/VO setup, reconnects, why playback ended);
        // only error/fatal are printed to the console. ffmpeg's own chatter
        // (HLS segment opens) is at mpv's verbose level, so live HLS doesn't
        // flood the log buffer. Catch-up (#119) gets verbose logging
        // instead — temporary, for diagnosing the still-unexplained ~25s
        // seek stall (ruled out: decode-error recovery, the seek command
        // and position-poll blocking the main thread, the PixelBuffer
        // render bridge, and an Authorization header on the Range request —
        // none of those reproduce it). This should surface exactly which
        // internal step (cache fill, demuxer probe, stream reopen, ...) is
        // slow.
        mpv_request_log_messages(mpv, options.preferKeyframeSeek ? "v" : "info")

        // Observe eof-reached so we know when playback finishes
        // (keep-open=yes prevents MPV_EVENT_END_FILE from firing on EOF)
        mpv_observe_property(mpv, 0, "eof-reached", MPV_FORMAT_FLAG)
        // Buffering stalls, for the playback session log.
        mpv_observe_property(mpv, 0, "paused-for-cache", MPV_FORMAT_FLAG)

        startEventLoop()
        return true
    }

    private static let baseOptions = [
        // mpv hands decoded frames to an AVSampleBufferDisplayLayer (via
        // MPVPixelBufferBridge), which also gives us native Picture-in-Picture.
        ("vo", "pixelbuffer"),
        // Keep video letterboxed to source aspect ratio across view size changes.
        ("keepaspect", "yes"),

        // Disable ALL Lua scripts — LuaJIT's JIT compiler generates code at runtime
        // that violates macOS hardened runtime code signing (SIGKILL Code Signature Invalid).
        // Each built-in script must be disabled individually; load-scripts only affects external ones.
        ("ytdl", "no"), ("load-scripts", "no"), ("osc", "no"), ("load-stats-overlay", "no"), ("load-console", "no"),
        ("load-auto-profiles", "no"), ("load-select", "no"), ("load-commands", "no"), ("load-context-menu", "no"),
        ("load-positioning", "no"), ("input-default-bindings", "no"),

        // Hardware decoding for H.264, HEVC and AV1; anything else is decoded in
        // software. `videotoolbox` shows the decoder's own frames without copying
        // them. Not `auto-safe`: it also tries `videotoolbox-copy` before software,
        // and since mpv doesn't decode refused packets again with the fallback
        // setting below, a stream VideoToolbox refuses (interlaced H.264 on some
        // devices) would start one keyframe later.
        ("hwdec", "videotoolbox"), ("hwdec-codecs", "h264,hevc,av1"),
        // Allow more hw decode failures before permanent fallback to software.
        // Live MPEG-TS streams start mid-GOP without SPS/PPS, causing initial
        // VideoToolbox errors. Default threshold is too low — mpv falls back to
        // software permanently before the first IDR frame arrives.
        ("vd-lavc-software-fallback", "600"),

        // Deinterlacing (#142) — DVB/ATSC broadcasts are frequently interlaced
        // (1080i50, 576i50, 1080i60). Without a deinterlacer these show combing
        // and judder, worst during sport. `auto` (the default preference) only
        // filters streams flagged as interlaced, so progressive channels are
        // passed through unchanged. Field parity is taken from the stream.
        // Note: on Apple platforms there is no VideoToolbox deinterlacer, so
        // mpv runs the filter in software — hardware-decoded frames are
        // downloaded automatically when the filter kicks in.
        ("deinterlace-field-parity", "auto"),

        // Keep player open
        ("keep-open", "yes"), ("idle", "yes"),
        // Allow mpv to drop frames when video can't keep up with audio. Prevents
        // progressive A/V desync on slower hardware (e.g. 4K HEVC on older Apple TV)
        ("framedrop", "vo"),

        // Buffering for streaming - wait for video to buffer before starting
        ("cache", "yes"), ("cache-secs", "120"), ("cache-pause-initial", "yes"),
        ("demuxer-max-bytes", "150MiB"), ("demuxer-max-back-bytes", "150MiB"), ("demuxer-seekable-cache", "yes"),
        // Pause and rebuffer on underrun (prevents choppy live streams), shortly
        // to avoid visible glitches
        ("cache-pause", "yes"), ("cache-pause-wait", "1"),
        ("demuxer-readahead-secs", "60"),

        ("network-timeout", "30"),
        // mpv 0.42 turns tls-verify on by default, but the gnutls build used by
        // MPVKit has no CA store on iOS/tvOS, so every HTTPS stream would fail.
        // Keep the pre-0.42 behaviour.
        ("tls-verify", "no"),
        ("stream-lavf-o", "reconnect=1,reconnect_streamed=1,reconnect_delay_max=3"),

        ("volume", "100"), ("audio-fallback-to-null", "yes"), ("audio-stream-silence", "no"),
        // Precise seeks for better audio sync with external audio tracks
        ("hr-seek", "yes"),
        // Start with no subtitle selected; the user picks from the settings panel.
        // Subtitles are drawn by a SwiftUI overlay across all renderers: keep
        // mpv's decoding enabled via sid, but disable native drawing.
        ("sid", "no"), ("sub-visibility", "no"),
        // No built-in OSD (seek bar, etc.) — we use our own SwiftUI overlay
        ("osd-level", "0"),
        ("demuxer", "lavf"), ("demuxer-lavf-probe-info", "auto"), ("demuxer-lavf-analyzeduration", "3000000")
    ]

    private static let growingRecordingOptions = [
        // Growing file: reopen HTTP connection on EOF to pick up new bytes
        // (NextPVR TS). Equivalent to growing_file=1 in stream-lavf-o but
        // applies regardless of URL extension.
        ("stream-lavf-growing-file", "yes"),
        // Demuxer retries on EOF so playback continues past the current
        // write edge (TS recordings). Harmless for HLS (native handling).
        ("demuxer-force-retry-eof", "yes"),
        ("cache-pause-initial", "no")
        // force-seekable is applied per-URL inside loadURL() — only HLS
        // needs it (playlists are marked non-seekable by the demuxer).
        // Applying it globally caused TS growing-file streams to stall at
        // the write edge waiting for bytes that hadn't been written yet.
    ]

    #if os(macOS)
    private static let platformOptions = [
        // avfoundation is listed as a fallback: some macOS versions fail to open
        // coreaudio for multichannel (5.1/7.1) sources with "unable to set the
        // input channel layout on the audio unit" (bad channel map built from
        // the source layout tag), which leaves playback silent. mpv tries each
        // driver in order and moves on if one fails to open.
        ("ao", "coreaudio,avfoundation"),
        // Larger buffer to avoid a coreaudio race with raw TS streams, and delay
        // opening the audio device until data is ready (prevents NULL buffer crash).
        ("audio-buffer", "0.5"), ("audio-wait-open", "0.5"),
        ("dither", "ordered")
    ]
    #else
    private static let platformOptions = [
        // iOS/tvOS (#209): AVFoundation (AVSampleBufferAudioRenderer) first.
        // It hands the source layout to the system, which downmixes to the
        // route itself, and never asks the route for its channel layout,
        // which audiounit does and which fails on tvOS 26.4 (no audio at all
        // in stock mpv; MPVKit patch 0006 falls back to stereo instead).
        // audiounit stays as the fallback if avfoundation fails to open.
        ("ao", "avfoundation,audiounit"),
        // Dithering is disabled on GLES 2.0 to avoid INVALID_ENUM texture errors in
        // dumb mode. Content is 8-bit SDR to 8-bit display, so it has no effect.
        ("dither", "no")
    ] + bufferOptions
    #if os(tvOS)
    private static let bufferOptions = [("audio-buffer", "0.5"), ("audio-wait-open", "0.5")]
    #else
    private static let bufferOptions = [("audio-buffer", "0.2")]
    #endif
    #endif
}
