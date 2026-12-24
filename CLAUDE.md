# CLAUDE.md - StreamClient

Client de streaming PVR en SwiftUI (iOS, iPadOS, tvOS, macOS). Deux apps dans `NexusPVR.xcodeproj` : le scheme `NextPVR`
(« StreamClient - For NextPVR ») et le scheme `Dispatcharr` (« StreamClient », code sous `#if DISPATCHERPVR`).
Cibles minimales : iOS 18, tvOS 18, macOS 15.

## Compiler et tester

Les builds se font en local, sur l'instance T3 du Mac Studio, dans le sandbox Safehouse.

- Copier d'abord `Configs/Secret.xcconfig` (hors git, absent des worktrees) depuis
  `/Users/jfdufour/Safehouse-t3/t3/projects/StreamClient/Configs/Secret.xcconfig`. S'il y manque aussi, l'original est
  `/Users/jfdufour/Safehouse-t3/t3/userdata/attachments/78354322-8f47-4f95-a69e-65cfa81b4e0f-706bdb57-ca31-4626-be3a-8c7353166a2b-xcconfig.xcconfig`.
- Passer `SPM_NO_SANDBOX` (ci-dessous) à **chaque** `xcodebuild` qui résout des paquets, sinon
  `sandbox-exec: sandbox_apply: Operation not permitted`.

```sh
SPM_NO_SANDBOX=(-IDEPackageSupportDisableManifestSandbox=1 -IDEPackageSupportDisablePluginExecutionSandbox=1)
xcodebuild build -project NexusPVR.xcodeproj -scheme Dispatcharr \
  -destination 'generic/platform=iOS Simulator' "${SPM_NO_SANDBOX[@]}"   # tvOS : 'generic/platform=tvOS'
xcodebuild test -project NexusPVR.xcodeproj -scheme NextPVR \
  -destination 'platform=iOS Simulator,name=<simulateur de xcrun simctl list devices available>' \
  "${SPM_NO_SANDBOX[@]}"   # -only-testing:NexusPVRTests/<Suite> pour une seule suite
```

- Les tests demandent un simulateur iOS 26.2 ou plus. `run_tests.sh` ne passe pas les options du sandbox : lancer `xcodebuild`.
- Compiler les deux schemes pour du code commun, et tvOS quand un changement touche `#if os(tvOS)`. Quand l'interface change,
  tester sur iPhone et sur iPad.
- `NexusPVRTests` et `NexusPVRUITests` s'exécutent dans l'app NextPVR, même avec le scheme `Dispatcharr` : le code
  `#if DISPATCHERPVR` est compilé mais jamais testé. Garder la logique à tester hors de ce `#if`.
- Ne pas lancer l'app macOS avec `--demo-mode`, tests d'interface compris : elle enregistre un serveur « demo » par-dessus le
  vrai et le synchronise à iCloud. `scripts/capture_screenshots.py` compile une app à part pour cela. Les arguments
  `--demo-*` qui ouvrent une page précise sont dans `AppState.applyDemoPageArguments`.

## Code rules

- Every struct and enum goes in its own Swift file.
- New files under `NexusPVR/` join both apps automatically. The two Top Shelf targets only get the files listed in
  `project.pbxproj` (`membershipExceptions`, one list per target): add a file there when a listed one needs it.
- View models are `@MainActor` `ObservableObject`s. All styling goes through `Theme.*`.
- Write tests with Swift Testing: unit tests for every view model (80% coverage of business logic), UI tests for critical flows.
- No deprecated APIs, no UIKit where SwiftUI suffices, no unjustified force unwrapping, no ignored Swift 6 concurrency
  warnings, no massive views.

## Pitfalls

### Servers and data
- An older Dispatcharr answers unknown API routes with a 200 and the web app's HTML. Never take a 200 as proof that an endpoint
  exists: check the JSON body, or expect a specific error (see `DispatcharrGridWindow.probeURL`, `DispatcharrHLS.probeURL`).
- Never probe a Dispatcharr live URL that may answer MPEG-TS: closing it can tear the channel down for everyone.
- Never persist a program id when `DispatcharrProgram.idWasSynthetic`: it is a hash that changes at every launch.
- Dispatcharr stores no playback position. `RecordingPositionStore`, `VODProgressStore` and `TopicKeywordStore` hold the data and
  merge per entry, newest wins, through iCloud and the server's app data. Record a reset or removal as an entry (position 0,
  `removed`), never delete it: another device would bring the old value back. Round dates with `wholeMilliseconds`, and save
  what was merged in from the server with `announcing: false`.
- Edit topics with `TopicKeywordStore.edit`, never through `UserPreferences.keywords`, a mirror that gets overwritten.
- Code that rebuilds a `Program` must carry `flaggedNew` / `flaggedLive` over, or the NEW / LIVE badges disappear.
- Build URLs from the client's `baseURL` at each request, never from `config.baseURL` or a cached copy: the custom host depends
  on the current network. Resolve VOD images with `vodImageURL(_:)`.
