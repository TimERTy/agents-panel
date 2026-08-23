import Foundation

enum CodexLogParser {
    private static let sessionsDirs = [
        (NSHomeDirectory() as NSString).appendingPathComponent(".codex/sessions"),
        (NSHomeDirectory() as NSString).appendingPathComponent(".codex/archived_sessions")
    ]

    static func hasAnySessions() -> Bool {
        !jsonlFiles().isEmpty
    }

    static func aggregateLastDays(_ days: Int = 7) -> (daily: [DaySummary], models: [ModelSummary]) {
        let cutoff = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? Date.distantPast
        var dailyTotals: [String: Int] = [:]
        var modelTotals: [String: Int] = [:]

        let dayFormatter = DateFormatter()
        dayFormatter.dateFormat = "yyyy-MM-dd"

        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let isoFormatterNoFraction = ISO8601DateFormatter()
        isoFormatterNoFraction.formatOptions = [.withInternetDateTime]

        for fileURL in jsonlFiles() {
            guard let data = FileManager.default.contents(atPath: fileURL.path),
                  let content = String(data: data, encoding: .utf8) else {
                continue
            }

            var currentModel = "unknown"

            for line in content.split(separator: "\n") {
                guard let lineData = line.data(using: .utf8),
                      let obj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                      let type = obj["type"] as? String else {
                    continue
                }

                if type == "turn_context" {
                    if let payload = obj["payload"] as? [String: Any], let model = payload["model"] as? String {
                        currentModel = model
                    }
                    continue
                }

                guard type == "event_msg",
                      let payload = obj["payload"] as? [String: Any],
                      payload["type"] as? String == "token_count",
                      let info = payload["info"] as? [String: Any],
                      let timestampString = obj["timestamp"] as? String else {
                    continue
                }

                let timestamp = isoFormatter.date(from: timestampString) ?? isoFormatterNoFraction.date(from: timestampString)
                guard let date = timestamp, date >= cutoff else { continue }

                // Use the per-turn delta, not the cumulative total_token_usage, to avoid
                // massively overcounting (each event otherwise restates the session's running total).
                guard let usage = (info["last_token_usage"] as? [String: Any]) ?? (info["total_token_usage"] as? [String: Any]) else {
                    continue
                }

                let input = usage["input_tokens"] as? Int ?? 0
                let cached = usage["cached_input_tokens"] as? Int ?? 0
                let output = usage["output_tokens"] as? Int ?? 0
                let reasoning = usage["reasoning_output_tokens"] as? Int ?? 0
                let total = usage["total_tokens"] as? Int ?? (input + cached + output + reasoning)
                guard total > 0 else { continue }

                let dayKey = dayFormatter.string(from: date)
                dailyTotals[dayKey, default: 0] += total
                modelTotals[currentModel, default: 0] += total
            }
        }

        let daily = dailyTotals
            .map { DaySummary(day: $0.key, totalTokens: $0.value) }
            .sorted { $0.day < $1.day }
        let models = modelTotals
            .map { ModelSummary(model: $0.key, totalTokens: $0.value) }
            .sorted { $0.totalTokens > $1.totalTokens }

        return (daily, models)
    }

    private static func jsonlFiles() -> [URL] {
        let fileManager = FileManager.default
        var results: [URL] = []
        for dir in sessionsDirs {
            guard let enumerator = fileManager.enumerator(
                at: URL(fileURLWithPath: dir),
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ) else {
                continue
            }
            for case let url as URL in enumerator where url.pathExtension == "jsonl" {
                results.append(url)
            }
        }
        return results
    }
}
