//
//  ActionRunner.swift
//  PVR Client
//
//  A view model that runs actions and has the page say what went wrong
//

import Foundation

@MainActor
protocol ActionRunner: AnyObject {
    /// For `.errorAlert`.
    var actionError: String? { get set }
}

extension ActionRunner {
    func perform(_ action: @escaping (Self) async throws -> Void) {
        Task {
            do {
                try await action(self)
            } catch {
                actionError = error.localizedDescription
            }
        }
    }
}
