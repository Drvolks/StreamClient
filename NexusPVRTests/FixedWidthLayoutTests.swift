//
//  FixedWidthLayoutTests.swift
//  PVR ClientTests
//
//  Cards and calendar blocks keep the width of their column, whatever they hold
//

#if os(iOS)
import SwiftUI
import Testing
@testable import NextPVR

@MainActor
struct FixedWidthLayoutTests {
    /// Laid out in a window, so that images load.
    private func width(of view: some View, inColumn column: CGFloat) async throws -> CGFloat {
        let host = UIHostingController(rootView: view)
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: column, height: 600)
        window.rootViewController = host
        window.isHidden = false
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(300))
        return host.sizeThatFits(in: CGSize(width: column, height: 600)).width
    }

    @Test("A calendar block with every badge stays in a week's column", arguments: [40, 90, 300])
    func calendarBlock(column: CGFloat) async throws {
        let block = CalendarBlock(
            program: .fixture(name: "ᴺᵉʷ Show ᴸᶦᵛᵉ", start: Date().addingTimeInterval(-600)),
            channel: Channel(id: 1, name: "A channel with a long name", number: 1),
            topicColor: .red, height: 90, isScheduled: true, isCatchupAvailable: true
        )
        #expect(try await width(of: block, inColumn: column) == column)
    }

    @Test("A wide picture doesn't stretch a poster card")
    func posterCard() async throws {
        let url = try #require(URL(string: "https://example.invalid/\(UUID().uuidString).png"))
        let wide = UIGraphicsImageRenderer(size: CGSize(width: 1600, height: 400)).image { $0.fill($0.format.bounds) }
        Dependencies.imageCache.setImage(wide, for: url, maxPixels: ImageDecoder.posterPixels)
        let card = PosterCard(title: "Show", meta: "1 recording", posterURL: url, identifier: "poster") {}
        #expect(try await width(of: card, inColumn: 150) == 150)
    }
}
#endif
