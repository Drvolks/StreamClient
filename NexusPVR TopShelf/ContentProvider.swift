//
//  ContentProvider.swift
//  PVR Client
//
//  Provides recent recordings and live programs for the tvOS Top Shelf
//  of both apps.
//

import TVServices
import UIKit

class ContentProvider: TVTopShelfContentProvider {

    #if DISPATCHERPVR
    private let urlScheme = "dispatcharr"
    #else
    private let urlScheme = "nexuspvr"
    #endif
    private let maxItems = 4

    /// Store rendered tile images in the App Group shared container so the
    /// system process that renders Top Shelf tiles can read them.
    private lazy var cacheDir: URL = {
        let groupID = ServerConfig.appGroupSuite
        let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("Library/Caches/topshelf_images", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    override func loadTopShelfContent() async -> (any TVTopShelfContent)? {
        let config = ServerConfig.loadFromAppGroup()
        guard config.isConfigured else { return nil }

        let prefs = UserPreferences.loadFromAppGroup()

        // Tier 1: Recent recordings — skipped when recording features are hidden
        let recordings = prefs.hideRecordings ? [] : await RecordingFetcher.fetchRecentRecordings(config: config, limit: maxItems)
        var items = recordings.map(makeRecordingItem)
        var usedChannelIds = Set(recordings.compactMap(\.channelId))

        func fill(_ fetch: (_ used: Set<Int>, _ needed: Int) async -> [TopShelfProgram]) async {
            guard items.count < maxItems else { return }
            let programs = await fetch(usedChannelIds, maxItems - items.count)
            items += programs.map(makeLiveItem)
            usedChannelIds.formUnion(programs.map(\.channelId))
        }
        // Tier 2: Topic-matched live programs
        await fill {
            await LiveProgramFetcher.fetchCurrentByKeywords(config: config, keywords: prefs.keywords, excludeChannelIds: $0, limit: $1)
        }
        // Tier 3: Recently watched channels
        await fill {
            await LiveProgramFetcher.fetchCurrentForChannels(
                config: config, channelIds: WatchHistory.loadFromAppGroup().recentChannels.map(\.channelId),
                excludeChannelIds: $0, limit: $1
            )
        }

        guard !items.isEmpty else { return nil }

        let section = TVTopShelfItemCollection(items: items)
        section.title = items.count == recordings.count ? "Recent Recordings" : "Recommended"
        return TVTopShelfSectionedContent(sections: [section])
    }

    // MARK: - Item Builders

    private func makeRecordingItem(_ recording: Recording) -> TVTopShelfSectionedItem {
        makeItem(
            identifier: "rec-\(recording.id)", title: recording.cleanName, link: "recording/\(recording.id)", icon: "play.rectangle.fill",
            subtitle: recording.startDate.map { $0.formatted(date: .abbreviated, time: .shortened) }
        )
    }

    private func makeLiveItem(_ program: TopShelfProgram) -> TVTopShelfSectionedItem {
        makeItem(
            identifier: "live-\(program.channelId)", title: EPGTitleMarkers.clean(program.programName),
            link: "channel/\(program.channelId)", icon: "tv", subtitle: "LIVE · \(program.channelName)", isLive: true
        )
    }

    private func makeItem(
        identifier: String, title: String, link: String, icon: String, subtitle: String?, isLive: Bool = false
    ) -> TVTopShelfSectionedItem {
        let item = TVTopShelfSectionedItem(identifier: identifier)
        item.title = title
        item.imageShape = .hdtv
        if let playURL = URL(string: "\(urlScheme)://\(link)") {
            item.playAction = TVTopShelfAction(url: playURL)
            item.displayAction = TVTopShelfAction(url: playURL)
        }

        let size = CGSize(width: 548, height: 308)
        let imageURL = cacheDir.appendingPathComponent(identifier.replacingOccurrences(of: "-", with: "_") + ".png")
        let data = UIGraphicsImageRenderer(size: size).pngData { context in
            let ctx = context.cgContext
            drawTileBackground(in: ctx, size: size)
            drawIcon(icon, size: size)
            drawText(title, font: .systemFont(ofSize: 22, weight: .semibold), color: TileColors.textPrimary,
                     maxLines: 2, y: size.height * 0.55, size: size)
            if let subtitle {
                drawText(subtitle, font: .systemFont(ofSize: 16, weight: .regular), color: TileColors.textSecondary,
                         maxLines: 1, y: size.height * 0.82, size: size)
            }
            if isLive {
                ctx.setFillColor(TileColors.liveRed.cgColor)
                ctx.fillEllipse(in: CGRect(x: 16, y: 16, width: 10, height: 10))
            }
        }
        try? data.write(to: imageURL)
        item.setImageURL(imageURL, for: .screenScale1x)
        item.setImageURL(imageURL, for: .screenScale2x)
        return item
    }

    // MARK: - Drawing

    private func drawTileBackground(in ctx: CGContext, size: CGSize) {
        let rect = CGRect(origin: .zero, size: size)
        let path = UIBezierPath(roundedRect: rect, cornerRadius: 16)
        path.addClip()

        let colors = [TileColors.surfaceElevated.cgColor, TileColors.background.cgColor]
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(gradient, start: CGPoint(x: size.width / 2, y: 0), end: CGPoint(x: size.width / 2, y: size.height), options: [])
        }
    }

    private func drawIcon(_ symbolName: String, size: CGSize) {
        if let image = UIImage(systemName: symbolName, withConfiguration: UIImage.SymbolConfiguration(pointSize: 80, weight: .regular)) {
            let tinted = image.withTintColor(TileColors.accent.withAlphaComponent(0.7), renderingMode: .alwaysOriginal)
            tinted.draw(in: CGRect(
                x: (size.width - tinted.size.width) / 2,
                y: size.height * 0.15,
                width: tinted.size.width,
                height: tinted.size.height
            ))
        }
    }

    private func drawText(_ text: String, font: UIFont, color: UIColor, maxLines: CGFloat, y: CGFloat, size: CGSize) {
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .center
        paragraphStyle.lineBreakMode = .byWordWrapping
        let inset: CGFloat = 48
        let frame = CGRect(x: inset, y: y, width: size.width - inset * 2, height: ceil(font.lineHeight) * maxLines + ceil(font.leading))
        NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: paragraphStyle])
            .draw(with: frame, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], context: nil)
    }
}