- A server may ignore `Range` and send a whole recording: read file probes through `RecordingsViewModel.fetchCapped`, two at a
  time at most. Unbounded probes crashed an iPad with 2,400 recordings.
- Anything logged or shared goes through `LogRedactor`; mpv echoes the `Authorization` header in its own log.

### Player
- MPVKit is our fork, and the app relies on its patches (`vo=pixelbuffer`, token renewal during playback, tvOS audio): don't
  switch to upstream.
- `AppState.playStream` callers must pass the id of what they play (`channelId`, `recordingId`, `vodId`, `downloadId`,
  `catchupProgram`), and `fromBeginning: true` to start over. Otherwise whatever is already playing may just go on.
- SwiftUI takes the old `PlayerView` apart after it has built the new one. Cleanup in `onDisappear` must go through
  `PlayerDeparture.resolve`, or it stops the next playback.
- Read mpv statistics off the main thread, as `videoStats()` does. With `vo=pixelbuffer`, `vo-delayed-frame-count`,
  `mistimed-frame-count`, `decoder-frame-drop-count` and `display-fps` never report anything.

### Layout
- tvOS: present detail pages with `detailCover`, never a plain `fullScreenCover`. `TVDetailCoverGate` holds the player back until
  they are gone; otherwise dismissing the page closes the player with it.
- tvOS: the remote only scrolls by moving focus, so long text must be split into focusable blocks.
- A landscape iPhone reports the same safe-area inset on both sides: full-bleed layouts use `IslandInsets.current`.

## Release (TestFlight d'App Store Connect)

StreamClient publie sur le **vrai TestFlight d'App Store Connect**, pas sur le TestFlight maison : ni jeton
`testflight-upload`, ni Sparkle, ni notes de version automatiques.

Lancer `./archive-all.sh` sur l'instance T3 du Mac Studio, depuis le checkout principal
(`/Users/jfdufour/Safehouse-t3/t3/projects/StreamClient`) sur `main`, une fois tout committé et poussé. Options :
`--schemes NextPVR,Dispatcharr`, `--platforms iOS,tvOS,macOS` (tout par défaut). Le script fait `git pull`, archive, exporte,
envoie, puis pousse le tag `build-<N>`.

- N est le nombre de commits de `HEAD`, propre à StreamClient : ne pas l'aligner sur le TestFlight maison. App Store Connect
  refuse un numéro déjà envoyé. Si le script échoue avant l'envoi, le relancer sans committer entre-temps.
- `ExportOptions.plist` et `Configs/Secret.xcconfig` (hors git) doivent être dans le checkout principal. Le premier contient
  `method` = `app-store-connect`, `signingStyle` = `automatic` et `teamID` = l'équipe du second.
- Identités de signature : seulement dans `~/Applications/Safehouse/signing/keychain/agent.keychain-db` (le sandbox n'ouvre pas
  le trousseau de session). Clé App Store Connect : `ASC_KEY_ID`, `ASC_ISSUER_ID` et `ASC_KEY_PATH`, déjà dans l'environnement,
  avec le fichier `AuthKey_<id>.p8` sous `~/Applications/Safehouse/signing/asc/`.
- Vérifier une identité en signant un fichier (`cp /bin/echo t && codesign -f --timestamp -s "Apple Distribution" t`), pas avec
  `security find-identity -v`, qui annonce « 0 valid identities » dans le sandbox.
- Si un secret, un droit ou un réglage du sandbox manque, ne pas le contourner : arrêter et demander à l'utilisateur.

Erreurs connues :

- `Invalid Pre-Release Train` / `CFBundleShortVersionString … must contain a higher version` à l'envoi : cette version est déjà
  approuvée. Augmenter `MARKETING_VERSION` dans `project.pbxproj` (toutes les occurrences des apps et des Top Shelf).
- `The specified keychain could not be found` (-25294), puis `No signing certificate "iOS Development"` à l'archivage : le
  certificat Apple Development manque dans le trousseau des agents. Faire révoquer sur le portail les certificats orphelins
  créés par Xcode pendant l'échec.
- `Cloud signing permission error` à l'export : la clé API n'a pas le rôle Admin.
- `A timestamp was expected but was not found` : le profil Safehouse bloque `com.apple.security.XPCTimeStampingService`.
- `Operation not permitted` sur `~/Library/Caches/com.apple.cds…` dans le journal `altool` : sans effet, l'envoi réussit.
- `Tag build-<N> already exists on a different commit` : le script refuse de retaguer. Si seul le push du tag échoue, le build est
  publié : `git push origin refs/tags/build-<N>`, sans relancer le script.

Après la publication :

- Chaque journal `altool` affiché par le script doit annoncer un envoi réussi et donner un Delivery UUID. Suivre le traitement
  avec `API_PRIVATE_KEYS_DIR="$(dirname "$ASC_KEY_PATH")" xcrun altool --build-status --delivery-id <uuid> --apiKey "$ASC_KEY_ID"
  --apiIssuer "$ASC_ISSUER_ID"`, sans avertissement de conformité bloquant.
- `git ls-remote --tags origin build-<N>` doit montrer le tag.
