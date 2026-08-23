import Foundation
import Combine

@MainActor
final class UsageStore: ObservableObject {
    @Published var snapshots: [AgentKind: AgentSnapshot] = [:]
    @Published var selectedAgent: AgentKind
    @Published var isRefreshing = false

    private var timer: Timer?
    private let refreshInterval: TimeInterval = 15 * 60
    private let isMockMode = ProcessInfo.processInfo.environment["AGENTS_PANEL_MOCK"] == "1"

    init() {
        selectedAgent = .claudeCode
        selectedAgent = configuredAgents.first ?? .claudeCode
    }

    var configuredAgents: [AgentKind] {
        var agents: [AgentKind] = []
        if isMockMode || ClaudeLogParser.isAvailable() {
            agents.append(.claudeCode)
        }
        if isMockMode || CodexLogParser.hasAnySessions() {
            agents.append(.codex)
        }
        if isMockMode || LiteLLMCredentialsStore.isConfigured {
            agents.append(.liteLLM)
        }
        if isMockMode || FireworksCredentialsStore.isConfigured {
            agents.append(.fireworks)
        }
        return agents
    }

    func start() {
        if isMockMode {
            loadMockData()
            return
        }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: refreshInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    func refresh() {
        guard !isRefreshing else { return }
        if isMockMode {
            loadMockData()
            return
        }
        isRefreshing = true

        let agents = configuredAgents
        if !agents.contains(selectedAgent), let first = agents.first {
            selectedAgent = first
        }

        Task {
            if ClaudeLogParser.isAvailable() {
                await refreshClaudeCode()
            } else {
                snapshots[.claudeCode] = nil
            }

            if CodexLogParser.hasAnySessions() {
                await refreshCodex()
            } else {
                snapshots[.codex] = nil
            }

            if LiteLLMCredentialsStore.isConfigured {
                await refreshLiteLLM()
            } else {
                snapshots[.liteLLM] = nil
            }

            if FireworksCredentialsStore.isConfigured {
                await refreshFireworks()
            } else {
                snapshots[.fireworks] = nil
            }

            isRefreshing = false
        }
    }

    private func refreshClaudeCode() async {
        var snapshot = snapshots[.claudeCode] ?? AgentSnapshot()

        let (daily, models) = ClaudeLogParser.aggregateLastDays(7)
        snapshot.dailyTotals = daily
        snapshot.modelTotals = models

        guard let token = KeychainReader.readAccessToken() else {
            snapshot.errorMessage = "No Claude Code OAuth token found. Sign in with `claude` first."
            snapshots[.claudeCode] = snapshot
            return
        }

        do {
            let usage = try await AnthropicUsageClient.fetchUsage(accessToken: token)
            snapshot.fiveHourUtilization = usage.fiveHour?.utilization
            snapshot.fiveHourResetsAt = usage.fiveHour?.resetsAt
            snapshot.sevenDayUtilization = usage.sevenDay?.utilization
            snapshot.sevenDayResetsAt = usage.sevenDay?.resetsAt
            snapshot.sevenDaySonnetUtilization = usage.sevenDaySonnet?.utilization
            snapshot.sevenDayOpusUtilization = usage.sevenDayOpus?.utilization
            snapshot.errorMessage = nil
            snapshot.lastUpdated = Date()
        } catch {
            snapshot.errorMessage = error.localizedDescription
        }

        snapshots[.claudeCode] = snapshot
    }

    private func refreshLiteLLM() async {
        guard let baseURL = LiteLLMCredentialsStore.baseURL, let apiKey = LiteLLMCredentialsStore.apiKey else {
            return
        }

        var snapshot = snapshots[.liteLLM] ?? AgentSnapshot()

        do {
            let info = try await LiteLLMClient.fetchKeyInfo(baseURL: baseURL, apiKey: apiKey)
            snapshot.spendUSD = info.spend
            snapshot.maxBudgetUSD = info.maxBudget
            snapshot.budgetResetAt = info.budgetResetAt
        } catch {
            // Scoped virtual keys may not be able to self-read /key/info; budget meter just won't show.
        }

        do {
            let days = try await LiteLLMClient.fetchDailyActivity(baseURL: baseURL, apiKey: apiKey, days: 7)
            snapshot.dailyTotals = days.map { DaySummary(day: $0.day, totalTokens: $0.totalTokens, totalSpendUSD: $0.totalSpend) }

            var modelTotals: [String: (tokens: Int, spend: Double)] = [:]
            for day in days {
                for model in day.models {
                    modelTotals[model.model, default: (0, 0)].tokens += model.totalTokens
                    modelTotals[model.model, default: (0, 0)].spend += model.spend
                }
            }
            snapshot.modelTotals = modelTotals
                .map { ModelSummary(model: $0.key, totalTokens: $0.value.tokens, totalSpendUSD: $0.value.spend) }
                .sorted { $0.totalTokens > $1.totalTokens }

            snapshot.errorMessage = nil
            snapshot.lastUpdated = Date()
        } catch {
            snapshot.errorMessage = error.localizedDescription
        }

        snapshots[.liteLLM] = snapshot
    }

    private func refreshCodex() async {
        var snapshot = snapshots[.codex] ?? AgentSnapshot()

        let (daily, models) = CodexLogParser.aggregateLastDays(7)
        snapshot.dailyTotals = daily
        snapshot.modelTotals = models
        snapshot.errorMessage = (daily.isEmpty && models.isEmpty)
            ? "No recent Codex usage found. Codex has no rate-limit API, so only local token usage is shown."
            : nil
        snapshot.lastUpdated = Date()

        snapshots[.codex] = snapshot
    }

    private func refreshFireworks() async {
        guard let accountId = FireworksCredentialsStore.accountId, let apiKey = FireworksCredentialsStore.apiKey else {
            return
        }

        var snapshot = snapshots[.fireworks] ?? AgentSnapshot()

        do {
            let records = try await FireworksClient.fetchDailyModelUsage(accountId: accountId, apiKey: apiKey, days: 7)

            var dailyTotals: [String: Int] = [:]
            var modelTotals: [String: Int] = [:]
            for record in records {
                let total = record.promptTokens + record.completionTokens
                dailyTotals[record.day, default: 0] += total
                modelTotals[record.model, default: 0] += total
            }

            snapshot.dailyTotals = dailyTotals.map { DaySummary(day: $0.key, totalTokens: $0.value) }.sorted { $0.day < $1.day }
            snapshot.modelTotals = modelTotals.map { ModelSummary(model: $0.key, totalTokens: $0.value) }.sorted { $0.totalTokens > $1.totalTokens }
            snapshot.errorMessage = nil
            snapshot.lastUpdated = Date()
        } catch {
            snapshot.errorMessage = error.localizedDescription
        }

        snapshots[.fireworks] = snapshot
    }

    private func loadMockData() {
        let calendar = Calendar.current
        let dayFormatter = DateFormatter()
        dayFormatter.dateFormat = "yyyy-MM-dd"

        func lastDays(_ count: Int, _ tokensFor: (Int) -> Int) -> [DaySummary] {
            (0..<count).map { offset in
                let date = calendar.date(byAdding: .day, value: -offset, to: Date()) ?? Date()
                return DaySummary(day: dayFormatter.string(from: date), totalTokens: tokensFor(offset))
            }.reversed()
        }

        var claude = AgentSnapshot()
        claude.fiveHourUtilization = 42
        claude.fiveHourResetsAt = Date().addingTimeInterval(3 * 3600)
        claude.sevenDayUtilization = 18
        claude.sevenDayResetsAt = Date().addingTimeInterval(4 * 86400)
        claude.sevenDaySonnetUtilization = 22
        claude.dailyTotals = lastDays(7) { offset in [120_000, 340_000, 210_000, 500_000, 90_000, 610_000, 275_000][offset % 7] }
        claude.modelTotals = [
            ModelSummary(model: "claude-sonnet-5", totalTokens: 8_400_000, totalSpendUSD: nil),
            ModelSummary(model: "claude-opus-5", totalTokens: 1_200_000, totalSpendUSD: nil),
            ModelSummary(model: "claude-haiku-4-5", totalTokens: 300_000, totalSpendUSD: nil)
        ]
        claude.lastUpdated = Date()
        snapshots[.claudeCode] = claude

        var lite = AgentSnapshot()
        lite.spendUSD = 34.87
        lite.maxBudgetUSD = 100
        lite.budgetResetAt = calendar.date(byAdding: .day, value: 12, to: Date())
        lite.dailyTotals = lastDays(7) { offset in [40_000, 65_000, 30_000, 90_000, 20_000, 110_000, 55_000][offset % 7] }
            .map { DaySummary(day: $0.day, totalTokens: $0.totalTokens, totalSpendUSD: Double($0.totalTokens) * 0.000008) }
        lite.modelTotals = [
            ModelSummary(model: "gpt-4o-mini", totalTokens: 260_000, totalSpendUSD: 4.90),
            ModelSummary(model: "azure/gpt-4o", totalTokens: 95_000, totalSpendUSD: 18.20),
            ModelSummary(model: "gemini-1.5-pro", totalTokens: 55_000, totalSpendUSD: 11.77)
        ]
        lite.lastUpdated = Date()
        snapshots[.liteLLM] = lite

        var codex = AgentSnapshot()
        codex.dailyTotals = lastDays(7) { offset in [80_000, 150_000, 60_000, 220_000, 40_000, 300_000, 130_000][offset % 7] }
        codex.modelTotals = [
            ModelSummary(model: "gpt-5-codex", totalTokens: 900_000, totalSpendUSD: nil),
            ModelSummary(model: "o4-mini", totalTokens: 120_000, totalSpendUSD: nil)
        ]
        codex.lastUpdated = Date()
        snapshots[.codex] = codex

        var fireworks = AgentSnapshot()
        fireworks.dailyTotals = lastDays(7) { offset in [15_000, 22_000, 9_000, 31_000, 5_000, 40_000, 18_000][offset % 7] }
        fireworks.modelTotals = [
            ModelSummary(model: "llama-v3p1-70b-instruct", totalTokens: 95_000, totalSpendUSD: nil),
            ModelSummary(model: "qwen2p5-72b-instruct", totalTokens: 45_000, totalSpendUSD: nil)
        ]
        fireworks.lastUpdated = Date()
        snapshots[.fireworks] = fireworks
    }
}
