# CLAUDE.md - StreamClient

## Project Overview

StreamClient is a native Apple streaming client for PVR/DVR servers. Supports iOS, iPadOS, tvOS, and macOS from a single codebase using SwiftUI.

### Variants
- **StreamClient - For NextPVR** (scheme: `NextPVR`) — targets NextPVR server
- **StreamClient** (scheme: `Dispatcharr`) — targets Dispatcharr server (Django REST API)

## Tech Stack

- **Platform**: iOS 16+ / macOS 15+ / tvOS 18+
- **Language**: Swift 6.0
- **UI Framework**: SwiftUI
- **Architecture**: MVVM with @Observable
- **Minimum Deployment**: iOS 16.0
- **Package Manager**: Swift Package Manager
- **Video Playback**: MPV (libmpv), `vo=pixelbuffer` into an `AVSampleBufferDisplayLayer`
- **Networking**: URLSession with async/await
- **Data Sync**: iCloud Key-Value Store (NSUbiquitousKeyValueStore)

## Project Structure

```
NexusPVR/
├── NexusPVRApp.swift    # App entry point (@main)
├── ContentView.swift    # Main content view with server config check
├── Core/
│   ├── Models/
│   │   ├── Channel.swift          # Channel model (id, name, number, hasIcon)
│   │   ├── Program.swift          # EPG program model with computed airing/progress
│   │   ├── Recording.swift        # Recording model + RecordingStatus enum
│   │   ├── Session.swift          # API response models + ServerConfig
│   │   └── UserPreferences.swift  # User preferences + PlayerStats
│   ├── Services/
│   │   ├── NextPVRClient.swift    # Main API client with authentication
│   │   ├── ImageCache.swift       # In-memory image cache
│   │   ├── ImageDecoder.swift     # Decodes posters no larger than the screen needs
│   │   └── MD5Hasher.swift        # MD5 hashing for authentication
│   └── Extensions/
│       └── Notification+Extensions.swift  # Notification names (preferencesDidSync, recordingsDidChange)
├── Design/
│   └── Theme.swift      # Colors, spacing, typography, corner radius, animation, platform-specific styles
├── Features/
│   ├── Guide/           # EPG grid view (GuideView, GuideViewModel, ProgramCell, ProgramDetailView, GuideScrollHelper)
│   ├── LiveTV/          # Live TV channel list (LiveTVView, LiveTVViewModel)
│   ├── Player/          # MPV video player (PlayerView containing MPVPlayerCore + MPVContainerView)
│   ├── Recordings/      # Recording management (RecordingsListView, RecordingsViewModel, RecordingRow, RecordingDetailView)
│   ├── Settings/        # App settings (SettingsView, ServerConfigView, KeywordsEditorView)
│   ├── Topics/          # Keyword-based program discovery (TopicsView, TopicsViewModel, TopicProgramRow)
│   └── VOD/             # Dispatcharr On Demand: movies and series (VODView, VODDetailView, view models)
└── Navigation/
    ├── AppState.swift   # Global app state (Tab enum: guide, recordings, topics, settings)
    └── NavigationRouter.swift  # Platform-adaptive navigation (iOS, tvOS, macOS variants)
```

## Key Patterns

### Swift
All struct and enum are in their own swift file.

### Environment Objects
- `NextPVRClient` - API client, injected via `.environmentObject()`
- `AppState` - Global state for playback, navigation

### View Models
- Use `@MainActor` and `ObservableObject` for view models
- All view models follow this pattern: `GuideViewModel`, `LiveTVViewModel`, `RecordingsViewModel`, `TopicsViewModel`

### Platform Conditionals
Use `#if os(tvOS)` / `#if os(macOS)` for platform-specific code:
```swift
#if os(tvOS)
// tvOS-specific UI
#else
// iOS/macOS UI
#endif
```

### Theme System
All styling goes through `Theme.*`:
- **Colors**: `accent`, `accentSecondary`, `background`, `surface`, `surfaceElevated`, `surfaceHighlight`, `textPrimary`, `textSecondary`, `textTertiary`, `success`, `warning`, `error`, `recording`, `guideNowPlaying`, `guidePast`, `guideScheduled`
- **Spacing**: `spacingXS` (4), `spacingSM` (8), `spacingMD` (16), `spacingLG` (24), `spacingXL` (32)
- **Corner Radius**: `cornerRadiusSM` (8), `cornerRadiusMD` (12), `cornerRadiusLG` (20)
- **Animation**: `animationDuration` (0.25), `springAnimation`
- **Platform sizes**: `cellHeight`, `channelColumnWidth`, `hourColumnWidth`, `iconSize` (all differ per platform)
- **Typography**: Font extensions (`displayLarge`, `displayMedium`, `headline`, `subheadline`, `body`, `caption`, `footnote`) + tvOS-specific (`tvTitle`, `tvHeadline`, `tvBody`, `tvCaption`)
- **View Modifiers**: `CardStyle`, `AccentButtonStyle`, `SecondaryButtonStyle`

## NextPVR API

The app communicates with NextPVR server via JSON API:

