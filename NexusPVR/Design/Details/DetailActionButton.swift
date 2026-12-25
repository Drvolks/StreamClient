//
//  DetailActionButton.swift
//  PVR Client
//
//  A full-width action in a program's or recording's details. It shows that it
//  is running, then closes the details, or has them say what went wrong
//

import SwiftUI

struct DetailActionButton: View {
    /// Below the main action, only tvOS sets the others back.
    #if os(tvOS)
    static let isProminentBelowMain = false
    #else
    static let isProminentBelowMain = true
    #endif

    @Environment(\.dismiss) private var dismiss
    @Environment(\.detailError) private var detailError
    @State private var isRunning = false
    let title: String
    let systemImage: String
    var isProminent = true
    var role: ButtonRole?
    var closesDetails = true
    let action: () async throws -> Void

    init(
        _ title: String, systemImage: String, isProminent: Bool = true, role: ButtonRole? = nil,
        closesDetails: Bool = true, action: @escaping () async throws -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.isProminent = isProminent
        self.role = role
        self.closesDetails = closesDetails
        self.action = action
    }

    var body: some View {
        Button(role: role, action: run) {
            HStack {
                if isRunning {
                    ProgressView().tint(isProminent ? Theme.textOnAccent : Theme.textPrimary)
                } else {
                    Image(systemName: systemImage)
                }
                Text(title)
            }
            .frame(maxWidth: .infinity)
        }
        #if os(tvOS)
        .buttonStyle(TVDetailButtonStyle(isProminent: isProminent))
        #else
        .buttonStyle(AccentButtonStyle(isProminent: isProminent))
        #endif
    }

    /// The button isn't disabled meanwhile: on tvOS it would lose the focus.
    private func run() {
        guard !isRunning else { return }
        isRunning = true
        Task {
            defer { isRunning = false }
            do {
                try await action()
                if closesDetails { dismiss() }
            } catch {
                detailError.wrappedValue = error.localizedDescription
            }
        }
    }
}
