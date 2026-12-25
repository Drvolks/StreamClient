//
//  Concurrency+Extensions.swift
//  PVR Client
//
//  Helpers for concurrent work and timing
//

import Foundation

extension Sequence where Element: Sendable {
    /// Runs `transform` on every element, at most `limit` at a time, and
    /// returns the results in the order they finish.
    nonisolated func concurrentMap<Output: Sendable>(
        limit: Int,
        _ transform: @escaping @Sendable (Element) async -> Output
    ) async -> [Output] {
        await withTaskGroup(of: Output.self) { group in
            var results: [Output] = []
            for (index, element) in enumerated() {
                if index >= limit, let result = await group.next() { results.append(result) }
                group.addTask { await transform(element) }
            }
            for await result in group { results.append(result) }
            return results
        }
    }
}

/// Milliseconds since `start`, for the log.
nonisolated func milliseconds(since start: CFAbsoluteTime) -> Int {
    Int((CFAbsoluteTimeGetCurrent() - start) * 1000)
}
