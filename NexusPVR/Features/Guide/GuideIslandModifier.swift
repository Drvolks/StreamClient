//
//  GuideIslandModifier.swift
//  PVR Client
//
//  Runs the guide edge to edge on an iPhone, except on the side the Dynamic
//  Island is on (#176)
//

#if os(iOS)
import SwiftUI
import UIKit

struct GuideIslandModifier: ViewModifier {
    /// What the pinned channel column has to step over: the scroll view still
    /// reaches under an island on the left.
    @Binding var leadingSafeArea: CGFloat

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var island = IslandInsets()
    private let isPhone = UIDevice.current.userInterfaceIdiom == .phone

    func body(content: Content) -> some View {
        content
            // A scroll view keeps drawing into the safe area next to it, so it
            // is clipped to its own width; the clip is stretched vertically to
            // leave the rows under the bars alone.
            .clipShape(Rectangle().scale(x: isPhone ? 1 : 20, y: 20))
            .padding(.leading, island.left)
            .padding(.trailing, island.right)
            .ignoresSafeArea(.container, edges: isPhone ? .horizontal : [])
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.leading } action: {
                if !isPhone { leadingSafeArea = $0 }
            }
            .onAppear(perform: update)
            .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
                update()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                update()
            }
            .onChange(of: horizontalSizeClass, update)
            .onChange(of: verticalSizeClass, update)
    }

    /// A turn reports stale insets for a short while, longer from one
    /// landscape straight to the other.
    private func update() {
        guard isPhone else { return }
        for delay in [0, 0.12, 0.28, 0.6] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                island = .current
                leadingSafeArea = island.left
            }
        }
    }
}
#endif
