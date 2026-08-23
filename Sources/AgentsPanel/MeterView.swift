import SwiftUI

struct MeterView: View {
    let title: String
    let utilization: Double?
    let resetsAt: Date?

    private var fraction: Double {
        min(max((utilization ?? 0) / 100.0, 0), 1)
    }

    private var color: Color {
        switch utilization ?? 0 {
        case ..<50: return .green
        case ..<80: return .yellow
        default: return .red
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                Spacer()
                if let utilization {
                    Text("\(Int(utilization.rounded()))%")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                } else {
                    Text("—")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.gray.opacity(0.2))
                    RoundedRectangle(cornerRadius: 3)
                        .fill(color)
                        .frame(width: proxy.size.width * fraction)
                }
            }
            .frame(height: 6)

            if let resetsAt {
                Text("resets \(resetsAt.formatted(.relative(presentation: .named)))")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
    }
}
