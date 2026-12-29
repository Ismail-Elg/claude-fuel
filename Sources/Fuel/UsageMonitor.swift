import AppKit
import Observation

private let minute: TimeInterval = 60

/// Decides when to check, and keeps the last result on disk.
@MainActor
@Observable
final class UsageMonitor {
    private(set) var usage: Usage?
    /// False for numbers from an earlier launch, before a sleep, or when there's a problem.
    private(set) var isCurrent = false
    /// Why there are no numbers, or only old ones.
    private(set) var problem: UsageError?
    private(set) var isChecking = false
    var onChange = {}

    private let source = UsageSource()
    private let file = URL.applicationSupportDirectory.appending(path: "Fuel/usage.json")
    private var failures = 0
    private var lastCheck = Date.distantPast
    private var timer: Timer?

    func start() {
        usage = try? JSONDecoder().decode(Usage.self, from: Data(contentsOf: file))
        onChange()
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [unowned self] _ in
            MainActor.assumeIsolated { didWake() }
        }
        check()
    }

    /// For when the popover opens.
    func refreshIfOld() {
        if lastCheck.timeIntervalSinceNow < -5 * minute { check() }
    }

    private func check() {
        guard !isChecking else { return }
        isChecking = true
        lastCheck = .now
        Task {
            do {
                let latest = try await source.fetch()
                usage = latest
                try? JSONEncoder().encode(latest).write(to: file, options: .atomic)
                problem = nil
            } catch {
                problem = error as? UsageError ?? .noAnswer
            }
            // Claude Code repeats its last answer when it can't get a new one, for example when it asked too often.
            if problem == nil || problem == .noAnswer {
                problem = (usage?.date ?? .distantPast).timeIntervalSinceNow < -10 * minute ? .noAnswer : nil
            }
            isCurrent = problem == nil
            failures = isCurrent ? 0 : failures + 1
            isChecking = false
            schedule()
            onChange()
        }
    }

    private func schedule() {
        var next: Date
        if failures > 0 {
            next = lastCheck + min(pow(2, Double(failures - 1)), 60) * minute
        } else {
            // Checking more often makes Claude's server refuse with "too many requests".
            next = lastCheck + 5 * minute
            if let reset = (usage?.limits ?? []).compactMap(\.resetsAt).filter({ $0 > lastCheck }).min() {
                // Claude Code repeats its answer for a minute, so checking sooner has no use.
                next = min(next, max(reset + 5, lastCheck + 65))
            }
        }
        timer?.invalidate()
        timer = .scheduledTimer(withTimeInterval: next.timeIntervalSinceNow, repeats: false) { [unowned self] _ in
            MainActor.assumeIsolated { check() }
        }
        timer?.tolerance = 10
    }

    private func didWake() {
        isCurrent = false
        failures = 0
        onChange()
        Task {
            // Gives the network time to come back.
            try? await Task.sleep(for: .seconds(10))
            check()
        }
    }
}
