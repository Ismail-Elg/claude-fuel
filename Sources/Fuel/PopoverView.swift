import SwiftUI

struct PopoverView: View {
    let monitor: UsageMonitor
    let costLog: CostLog
    let updater: Updater
    @State private var costs: Costs?
    @AppStorage("showTokens") private var showTokens = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        // Keeps the countdowns and the age moving while the popover is open.
        TimelineView(.periodic(from: .now, by: 30)) { _ in
            VStack(alignment: .leading, spacing: 14) {
                if let version = updater.newVersion {
                    HStack {
                        Text("Fuel \(version) is available")
                        Spacer()
                        Button("Update…") {
                            updater.controller.checkForUpdates(nil)
                            dismiss()
                        }
                    }
                    Divider()
                }
                if let message {
                    Label(message, systemImage: "exclamationmark.triangle")
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let usage = monitor.usage {
                    Group {
                        ForEach(usage.limits, id: \.name, content: row)
                        if let extra = usage.extraUsage, extra.isEnabled || extra.spendLimitReached == true {
                            extraUsageRow(extra)
                        }
                    }
                    .opacity(monitor.isCurrent ? 1 : 0.5)
                    Divider()
                    VStack(alignment: .leading, spacing: 4) {
                        costRow("Today", costs?.today)
                        costRow("Yesterday", costs?.yesterday)
                        costRow("30 days", costs?.last30Days)
                        HStack {
                            Text(showTokens ? "Includes cached tokens" : "Estimated cost at API prices")
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button(showTokens ? "Show dollars" : "Show tokens") { showTokens.toggle() }
                                .buttonStyle(.link)
                        }
                        .font(.caption)
                    }
                    Divider()
                }
                if let status {
                    Text(status)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                HStack {
                    linkButton("Dashboard", "https://claude.ai/settings/usage")
                    linkButton("Status", "https://status.claude.com")
                }
            }
        }
        .padding()
        .frame(width: 270, alignment: .leading)
        // Runs when the popover opens and again after each update.
        .task(id: monitor.usage?.date) { costs = await costLog.costs() }
    }

    private var message: String? {
        switch monitor.problem {
        case .notFound: "Claude Code not found. Install it to see your usage."
        case .notSignedIn: "Claude Code is not signed in. Run claude in Terminal to sign in."
        case .noLimits: "This account has no plan limits. Fuel needs a Claude subscription."
        case .noAnswer: "Couldn't get new numbers. Trying again later."
        case nil: nil
        }
    }

    private var status: String? {
        if monitor.isChecking { return "Updating…" }
        return monitor.usage.map { "Updated \(min($0.date, .now).formatted(.relative(presentation: .named)))" }
    }

    private func linkButton(_ title: String, _ url: String) -> some View {
        Button {
            openURL(URL(string: url)!)
            dismiss()
        } label: {
            Text(title).frame(maxWidth: .infinity)
        }
    }

    private func costRow(_ name: String, _ amount: Costs.Amount?) -> some View {
        HStack {
            Text(name)
            Spacer()
            Text((showTokens
                ? amount?.tokens.formatted(.number.notation(.compactName))
                : amount?.dollars.formatted(.currency(code: "USD").presentation(.narrow))) ?? "…")
                .monospacedDigit()
        }
    }

    private func extraUsageRow(_ extra: Usage.ExtraUsage) -> some View {
        let unit = pow(10, Double(extra.decimalPlaces ?? 2))
        let style = FloatingPointFormatStyle<Double>.Currency(code: extra.currency ?? "USD").presentation(.narrow)
        let used = extra.usedCredits ?? 0
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Extra usage")
                Spacer()
                Text((used / unit).formatted(style)
                    + (extra.monthlyLimit.map { " of \(($0 / unit).formatted(style))" } ?? ""))
                    .monospacedDigit()
            }
            // Without a monthly limit there's nothing to measure against.
            if let limit = extra.monthlyLimit, limit > 0 {
                ProgressView(value: min(used, limit), total: limit)
            }
        }
    }

    private func row(_ limit: Usage.Limit) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(limit.name)
                Spacer()
                Text("\(limit.percent)%").monospacedDigit()
            }
            ProgressView(value: min(Double(limit.percent), 100), total: 100)
            if let reset = limit.resetsAt {
                Text(reset > .now
                    ? "Resets in \((.now..<reset).formatted(.components(style: .narrow, fields: [.day, .hour, .minute])))"
                    : "Has reset since the last update")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
