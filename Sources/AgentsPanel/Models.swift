import Foundation

enum AgentKind: String, CaseIterable, Identifiable {
    case claudeCode
    case codex
    case liteLLM
    case fireworks

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .claudeCode: return "Claude Code"
        case .codex: return "Codex"
        case .liteLLM: return "LiteLLM"
        case .fireworks: return "Fireworks"
        }
    }

    var symbolName: String {
        switch self {
        case .claudeCode: return "bolt.horizontal.circle.fill"
        case .codex: return "chevron.left.forwardslash.chevron.right"
        case .liteLLM: return "network"
        case .fireworks: return "flame.fill"
        }
    }
}

struct UsageWindow: Codable {
    let utilization: Double
    let resetsAt: Date?

    enum CodingKeys: String, CodingKey {
        case utilization
        case resetsAt = "resets_at"
    }
}

struct OAuthUsageResponse: Codable {
    let fiveHour: UsageWindow?
    let sevenDay: UsageWindow?
    let sevenDayOpus: UsageWindow?
    let sevenDaySonnet: UsageWindow?

    enum CodingKeys: String, CodingKey {
        case fiveHour = "five_hour"
        case sevenDay = "seven_day"
        case sevenDayOpus = "seven_day_opus"
        case sevenDaySonnet = "seven_day_sonnet"
    }
}

struct DaySummary: Identifiable {
    var id: String { day }
    let day: String
    var totalTokens: Int
    var totalSpendUSD: Double?
}

struct ModelSummary: Identifiable {
    var id: String { model }
    let model: String
    var totalTokens: Int
    var totalSpendUSD: Double?
}

struct AgentSnapshot {
    var fiveHourUtilization: Double?
    var fiveHourResetsAt: Date?
    var sevenDayUtilization: Double?
    var sevenDayResetsAt: Date?
    var sevenDaySonnetUtilization: Double?
    var sevenDayOpusUtilization: Double?

    var spendUSD: Double?
    var maxBudgetUSD: Double?
    var budgetResetAt: Date?

    var dailyTotals: [DaySummary] = []
    var modelTotals: [ModelSummary] = []

    var lastUpdated: Date?
    var errorMessage: String?
}
