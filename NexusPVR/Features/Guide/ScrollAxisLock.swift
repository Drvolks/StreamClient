//
//  ScrollAxisLock.swift
//  PVR Client
//
//  Keeps a scroll to the axis it started on: no diagonal scrolling
//

import SwiftUI

#if os(iOS)
import UIKit

/// Finds the scroll view it is in, to turn on its own lock.
struct ScrollAxisLock: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.isUserInteractionEnabled = false
        DispatchQueue.main.async {
            let ancestors = sequence(first: view as UIView, next: \.superview)
            let scrollView = ancestors.lazy.compactMap { $0 as? UIScrollView }.first
            scrollView?.isDirectionalLockEnabled = true
        }
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

extension View {
    /// For the content of a scroll view.
    func locksScrollAxis() -> some View {
        background(ScrollAxisLock())
    }
}
#elseif os(macOS)
import AppKit

/// Watches the scroll wheel while the view is on screen, and drops the events
/// that go across the axis the gesture started on: AppKit doesn't let their
/// deltas be changed.
struct ScrollAxisLock: ViewModifier {
    @State private var monitor: Any?
    @State private var lockedAxis: Axis?

    func body(content: Content) -> some View {
        content
            .onAppear {
                guard monitor == nil else { return }
                monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { filter($0) }
            }
            .onDisappear {
                if let monitor { NSEvent.removeMonitor(monitor) }
                monitor = nil
                lockedAxis = nil
            }
    }

    private func filter(_ event: NSEvent) -> NSEvent? {
        switch event.phase {
        case .began, .mayBegin:
            lockedAxis = nil
        case .ended, .cancelled:
            lockedAxis = nil
            return event
        default:
            break
        }
        let dx = abs(event.scrollingDeltaX), dy = abs(event.scrollingDeltaY)
        switch lockedAxis {
        case .horizontal: return dy > dx ? nil : event
        case .vertical: return dx > dy ? nil : event
        case nil:
            // Too small a move doesn't say which way it is going.
            if max(dx, dy) >= 0.5 { lockedAxis = dx > dy ? .horizontal : .vertical }
            return event
        }
    }
}

extension View {
    /// For the content of a scroll view.
    func locksScrollAxis() -> some View {
        modifier(ScrollAxisLock())
    }
}
#endif
