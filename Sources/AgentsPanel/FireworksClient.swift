import Foundation

struct FireworksUsageRecord {
    let day: String
    let model: String
    let promptTokens: Int
    let completionTokens: Int
}

// The Fireworks billingUsage:query response shape isn't fully documented publicly
// (only field names inside each record are confirmed: startTime, endTime, group,
// promptTokens, completionTokens — as JSON strings). This parses defensively and
// throws a clear error if the response doesn't match any known wrapper shape,
// rather than silently reporting empty usage.
enum FireworksClient {
    enum FireworksError: LocalizedError {
        case badStatus(Int)
        case unexpectedShape

        var errorDescription: String? {
            switch self {
            case .badStatus(let code):
                return "Fireworks request failed (HTTP \(code))."
            case .unexpectedShape:
                return "Unrecognized Fireworks response shape (their billing API schema is only partially documented)."
            }
        }
    }

    static func fetchDailyModelUsage(accountId: String, apiKey: String, days: Int) async throws -> [FireworksUsageRecord] {
        let calendar = Calendar.current
        let end = Date()
        let start = calendar.date(byAdding: .day, value: -days, to: end) ?? end

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]

        let url = URL(string: "https://api.fireworks.ai/v1/accounts/\(accountId)/billingUsage:query")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "startTime": iso.string(from: start),
            "endTime": iso.string(from: end),
            "groupBy": ["model_name", "day"]
        ])

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw FireworksError.badStatus((response as? HTTPURLResponse)?.statusCode ?? -1)
        }

        let rows = try extractRows(from: data)
        guard !rows.isEmpty else {
            throw FireworksError.unexpectedShape
        }

        let dayFormatter = DateFormatter()
        dayFormatter.dateFormat = "yyyy-MM-dd"
        let isoFraction = ISO8601DateFormatter()
        isoFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        return rows.compactMap { row -> FireworksUsageRecord? in
            guard let startString = row["startTime"] as? String else { return nil }
            let startDate = iso.date(from: startString) ?? isoFraction.date(from: startString)
            guard let startDate else { return nil }

            let group = row["group"] as? [String: Any]
            let model = (group?["model_name"] as? String) ?? (row["model_name"] as? String) ?? "unknown"

            return FireworksUsageRecord(
                day: dayFormatter.string(from: startDate),
                model: model,
                promptTokens: intFromAny(row["promptTokens"]) ?? 0,
                completionTokens: intFromAny(row["completionTokens"]) ?? 0
            )
        }
    }

    private static func extractRows(from data: Data) throws -> [[String: Any]] {
        let parsed = try JSONSerialization.jsonObject(with: data)

        if let array = parsed as? [[String: Any]] {
            return array
        }

        guard let obj = parsed as? [String: Any] else {
            throw FireworksError.unexpectedShape
        }

        for key in ["usage", "entries", "data", "results", "records", "rows", "billingUsage"] {
            if let array = obj[key] as? [[String: Any]] {
                return array
            }
        }

        return []
    }

    private static func intFromAny(_ value: Any?) -> Int? {
        if let s = value as? String { return Int(s) }
        if let n = value as? Int { return n }
        if let d = value as? Double { return Int(d) }
        return nil
    }
}
