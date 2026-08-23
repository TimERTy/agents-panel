import Foundation

enum ClaudeLogParser {
    private static let claudeDir = (NSHomeDirectory() as NSString)
        .appendingPathComponent(".claude")
    private static let projectsDir = (claudeDir as NSString)
        .appendingPathComponent("projects")

    /// Claude Code is considered present if it has written local session logs, or if it
    /// has been installed/signed in (credentials or settings on disk) but not used yet.
    static func isAvailable() -> Bool {
        if !jsonlFiles().isEmpty { return true }
        let fileManager = FileManager.default
        for name in [".credentials.json", "settings.json"] {
            if fileManager.fileExists(atPath: (claudeDir as NSString).appendingPathComponent(name)) {
                return true
            }
        }
        return false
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
            guard let fileHandle = FileHandle(forReadingAtPath: fileURL.path) else { continue }
            defer { fileHandle.closeFile() }

            guard let data = try? fileHandle.readToEnd(), let content = String(data: data, encoding: .utf8) else {
                continue
            }

            for line in content.split(separator: "\n") {
                guard let lineData = line.data(using: .utf8),
                      let obj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                      let message = obj["message"] as? [String: Any],
                      let usage = message["usage"] as? [String: Any],
                      let timestampString = obj["timestamp"] as? String else {
                    continue
                }

                let timestamp = isoFormatter.date(from: timestampString) ?? isoFormatterNoFraction.date(from: timestampString)
                guard let date = timestamp, date >= cutoff else { continue }

                let inputTokens = usage["input_tokens"] as? Int ?? 0
                let outputTokens = usage["output_tokens"] as? Int ?? 0
                let cacheRead = usage["cache_read_input_tokens"] as? Int ?? 0
                let cacheCreate = usage["cache_creation_input_tokens"] as? Int ?? 0
                let total = inputTokens + outputTokens + cacheRead + cacheCreate
                guard total > 0 else { continue }

                let model = (message["model"] as? String) ?? "unknown"
                let dayKey = dayFormatter.string(from: date)

                dailyTotals[dayKey, default: 0] += total
                modelTotals[model, default: 0] += total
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
        guard let enumerator = fileManager.enumerator(
            at: URL(fileURLWithPath: projectsDir),
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var results: [URL] = []
        for case let url as URL in enumerator where url.pathExtension == "jsonl" {
            results.append(url)
        }
        return results
    }
}