### Authentication
- Endpoint: `session.initiate` → `session.login`
- Uses PIN-based auth with MD5 hashing: `md5(":" + md5(PIN) + ":" + salt)`
- Stores SID in session, auto-reauthenticates on 401 responses

### Key Endpoints (via NextPVRClient)

**Channels & EPG:**
- `getChannels()` - List all channels
- `getListings(channelId:)` - EPG data for a channel
- `getAllListings(for channels:)` - Batch fetch EPG data for multiple channels
- `channelIconURL(channelId:)` - Get channel icon URL

**Recordings:**
- `getAllRecordings()` - Returns 3-tuple: `(completed: [Recording], recording: [Recording], scheduled: [Recording])`
- `getRecordings(filter:)` - Get recordings with filter ("ready", "recording", "pending")
- `scheduleRecording(eventId:)` - Schedule a recording
- `cancelRecording(recordingId:)` - Cancel a scheduled or in-progress recording
- `setRecordingPosition(recordingId:, positionSeconds:)` - Set resume position for playback

**Streaming:**
- `liveStreamURL(channelId:)` - Get stream URL for live TV
- `recordingStreamURL(recordingId:)` - Get stream URL for recording

**Configuration:**
- `updateConfig(_:)` - Update server configuration

### Dispatcharr EPG loading (#157)
- `EPGCache` loads the EPG one calendar day at a time through `PVRClient.getListings(for:in:profileId:)`, which Dispatcharr serves from `/api/epg/grid/?start=&end=&channel_profile_id=`. The background preload covers yesterday to +14 days (plus the catch-up archive); any other day loads on demand in `ensureDay(_:)`.
- That method returns nil when a backend can't serve a single day (NextPVR, the XMLTV fallback, demo mode, a Dispatcharr server that predates the windowed grid); `EPGCache` then falls back to one `getAllListings` download (`/api/epg/programs/` on Dispatcharr).
- Window support is probed once per session (`DispatcharrGridWindow.probeURL`): a window-aware server rejects the inverted window with a 400, an older one ignores it and returns its default 25h grid.
- Grid placeholder programmes have string ids hashed per process (`DispatcharrProgram.idWasSynthetic`) — fine for in-session dedup, never persist them.

### NEW / LIVE badges
- `Program.isNew` / `isLiveBroadcast` are true when the server flags the program (`flaggedNew` / `flaggedLive`) or its title carries a superscript marker (`EPGTitleMarkers`). Dispatcharr sends `is_new` / `is_live` on the grid and programs endpoints, and `<new/>` / `<live/>` in the XMLTV fallback. Code that rebuilds a `Program` must carry the flags over.
- Dispatcharr recordings hold no flags: the Scheduled topic takes them from the guide (`EPGCache.program(recordedBy:)`); recording rows still go by the title marker only.

### Dispatcharr On Demand (#17)
- `Features/VOD/`: `VODView` (poster index, one `VODKind` at a time) and `VODDetailView` (movie, or series with a season picker), built on the same `PosterCard` / `PosterHero` as the recorded-series pages. The views are `#if DISPATCHERPVR`; models, `DispatcharrVODRequest` and the two view models are not, so the NextPVR-hosted test target covers them through `VODProviding`.
- API: `/api/vod/movies/` and `/api/vod/series/` (paged, `search`, `category=Name|type`), `/{id}/provider-info/` for a title (`?include_episodes=true` returns episodes keyed by season), playback through `/proxy/vod/movie|episode/{uuid}`. Image references may be absolute or server paths — always resolve them with `vodImageURL(_:)`.
- The On Demand menu sits under Recordings and only shows when `AppState.vodCounts` is non-empty (`refreshVODAvailability`).
- Landing page (#192): `LandingTabOption.vodMovies` / `.vodSeries` open the On Demand tab on that index (`AppState.initialVODKind()`). Settings only offers a kind the server has; at launch the counts aren't known yet, so `applyVODCounts` falls back to the other kind, or to Guide when there is no VOD. `--demo-landing VODMovies | VODSeries` opens one in demo mode.
- Stream selection: `/api/vod/movies|series/<id>/providers/` lists a title's sources (`VODStream`); the detail page shows a picker beside Play when there are two or more, defaulting to Automatic (the server's account priority). A choice goes on the proxy URL as `stream_id` + `m3u_account_id` (series sources: `m3u_account_id` only). Demo mode has no sources.
- Dispatcharr stores no VOD position: `PlayerView(vodId:)` saves it in `VODProgressStore` (keyed by uuid) and posts `.vodProgressDidChange`.
- Demo mode serves `DemoVODLibrary`; its artwork lives in `DispatcherPVR/Resources/` (Dispatcharr target only). `--demo-tab "On Demand" --demo-vod Movies | Series | <title>` opens a page at launch.

### Dispatcharr playback positions (#183)
- Dispatcharr stores no playback position, so the app does: `RecordingPositionStore` (recording id → position) and `VODProgressStore` (uuid → progress). Each is one JSON blob in `UserDefaults`, mirrored to iCloud Key-Value Storage under the same key and merged per entry, newest `updatedAt` wins.
- A reset is an entry, not a removal ("Watch from beginning" = position 0, VOD "mark unwatched" = position 0), otherwise another device's older copy would bring the position back.
- `startObservingSync` (called in `AppEntry`) merges on `didChangeExternallyNotification` and posts `.recordingsDidChange` / `.vodProgressDidChange`; it also re-publishes when this device holds entries the iCloud copy lacks.
- Both stores cap at 500 entries, oldest dropped. The old `recording_position_<id>` keys are imported once and left in place.

