//
//  DispatcherClient+SeriesRules.swift
//  DispatcherPVR
//
//  Series recordings, which Dispatcharr calls series rules
//

import Foundation

extension DispatcherClient {
    private static let seriesRulesPath = "/api/channels/series-rules/"

    func scheduleSeriesRecording(eventId: Int) async throws {
        try await scheduleSeriesRecording(eventId: eventId, mode: "new")
    }

    func scheduleSeriesRecording(eventId: Int, mode: String) async throws {
        guard !config.isDemoMode else { DemoDataProvider.scheduleSeriesRecording(eventId: eventId); return }

        let mode = mode.lowercased()
        guard mode == "new" || mode == "all" else {
            throw PVRClientError.apiError("Unsupported series mode '\(mode)'. Expected 'new' or 'all'.")
        }

        let program = try await fetchProgramDetails(eventId: eventId)
        let rawTitle = program.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = SeriesInfo.parse(name: rawTitle, subtitle: program.subTitle, desc: program.description)?.seriesName ?? rawTitle
        guard !title.isEmpty else {
            throw PVRClientError.apiError("Series rule requires a valid title")
        }
        let mappedTvgId = program.channel.flatMap { channelId in
            channelIndex.channelIdsByTvgId.first { $0.value.contains(channelId) }?.key
        }
        guard let tvgId = program.tvgId?.nonBlank ?? mappedTvgId?.nonEmpty else {
            throw PVRClientError.apiError("Series rule requires tvg_id for this channel")
        }

        let data = try await sendSeriesRule(DispatcharrSeriesRule(mode: mode, title: title, tvgId: tvgId))
        if let response = try? JSONDecoder().decode(DispatcharrSeriesRulesResponse.self, from: data), response.success == false {
            throw PVRClientError.apiError("Series rule was not created")
        }

        // Dispatcharr requires an evaluate pass to materialize matching scheduled recordings.
        let evaluation = try await evaluateSeriesRules(tvgId: tvgId)

        // In ALL mode, ensure at least the currently selected program is scheduled immediately.
        if mode == "all", evaluation?.createdRecordings != true {
            try await scheduleRecording(eventId: eventId)
        }
    }

    func cancelSeriesRecording(recurringId: Int) async throws {
        guard !config.isDemoMode else { DemoDataProvider.cancelSeriesRecording(recurringId: recurringId); return }

        if seriesRuleIndex[recurringId] == nil {
            // Refresh mapping once and retry cancellation by rule ID.
            _ = try? await getRecurringRecordings()
        }
        if let rule = seriesRuleIndex[recurringId] {
            try await deleteSeriesRule(rule)
        } else {
            // Last-resort fallback for legacy behavior
            try await cancelRecording(recordingId: recurringId)
        }
    }

    func getRecurringRecordings() async throws -> [RecurringRecording] {
        guard !config.isDemoMode else { return DemoDataProvider.recurringRecordings() }

        let response: DispatcharrSeriesRulesResponse = try await authenticatedRequest(connection.url(Self.seriesRulesPath))
        seriesRuleIndex.removeAll(keepingCapacity: true)

        return (response.rules ?? []).compactMap { rule in
            guard let title = rule.title?.nonBlank, let tvgId = rule.tvgId?.nonBlank else { return nil }
            let mode = (rule.mode ?? "new").lowercased()
            let recurringId = Self.syntheticSeriesRuleID(mode: mode, title: title, tvgId: tvgId)
            seriesRuleIndex[recurringId] = rule
            return RecurringRecording(
                id: recurringId,
                name: title,
                channelID: channelIndex.channelIdsByTvgId[tvgId]?.first,
                channel: nil,
                enabled: response.success ?? true
            )
        }
    }

    private func evaluateSeriesRules(tvgId: String) async throws -> DispatcharrSeriesRulesEvaluation? {
        let data = try await sendSeriesRule(DispatcharrSeriesRule(mode: nil, title: nil, tvgId: tvgId), to: "evaluate/")
        let evaluation = try? JSONDecoder().decode(DispatcharrSeriesRulesEvaluation.self, from: data)
        guard evaluation?.success != false else {
            throw PVRClientError.apiError("Series rule evaluation failed")
        }
        return evaluation
    }

    private func deleteSeriesRule(_ rule: DispatcharrSeriesRule) async throws {
        let rule = DispatcharrSeriesRule(mode: (rule.mode ?? "new").lowercased(), title: rule.title, tvgId: rule.tvgId)
        var lastError: Error?
        for (method, subpath) in [("DELETE", ""), ("POST", "delete/"), ("POST", "remove/")] {
            do {
                try await sendSeriesRule(rule, method: method, to: subpath)
                return
            } catch {
                lastError = error
                print("[Dispatcharr][SeriesRule][Error] \(method) \(Self.seriesRulesPath)\(subpath) error=\(error.localizedDescription)")
            }
        }
        throw lastError ?? PVRClientError.apiError("Failed to delete series rule")
    }

    @discardableResult
    private func sendSeriesRule(_ rule: DispatcharrSeriesRule, method: String = "POST", to subpath: String = "") async throws -> Data {
        let path = Self.seriesRulesPath + subpath
        let body = try JSONEncoder().encode(rule)
        print("[Dispatcharr][SeriesRule][Request] \(method) \(path) payload=\(Self.debugText(body))")
        let data = try await authenticatedRequestData(connection.url(path), method: method, body: body)
        print("[Dispatcharr][SeriesRule][Response] \(method) \(path) body=\(Self.debugText(data))")
        return data
    }

    private nonisolated static func debugText(_ data: Data) -> String {
        data.isEmpty ? "{}" : String(decoding: data, as: UTF8.self)
    }

    private nonisolated static func syntheticSeriesRuleID(mode: String, title: String, tvgId: String) -> Int {
        // Stable FNV-1a 32-bit hash for deterministic IDs across launches.
        let key = "\(mode.lowercased())|\(title.lowercased())|\(tvgId.lowercased())"
        var hash: UInt32 = 0x811C9DC5
        for byte in key.utf8 {
            hash ^= UInt32(byte)
            hash = hash &* 0x01000193
        }
        return Int(hash & 0x7FFF_FFFF)
    }
}
