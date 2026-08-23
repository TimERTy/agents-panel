import Foundation

struct LiteLLMKeyInfo {
    var spend: Double?
    var maxBudget: Double?
    var budgetResetAt: Date?
}

struct LiteLLMDailyModelUsage {
    let model: String
    let totalTokens: Int
    let spend: Double
}

struct LiteLLMDaySummary {
    let day: String
    var totalTokens: Int
    var totalSpend: Double
    var models: [LiteLLMDailyModelUsage]
}

enum LiteLLMClient {
    enum LiteLLMError: LocalizedError {
        case badStatus(Int)
        case badResponse

        var errorDescription: String? {
            switch self {
            case .badStatus(let code): return "LiteLLM request failed (HTTP \(code))."
            case .badResponse: return "Unexpected response from LiteLLM proxy."
            }
        }
    }

    static func fetchKeyInfo(baseURL: URL, apiKey: String) async throws -> LiteLLMKeyInfo {
        var request = URLRequest(url: baseURL.appendingPathComponent("key/info"))
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response)

        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw LiteLLMError.badResponse
        }
        let info = (obj["info"] as? [String: Any]) ?? obj

        var resetAt: Date?
        if let resetString = info["budget_reset_at"] as? String {
            resetAt = ISO8601DateFormatter().date(from: resetString)
        }

        return LiteLLMKeyInfo(
            spend: doubleFromAny(info["spend"]),
            maxBudget: doubleFromAny(info["max_budget"]),
            budgetResetAt: resetAt
        )
    }

    static func fetchDailyActivity(baseURL: URL, apiKey: String, days: Int) async throws -> [LiteLLMDaySummary] {
        let calendar = Calendar.current
        let end = Date()
        let start = calendar.date(byAdding: .day, value: -(days - 1), to: end) ?? end

        let dayFormatter = DateFormatter()
        dayFormatter.dateFormat = "yyyy-MM-dd"

        var components = URLComponents(url: baseURL.appendingPathComponent("user/daily/activity"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "start_date", value: dayFormatter.string(from: start)),
            URLQueryItem(name: "end_date", value: dayFormatter.string(from: end))
        ]

        var request = URLRequest(url: components.url!)
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response)

        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = obj["results"] as? [[String: Any]] else {
            return []
        }

        return results.compactMap { entry -> LiteLLMDaySummary? in
            guard let date = entry["date"] as? String else { return nil }
            let breakdown = entry["breakdown"] as? [String: Any]
            let modelsDict = breakdown?["models"] as? [String: Any] ?? [:]

            var models: [LiteLLMDailyModelUsage] = []
            var dayTokens = 0
            var daySpend = 0.0

            for (modelName, value) in modelsDict {
                guard let modelInfo = value as? [String: Any] else { continue }
                let prompt = intFromAny(modelInfo["prompt_tokens"]) ?? 0
                let completion = intFromAny(modelInfo["completion_tokens"]) ?? 0
                let total = intFromAny(modelInfo["total_tokens"]) ?? (prompt + completion)
                let spend = doubleFromAny(modelInfo["spend"]) ?? 0

                dayTokens += total
                daySpend += spend
                models.append(LiteLLMDailyModelUsage(model: modelName, totalTokens: total, spend: spend))
            }

            return LiteLLMDaySummary(day: date, totalTokens: dayTokens, totalSpend: daySpend, models: models)
        }.sorted { $0.day < $1.day }
    }

    private static func validate(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw LiteLLMError.badStatus((response as? HTTPURLResponse)?.statusCode ?? -1)
        }
    }

    private static func intFromAny(_ value: Any?) -> Int? {
        if let n = value as? Int { return n }
        if let d = value as? Double { return Int(d) }
        return nil
    }

    private static func doubleFromAny(_ value: Any?) -> Double? {
        if let d = value as? Double { return d }
        if let n = value as? Int { return Double(n) }
        return nil
    }
}