### Dispatcharr server copy of positions (#199)
- A third copy lives in Dispatcharr's per-user app data (`/api/accounts/users/me/app-data/<key>/`), so positions follow the Dispatcharr user, not only the Apple ID. Keys: `DispatcharrAppData.recordingPositionsKey` / `.vodProgressKey`. The value is the store's own JSON with `updatedAt` in whole milliseconds since 1970 (`DispatcharrAppData.encode`); stores round new dates to the millisecond so a round trip compares equal.
- `DispatcharrPositionSync` (owned by `DispatcherClient.positionSync`): probes once per session. An older server's catch-all route answers the collection path with the web app's HTML and a 200, so support means a JSON body with `limits`. Each sync GETs a key, merges it into the local copy, then PUTs the merged result if it differs (no server locking; the next merge repairs a lost write).
- Runs at launch (`NavigationRouter`), on foreground, a few seconds after a local save (`.playbackPositionSaved`, posted by the stores' `save(announcing:)`; positions merged in from the server save with `announcing: false`), and flushes on backgrounding. Over the size limit it keeps the newest entries; a 413 retries once with half, other refusals leave the key alone for the session. iCloud KVS stays in place.
- Settings › Server shows "Playback Positions: Synced via server / via iCloud" from `DispatcherClient.syncsPositionsViaServer` (fed by `positionSync.onSupportChange`); hidden in demo mode.

### Topic keywords sync
- `TopicKeywordStore` is the source of truth for topics: one `TopicKeyword` per keyword (keyed lowercased) with `order`, `updatedAt` and a `removed` flag. A removal is an entry, newest wins per keyword, and only edited keywords get a new timestamp (`setKeywords`).
- Synced through iCloud KVS under its own key (`startObservingSync` in `AppEntry`, both variants) and, on Dispatcharr, through app data under `DispatcharrAppData.topicKeywordsKey` by `DispatcharrPositionSync` (scheduled on `TopicKeywordStore.didSaveNotification`).
- `UserPreferences.keywords` is only a mirror: `load()` and `save()` overwrite it from the store. Edit topics through `TopicKeywordStore.edit { $0.add/remove/move }` (demo mode edits the in-memory prefs), never by setting `prefs.keywords`. The old keywords are imported once, dated 1970.
- The store files are also in both Top Shelf targets, since `UserPreferences.swift` is.

### Dispatcharr HLS live output (#193)
- Server support is probed once per server with a GET on `/api/proxy/hls/sessions/probe/` (`DispatcharrHLS.probeURL`): 405 = HLS output and this user may stop sessions; 403 (not a Standard user), 404, or an older server's catch-all 200 = not offered.
- With HLS chosen, `liveStreamURL` requests `/proxy/ts/stream/<uuid>?output_format=hls` itself without following the redirect (`DispatcharrNoRedirectDelegate`, body never read), keeps the token (`X-Dispatcharr-Session-Token`, or the `/proxy/hls/<token>/index.m3u8` path) and hands mpv the playlist URL. Never probe a live URL that may answer MPEG-TS: closing it can tear the channel down (Dispatcharr's default shutdown delay is 0).
- `stopLiveStream(openedAt:)` sends `DELETE /api/proxy/hls/sessions/<token>/` (404 = already gone). It runs where the player already ends live playback (dismiss, PiP closed, something else opened), where it does nothing unless that playlist is still the open one, and at the start of the next `liveStreamURL`. Any failure to open HLS plays MPEG-TS with a `streamQualityNotice`.

### Event Log and playback sessions
- `NetworkEventLog` holds the request rows (capped at 200) plus one `PlaybackSession` per player lifetime: `MPVPlayerCore` starts it on the first `loadURL` and ends it in `destroy()`, sending `PlaybackSessionUpdate`s through `NetworkEventLogging.logPlayback` (main queue, in order). The row is a `NetworkEvent` with `sessionId`; the session itself (`sessions`, not published) holds mpv's info-level log (verbose for catch-up), app milestones (stream opened, audio/video output, buffering, end reason, "Player closed by the app"), and the device model. mpv errors no longer get their own rows; a session with errors counts as a problem.
- A session keeps at most 600 lines: the first 150 always, then the newest; identical consecutive lines fold into a repeat count, and lines over 2,000 characters are cut. All sessions together keep at most `NetworkEventLog.maxPlaybackLines` (5,000): past that the oldest sessions lose their logs (row, counts and outcome stay, with an "N lines omitted" marker). Everything stored or shared goes through `LogRedactor` (sid/client/token query values, URL user info, `/proxy/hls/<token>/`, bearer tokens); `MPVPlayerCore.belongsInPlaybackLog` keeps mpv's `http-header-fields` echoes out.
- `EventLogView`: filter All / Problems / Playback (`EventLogFilter`); a session row opens `PlaybackSessionDetailView`. On tvOS every row is a focusable button (the remote only scrolls by moving focus) and the session log is shown in focusable blocks of 6 lines.
- Sharing: `EventLogExporter` builds the text (header from `DiagnosticsInfo`, events oldest first, full sessions inline). iOS/macOS use `ShareLink` with `EventLogExportFile` (a .txt file). tvOS has no share sheet: `TVLogShareView` runs `LogShareServer` (NWListener, any port) while the screen is open and shows a QR code for `http://<ip>:<port>/<random token>/<file>.txt`; other paths 404 (`LogShareHTTP`).

### Response Models
All API responses use `Codable` structs in `Core/Models/`:
- `Channel` - Channel with id, name, number, hasIcon, streamURL
- `Program` - EPG program with computed properties (startDate, endDate, duration, isCurrentlyAiring, progress)
- `Recording` - Recording with playbackPosition; `RecordingStatus` enum (pending, recording, ready, failed, conflict, deleted)
- `SessionInitiateResponse`, `SessionLoginResponse`, `APIResponse` - Auth flow responses
- `ServerConfig` - Server connection settings (synced via iCloud)
- `UserPreferences` - Keywords and seek times (synced via iCloud)
- `PlayerStats` - MPV playback statistics (avgFps, avgBitrate, droppedFrames)

## tvOS Considerations

- **Focus Management**: Use `@FocusState`, `.focusSection()`, `.prefersDefaultFocus()`
- **Button Styles**: Custom `TVGuideButtonStyle`, `TVChannelButtonStyle`, `TVNavigationButtonStyle`
- **Input Components**: `TVTextField`, `TVNumberField` (alert-based input), `TVSettingsSection`
- **Remote Control**: MPV player handles play/pause, seek via Siri Remote
- **Larger UI**: Theme provides larger sizes for tvOS (e.g., `cellHeight: 100` vs `60`, `iconSize: 80` vs `48`)
- **Player vs detail pages**: detail pages (`detailCover`) and the player are both full-screen covers, and a detail page starts playback then `dismiss()`es itself. A player presented before that dismissal was torn down with it (PlayerView's `onDisappear` ended the brand-new catch-up session → Dispatcharr 400 "Missing start parameter" → one frame, then closed). `TVDetailCoverGate` keeps `TVOSNavigation`'s player cover binding false until every detail page has disappeared; keep new detail pages on `detailCover` so they register with it

## iPhone landscape and the Dynamic Island (#176)

- iPhone supports portrait and both landscapes. A landscape iPhone reports the same safe-area inset on both sides, though only one has the island in it; `IslandInsets.current` gives the inset of the island's side only (`IslandSide` from the scene's interface orientation).
- Full-bleed layouts use it instead of the raw safe area: the guide grid (`GuideView`, clipped and inset on the island's side, edge to edge on the other) and the iOS menu (`sidebarSafeArea`). Views laid out by the system (lists, toolbars) already respect both sides.

## Video Player (MPV)

All player code lives in `Features/Player/PlayerView.swift`:
- Uses libmpv compiled for each platform (`import Libmpv`)
- Single renderer (#97): `vo=pixelbuffer` hands frames to an `AVSampleBufferDisplayLayer` through `MPVPixelBufferBridge` (`MPVPlayerPixelBufferView` on iOS/tvOS, `MPVPlayerPixelBufferNSViewController` on macOS), which is also what gives native Picture-in-Picture. There is no renderer setting; the old `tvosGPUAPI` / `iosGPUAPI` / `macosGPUAPI` preference keys are ignored when decoding
- `MPVPlayerCore` class - Core player logic (defined inside PlayerView.swift)
- `MPVContainerView` struct - Platform wrapper (NSViewRepresentable on macOS, UIViewRepresentable on iOS/tvOS)
- `PlayerView` - Main SwiftUI view wrapping the player
- Seek times configurable in settings (separate backward/forward)
- Hardware decoding: `hwdec=videotoolbox` shows the decoder's own frames without copying them (MPVKit >= 0.42.0-drvolks.5; before, every frame was copied). Keep it rather than `auto-safe`, which tries `videotoolbox-copy` before software: a stream VideoToolbox refuses (interlaced H.264) then starts one keyframe later. Frames decoded in software and deinterlaced ones still go through memory
- HTTPS streams: MPVKit's GnuTLS doesn't detect the CPU's AES instructions on Apple systems and decrypted in plain C. `TLSHardwareAES.m` turns them on from a `+load`, before GnuTLS starts, which only works while MPVKit is linked statically; `TLSHardwareAESTests` fails when it has no effect
- Token renewal during playback: mpv copies `http-header-fields` when a stream opens, so Dispatcharr's 30-minute JWT used to expire mid-recording (every HLS segment 401, player quits). `DispatcherClient.accessToken`'s `didSet` passes each new token to `StreamHeaderOverride` (MPVKit FFmpeg patch 0001, `av_http_set_header_override`), which swaps it into later requests that already carry `Authorization`; `scheduleTokenRenewal` renews 5 minutes before expiry so a playing stream never sends an expired one. Needs MPVKit >= 0.42.0-drvolks.3
- Audio output (#209): macOS `ao=coreaudio,avfoundation`; iOS/tvOS `ao=avfoundation,audiounit` (AVSampleBufferAudioRenderer, which downmixes to the route itself; audiounit is the fallback and relies on MPVKit patch 0006, since on tvOS 26.4 it can't read the output's channel layout and stock mpv opens no audio). The Event Log gets an "Audio output: …" line (output and layout) whenever it changes.

### Video panel statistics (`VideoStats`)
- `VideoStatsSection` reads once a second, only while the panel is open. *Stream* is what the server sends, *Playback* what the player makes of it, to tell which one makes a channel choppy. Rows and warnings are built in `VideoStats` (pure, tested).
- `MPVPlayerCore.videoStats()` reads mpv on its own queue, never on the main thread: `MPVPixelBufferBridge` enqueues the frames there. `destroy()` drains that queue before it closes mpv.
- With `vo=pixelbuffer` and `framedrop=vo`, mpv's `vo-delayed-frame-count`, `mistimed-frame-count`, `decoder-frame-drop-count` and `display-fps` never report anything: don't show them. `frame-drop-count` works, but only sees what mpv drops. `DisplayMeter` adds the frames that reached the display layer (`loadVideoPerformanceMetrics`: only its total is usable, its dropped count stays at 0 because frames are shown immediately) and the refresh rate.
- `StreamHealth` counts damaged data and rebuffering from mpv's events, not while joining a stream or seeking.
- "Display: 60 Hz (uneven)" = the stream's rate doesn't divide the screen's (50 fps at 60 Hz), which judders with nothing dropped. On tvOS it means the display mode below wasn't followed.

### Display mode on tvOS (`DisplayModeMatcher`)
- `PlayerView.matchDisplayMode` asks tvOS for the mode that suits the video, SDR included: `DisplayModeRequest` (pure, tested) snaps the announced rate to a standard one and doubles SDR 25/30 fps, which also covers deinterlaced channels. SDR with no believable rate keeps the TV's usual mode.
- tvOS only follows when Settings › Video and Audio › Match Content allows it (Match Frame Rate, Match Dynamic Range). The playback log has a "Display mode requested: …" line that says when it is off.
- Each change blanks the TV for a moment. The matcher is shared by the player views so that zapping between two channels at the same rate changes nothing: only a player that closes (`PlayerDeparture.closed`) goes back to the usual mode, not one that is replaced.

### One playback at a time (`PlaybackID`, `ActivePlayerSession`)
- `AppState.playStream` gives each playback a `PlaybackID`: what is played (`PlaybackContent`: download, VOD, recording, catch-up programme or live channel, by id), plus its address for live TV and VOD only, where another address is another stream (NextPVR's SID, a Dispatcharr HLS token, another VOD source). It is the `.id` of `PlayerView` in the three navigation views, so opening something else builds a new `PlayerView`, and what `ActivePlayerSession` knows its player by.
- A new caller of `playStream` must pass the id of what it plays (`channelId`, `recordingId`, `vodId`, `downloadId`, `catchupProgram`): in demo mode the address is the same for everything. "From the beginning" actions also pass `fromBeginning: true`, otherwise what is already in picture in picture goes on where it is.
- `ActivePlayerSession.takeOver` runs before a player is created. Same `PlaybackID`: the new view takes the running player over without reloading, and goes on from the `PlayerViewState` the previous view left (time offsets, catch-up session, live tracker). Another one: the running player is closed first, since both draw into one display layer and a provider may allow a single connection.
- SwiftUI takes the old `PlayerView` apart after it has built the new one. `owner` tells which view the session belongs to, and `onDisappear` asks `PlayerDeparture.resolve` whether it went to picture in picture, was taken over, was replaced or was closed, so it only releases what is its own and only calls `appState.stopPlayback()` when nothing else has the screen.
- Picture in picture plays without a `PlayerView`. `continueWithoutView(_:onEnd:)` leaves the session a closure that runs once, when the window is closed or something else is opened: it saves the position (`PlaybackPositionSaver`), releases the live stream or the catch-up session, and clears `AppState` if that still shows this playback. MPVKit's `PiPController.invalidate()` drops its delegate, so `onStopped` can't be relied on there.
- Live streams are stopped by address: `stopLiveStream(openedAt:)` does nothing once the client has opened another one, so a late cleanup can't stop the next channel. On NextPVR every opening rotates the SID; `liveStreamSID` keeps the one the stream belongs to for its renewals and its stop. `liveStreamURL` posts `.liveStreamWillStop` before it stops the previous stream, and a window playing it closes first (mpv would take the stop for a network drop and connect again).
- macOS has no picture in picture and one player per view controller: `MPVPlayerPixelBufferNSViewController.active` is closed before the next one starts. Links go to the window already open (`handlesExternalEvents` in `AppEntry`); each one used to open another window with its own player.

## User Preferences

Stored in `UserPreferences` struct (Core/Models/UserPreferences.swift), synced via iCloud:
- `keywords` - Topic keywords for program matching
- `seekBackwardSeconds` - Default 10
- `seekForwardSeconds` - Default 30
- `channelsPerRow` - tvOS Channels grid columns (#177); nil = Auto (adaptive). `ChannelGridLayout` holds the options and scales `TVChannelCard`'s contents with the card width; `AppState.channelsPerRow` applies it live. `--demo-channels-per-row <n>` sets it in demo mode
- `outputProfileId` - Dispatcharr Output Profile for live TV (#161); nil = Original. `DispatcherClient.liveStreamURL` validates it against `/api/core/outputprofiles/` and appends `?output_profile=<id>`, falling back to the plain URL with a `streamQualityNotice` when unavailable
- `verifyRecordingDurations` - Settings › Recordings › Verify Recording Durations, off by default. When on, `RecordingsViewModel.probeDurations` reads each completed recording's file (NextPVR: HEAD + head/tail range requests on the TS, or the MP4 header; Dispatcharr: the MKV header or HLS playlist) to flag ones shorter than the server says. It runs `maxConcurrentProbes` (2) at a time, is cancelled on every reload, and every probe body goes through `fetchCapped` (4 MB max) because a server that ignores `Range` answers with the whole file. It used to run unconditionally and in parallel for every recording, which crashed an iPad with ~2,400 NextPVR recordings and loaded the server
- `liveStreamFormat` - Dispatcharr live TV format (#193, #79, #204): `.mpegts` (default), `.hls`, `.fmp4`, `.auto`, `.serverDefault` (raw `server`). Only applied, and only offered in Settings, when `DispatcherClient.hlsOutputSupported` is true; `DispatcharrLiveFormat.resolve` turns Auto (HLS on an expensive network, else MPEG-TS) and Server default (`serverOutputFormat`: the user's `custom_properties.output_format`, else `stream_settings.default_output_format` from `/api/core/settings/`, else MPEG-TS; re-read when Settings opens) into a concrete format, always sent explicitly as `?output_format=`. fMP4 is one continuous stream like MPEG-TS and needs no player changes. See "Dispatcharr HLS live output" below

Also defines `PlayerStats` struct for MPV playback statistics.

Server config stored separately in `ServerConfig` (Core/Models/Session.swift).
- `customHost` / `customHostMode` - Optional second address for the same server (#165). Edited in Settings without unlinking (`CustomHostSettingsRows` on iOS/macOS, `TVCustomHostSettingsRow` on tvOS). Both sync through iCloud. Apple TV has no mode picker and uses the host only when the mode is `.always` (a host typed on the TV sets `.always`); with another mode chosen elsewhere the TV keeps the server address and shows the row disabled. Top Shelf fetches through `activeBaseURL(onExpensiveNetwork: false)`. Clients resolve `baseURL` per request via `config.activeBaseURL(onExpensiveNetwork: networkPath.isExpensive)` — `.cellularOnly` uses it on cellular/personal hotspot, `.always` everywhere. `updateCustomHost(_:mode:)` changes it without dropping the session.

## App Apple : compiler et tester

L'app est à la racine du dépôt (`NexusPVR.xcodeproj`, schemes `Dispatcharr` et `NextPVR`, iOS 26.2+ pour les tests sur simulateur, iPhone et iPad,
plus tvOS et macOS). Pas de paquet Swift local : les tests sont ceux des cibles `NexusPVRTests` (Swift Testing)
et `NexusPVRUITests` (XCUITest, en mode démo), communes aux deux schemes, sur un simulateur.

Les builds se font en local, sur l'instance T3 du Mac Studio, où les agents tournent dans le sandbox Safehouse.
Elle remplace T3Mac et le MCP `macbuild`, retirés : ne t'appuie plus sur eux.

### Builds dans le sandbox

- Passer `-IDEPackageSupportDisableManifestSandbox=1 -IDEPackageSupportDisablePluginExecutionSandbox=1` à **chaque**
  `xcodebuild` qui résout des paquets Swift (build, test, archive, `-resolvePackageDependencies`). Sinon :
  `sandbox-exec: sandbox_apply: Operation not permitted`. Pour SwiftPM seul : `swift build --disable-sandbox`.
- `Configs/Secret.xcconfig` (hors git) n'est pas dans les worktrees : le copier depuis le checkout principal
  (`/Users/jfdufour/Safehouse-t3/t3/projects/StreamClient/Configs/Secret.xcconfig`) vers `Configs/Secret.xcconfig`
  avant de compiler, et le garder hors de git. Sur ce Mac, l'original est toujours
  `/Users/jfdufour/Safehouse-t3/t3/userdata/attachments/78354322-8f47-4f95-a69e-65cfa81b4e0f-706bdb57-ca31-4626-be3a-8c7353166a2b-xcconfig.xcconfig` :
  s'il manque aussi dans le checkout principal, copie-le depuis là.
- MPVKit (`gitea@gitea.drvolks.dev:drvolks/MPVKit.git`) est résolu en SSH.
- Quand un changement touche du code `#if DISPATCHERPVR` ou propre à NextPVR, compile et teste le scheme concerné, les deux
  pour du code commun. Quand l'interface change, teste sur iPhone et sur iPad. tvOS se compile aussi en local
  (`-destination 'generic/platform=tvOS'`) : compile-le quand un changement touche `#if os(tvOS)`.

```sh
SPM_NO_SANDBOX=(-IDEPackageSupportDisableManifestSandbox=1 -IDEPackageSupportDisablePluginExecutionSandbox=1)
xcodebuild -resolvePackageDependencies -project NexusPVR.xcodeproj -scheme Dispatcharr "${SPM_NO_SANDBOX[@]}"
xcodebuild build -project NexusPVR.xcodeproj -scheme Dispatcharr \
  -destination 'generic/platform=iOS Simulator' "${SPM_NO_SANDBOX[@]}"
xcodebuild test -project NexusPVR.xcodeproj -scheme NextPVR \
  -destination 'platform=iOS Simulator,name=<simulateur de xcrun simctl list devices available>' \
  "${SPM_NO_SANDBOX[@]}"   # -only-testing:NexusPVRTests/<Suite> pour une seule suite
```

`run_tests.sh` ne passe pas encore ces options à `xcodebuild test` : dans le sandbox, lance `xcodebuild` directement.

## Release (TestFlight d'App Store Connect)

StreamClient est la seule app qui publie sur le **vrai TestFlight d'App Store Connect**, et non sur le TestFlight maison :
pas de jeton `testflight-upload`, pas de Sparkle, pas de notes de version automatiques, pas de TestFlightUpdates.
`archive-all.sh` archive les schemes et plateformes demandés (`--schemes NextPVR,Dispatcharr`, `--platforms iOS,tvOS,macOS`,
tout par défaut), les exporte avec `ExportOptions.plist` (méthode `app-store-connect`, signature automatique dans le cloud,
macOS compris : ni Developer ID ni notarisation), envoie chaque `.ipa` / `.pkg` avec `xcrun altool --upload-app`, puis
pose et pousse le tag `build-<N>`.

Lancer le script sur l'instance T3 du Mac Studio, depuis le checkout principal sur `main`
(`/Users/jfdufour/Safehouse-t3/t3/projects/StreamClient`) : il fait `git pull`, lit `ExportOptions.plist` à côté de lui
et tague `HEAD`.

Avant une publication :

- Committer et pousser sur `main`. N est le nombre de commits de `HEAD` après le `git pull` du script ; il est propre à
  StreamClient, ne pas l'aligner sur le TestFlight maison. App Store Connect refuse un numéro déjà envoyé : si le script échoue
  avant l'envoi, le relancer sans committer entre-temps.
- `ExportOptions.plist` (hors git) doit être à la racine du checkout principal : `method` = `app-store-connect`,
  `signingStyle` = `automatic`, `teamID` = l'équipe de `Configs/Secret.xcconfig`. `Configs/Secret.xcconfig` doit y être aussi.
- Ne lire les secrets que dans le trousseau des agents, `~/Applications/Safehouse/signing/keychain/agent.keychain-db` :
  le sandbox n'ouvre pas le trousseau de session. Il contient les identités Apple Distribution, Apple Development
  (nécessaire à l'archivage en signature automatique) et Developer ID Application.
- `ASC_KEY_ID`, `ASC_ISSUER_ID` et `ASC_KEY_PATH` viennent de l'environnement (fichier `AuthKey_<id>.p8` sous
  `~/Applications/Safehouse/signing/asc/`). La clé (`R28QG38PU7`) doit avoir accès aux certificats de distribution gérés dans
  le cloud. `altool` cherche `AuthKey_<id>.p8` dans `./private_keys`, `~/private_keys`, `~/.private_keys`,
  `~/.appstoreconnect/private_keys` ou `$API_PRIVATE_KEYS_DIR` : le script exporte `API_PRIVATE_KEYS_DIR` = le dossier de
  `ASC_KEY_PATH` et s'arrête si le fichier n'y porte pas ce nom.
- Vérifier une identité en signant un fichier de test (`cp /bin/echo t && codesign -f --timestamp -s "Apple Distribution" t`).
  Ne pas se fier à `security find-identity -v`, qui annonce « 0 valid identities » dans le sandbox.
- Si un secret, un droit ou un réglage du sandbox manque, ne pas le contourner : arrêter et demander à l'utilisateur.

Erreurs connues :

- `sandbox-exec: sandbox_apply: Operation not permitted` à la résolution des paquets : un `xcodebuild` n'a pas reçu les deux
  options `-IDEPackageSupport…`.
- `The specified keychain could not be found` (-25294), puis `No signing certificate "iOS Development"` à l'archivage : le
  certificat Apple Development manque dans le trousseau des agents. Révoquer ensuite sur le portail les certificats orphelins
  créés par Xcode pendant l'échec.
- `Cloud signing permission error` à l'export : la clé API n'a pas accès aux certificats gérés dans le cloud (rôle Admin).
- `A timestamp was expected but was not found` : le profil Safehouse bloque `com.apple.security.XPCTimeStampingService`.
- `Failed to load AuthKey file. (-43) The file 'AuthKey_<id>.p8' could not be found` : `API_PRIVATE_KEYS_DIR` absent ou
  fichier mal nommé.
- Dans le sandbox, `altool` n'a pas accès à `~/Library/Application Support/com.apple.itunes.altool/CDUploads`,
  `~/Library/Caches/com.apple.itunes.altool*` ni `~/Library/Logs/ContentDelivery` (« Operation not permitted »). Ces messages
  n'empêchent ni `--help` ni `--generate-jwt` ; leur effet sur `--upload-app` n'a pas encore été observé. Si l'envoi échoue
  à cause d'eux, il faut ouvrir ces dossiers dans `t3-safehouse.sb` (à faire par l'utilisateur, hors du sandbox).
- Export qui échoue par intermittence : le script le refait jusqu'à `EXPORT_RETRY_MAX_ATTEMPTS` (4) fois.
- `Tag build-<N> already exists on a different commit` : le script refuse de retaguer. Si seul le push du tag échoue, le build
  est publié : pousser avec `git push origin refs/tags/build-<N>`, sans relancer le script.

Après la publication :

- Le script affiche le journal `altool` de chaque envoi (`$TMPDIR/NexusPVR-export/upload-logs/<scheme>-<plateforme>.log`) :
  chacun doit annoncer un envoi réussi et donner un Delivery UUID. `xcrun altool --build-status --delivery-id <uuid>
  --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID"` (avec `API_PRIVATE_KEYS_DIR`) suit le traitement.
- Dans App Store Connect › TestFlight, le build N de chaque app et plateforme envoyée doit apparaître (le traitement prend
  quelques minutes), sans avertissement de conformité bloquant.
- `git ls-remote --tags origin build-<N>` doit montrer le tag.

## Build Instructions

The project has two app schemes:
- **NextPVR** — StreamClient - For NextPVR
- **Dispatcharr** — StreamClient

(`NexusPVR TopShelf` and `DispatcherPVR TopShelf` are the tvOS Top Shelf
extensions, built as part of their app scheme.)

### Running the App

1. Open `NexusPVR.xcodeproj` in Xcode
2. Select scheme (NextPVR for StreamClient - For NextPVR, or Dispatcharr for StreamClient)
3. Select target (iOS, tvOS, or macOS)
4. Build and run (Cmd+R)

Note: MPV framework must be properly linked for video playback.

## Dependencies

- **Xcode project**: `NexusPVR.xcodeproj` is checked in and uses synchronized
  folder groups, so a new Swift file placed in an existing source folder is
  picked up automatically — no need to edit `project.pbxproj`.
- **libmpv**: Video playback framework (compiled for each platform)
- **Swift Package Manager**: Any additional packages via SPM

## Architecture Decisions

### MVVM + Environment Objects
- View models use `@MainActor` and `ObservableObject` for UI state
- `NextPVRClient` and `AppState` are injected via `.environmentObject()` for global access
- This pattern allows testing view models independently from SwiftUI views

### @Observable vs @ObservableObject
- Use `@ObservableObject` for view models that need Combine publishers
- Consider `@Observable` for simpler state management in SwiftUI views
- Current view models use `@ObservableObject` (GuideViewModel, LiveTVViewModel, etc.)

## Common Development Workflows

### Adding a New Feature
1. Create feature folder in `Features/` if needed
2. Add models in `Core/Models/`
3. Add API methods in `NextPVRClient.swift` if backend calls needed
4. Create ViewModel with `@MainActor @ObservableObject`
5. Create SwiftUI views
6. Add navigation entry in `NavigationRouter.swift`
7. Build and test on all platforms

### Adding a New API Endpoint
1. Add method to `NextPVRClient.swift` using async/await
2. Create response model in `Core/Models/Session.swift` if needed
3. Update view models to call the new method
4. Handle errors consistently with existing patterns

### Unit testing
- Unit tests for all ViewModels
- UI tests for critical user flows
- Use Swift Testing framework (@Test, #expect)
- Minimum 80% code coverage for business logic

#### DO NOT
- Use deprecated APIs (UIKit when SwiftUI suffices)
- Create massive monolithic views
- Use force unwrapping (!) without justification
- Ignore Swift 6 concurrency warnings

### Debugging
- Use `#if DEBUG` for debug-only code (logging, test data)
- MPV player logs to console - useful for playback issues
- Enable network logging in Xcode to inspect API calls

## Coding Standards

### Swift Style
- Use Swift 6 strict concurrency
- Prefer `@Observable` over `ObservableObject`
- Use `async/await` for all async operations
- Follow Apple's Swift API Design Guidelines
- Use `guard` for early exits
- Prefer value types (structs) over reference types (classes)

### SwiftUI Patterns
- Extract views when they exceed 100 lines
- Use `@State` for local view state only
- Use `@Environment` for dependency injection
- Prefer `NavigationStack` over deprecated `NavigationView`
- Use `@Bindable` for bindings to @Observable objects

### Navigation Pattern
```swift
// Use NavigationStack with type-safe routing
enum Route: Hashable {
    case detail(Item)
    case settings
}

NavigationStack(path: $router.path) {
    ContentView()
        .navigationDestination(for: Route.self) { route in
            // Handle routing
        }
}
```

### Error handling
```swift
// Always use typed errors
enum AppError: LocalizedError {
    case networkError(underlying: Error)
    case validationError(message: String)
    
    var errorDescription: String? {
        switch self {
        case .networkError(let error): return error.localizedDescription
        case .validationError(let msg): return msg
        }
    }
}
```
