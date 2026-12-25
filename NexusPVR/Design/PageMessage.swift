//
//  PageMessage.swift
//  PVR Client
//
//  Fills a page that has nothing to list: loading, empty or in error
//

import SwiftUI

struct PageMessage: View {
    /// Nil shows a spinner.
    var systemImage: String?
    var tint: Color = Theme.textTertiary
    let title: String
    var detail: String?
    var actionTitle = "Try Again"
    var action: (() -> Void)?

    static func loading(_ title: String, tint: Color = Theme.accent) -> PageMessage {
        PageMessage(tint: tint, title: title)
    }

    static func error(_ title: String, detail: String, retry: (() -> Void)? = nil) -> PageMessage {
        PageMessage(
            systemImage: "exclamationmark.triangle", tint: Theme.warning,
            title: title, detail: detail, action: retry
        )
    }

    var body: some View {
        VStack(spacing: Theme.spacingMD) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 48))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.headline)
                    .foregroundStyle(Theme.textPrimary)
            } else {
                ProgressView()
                    .scaleEffect(1.5)
                    .tint(tint)
                Text(title)
                    .foregroundStyle(Theme.textSecondary)
            }
            if let detail {
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
            }
            if let action {
                Button(actionTitle, action: action)
                    .buttonStyle(AccentButtonStyle())
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
