import AppKit
import SwiftUI

struct PanelView: View {
    @ObservedObject var store: UsageStore
    var onOpenSettings: () -> Void = {}

    private static let tokenFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = ","
        return f
    }()

    private static let currencyFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencyCode = "USD"
        return f
    }()

    private func formatTokens(_ n: Int) -> String {
        Self.tokenFormatter.string(from: NSNumber(value: n)) ?? "\(n)"
    }

    private func formatCurrency(_ n: Double) -> String {
        Self.currencyFormatter.string(from: NSNumber(value: n)) ?? String(format: "$%.2f", n)
    }

    private var snapshot: AgentSnapshot {
        store.snapshots[store.selectedAgent] ?? AgentSnapshot()
    }

    private var maxDailyTotal: Int {
        snapshot.dailyTotals.map(\.totalTokens).max() ?? 1
    }

    private var maxModelTotal: Int {
        snapshot.modelTotals.map(\.totalTokens).max() ?? 1
    }

    var body: some View {
        Group {
            if store.configuredAgents.isEmpty {
                emptyState
            } else {
                agentDetail
            }
        }
        .padding(16)
        .frame(width: 300)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "questionmark.circle")
                    .font(.system(size: 20))
                    .foregroundStyle(.secondary)
                Text("No agents detected")
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                Button(action: onOpenSettings) {
                    Image(systemName: "gearshape")
                }
                .buttonStyle(.plain)
                Button {
                    store.refresh()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.plain)
                .disabled(store.isRefreshing)
            }

            Text("Claude Code and Codex are picked up automatically from their local session logs. LiteLLM and Fireworks need credentials in Settings.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            HStack {
                Spacer()
                Button("Quit") {
                    NSApplication.shared.terminate(nil)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .font(.system(size: 11))
            }
        }
    }

    private var agentDetail: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            if store.configuredAgents.count > 1 {
                agentChips
            }

            if let error = snapshot.errorMessage {
                Text(error)
                    .font(.system(size: 11))
                    .foregroundStyle(.red)
            }

            meters

            Divider()

            dailyChart

            Divider()

            modelBreakdown

            Divider()

            HStack {
                Spacer()
                Button("Quit") {
                    NSApplication.shared.terminate(nil)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .font(.system(size: 11))
            }
        }
    }

    private var header: some View {
        HStack {
            Image(systemName: store.selectedAgent.symbolName)
                .font(.system(size: 20))
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 0) {
                Text(store.selectedAgent.displayName)
                    .font(.system(size: 14, weight: .semibold))
                if let updated = snapshot.lastUpdated {
                    Text("updated \(updated.formatted(.relative(presentation: .named)))")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button(action: onOpenSettings) {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.plain)
            Button {
                store.refresh()
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.plain)
            .disabled(store.isRefreshing)
        }
    }

    private var agentChips: some View {
        HStack(spacing: 6) {
            ForEach(store.configuredAgents) { agent in
                Button {
                    store.selectedAgent = agent
                } label: {
                    Text(agent.displayName)
                        .font(.system(size: 11, weight: .medium))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            Capsule().fill(agent == store.selectedAgent ? Color.accentColor.opacity(0.2) : Color.gray.opacity(0.15))
                        )
                        .foregroundStyle(agent == store.selectedAgent ? Color.accentColor : Color.secondary)
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private var meters: some View {
        switch store.selectedAgent {
        case .claudeCode:
            VStack(alignment: .leading, spacing: 10) {
                MeterView(title: "5-hour session", utilization: snapshot.fiveHourUtilization, resetsAt: snapshot.fiveHourResetsAt)
                MeterView(title: "Weekly", utilization: snapshot.sevenDayUtilization, resetsAt: snapshot.sevenDayResetsAt)
                if let sonnet = snapshot.sevenDaySonnetUtilization {
                    MeterView(title: "Weekly (Sonnet)", utilization: sonnet, resetsAt: nil)
                }
                if let opus = snapshot.sevenDayOpusUtilization {
                    MeterView(title: "Weekly (Opus)", utilization: opus, resetsAt: nil)
                }
            }
        case .liteLLM:
            if let maxBudget = snapshot.maxBudgetUSD, maxBudget > 0 {
                let spend = snapshot.spendUSD ?? 0
                MeterView(title: "Budget", utilization: (spend / maxBudget) * 100, resetsAt: snapshot.budgetResetAt)
                Text("\(formatCurrency(spend)) of \(formatCurrency(maxBudget))")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            } else if let spend = snapshot.spendUSD {
                HStack {
                    Text("Spend")
                        .font(.system(size: 12, weight: .medium))
                    Spacer()
                    Text(formatCurrency(spend))
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                }
            }
        case .codex, .fireworks:
            Text("No usage-limit API available — showing local/billing token usage only.")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
    }

    private var dailyChart: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Last 7 days")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(snapshot.dailyTotals) { day in
                    VStack(spacing: 2) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color.accentColor)
                            .frame(width: 18, height: max(4, 40 * Double(day.totalTokens) / Double(maxDailyTotal)))
                        Text(String(day.day.suffix(2)))
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(height: 56, alignment: .bottom)
        }
    }

    private var modelBreakdown: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("By model")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
            ForEach(snapshot.modelTotals) { model in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(model.model)
                            .font(.system(size: 11))
                            .lineLimit(1)
                        Spacer()
                        VStack(alignment: .trailing, spacing: 0) {
                            Text(formatTokens(model.totalTokens))
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                            if let spend = model.totalSpendUSD {
                                Text(formatCurrency(spend))
                                    .font(.system(size: 9, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    GeometryReader { proxy in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color.accentColor.opacity(0.7))
                            .frame(width: proxy.size.width * Double(model.totalTokens) / Double(maxModelTotal))
                    }
                    .frame(height: 4)
                }
            }
        }
    }
}
