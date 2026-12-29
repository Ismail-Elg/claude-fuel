import AppKit
import Observation

private let minute: TimeInterval = 60

/// Where Claude Code keeps its session logs.
let projectsFolder = URL(
    filePath: ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"] ?? NSHomeDirectory() + "/.claude"
).appending(path: "projects")

/// Decides when to check, and keeps the last result on disk.
@MainActor
@Observable
final class UsageMonitor {
    private(set) var usage: Usage?
    /// False for numbers from an earlier launch, before a sleep, or when the last check failed.
    private(set) var isCurrent = false
    /// Why the last check failed.
    private(set) var problem: UsageError?
    private(set) var isChecking = false
    var onChange = {}

    private let source = UsageSource()
    private let file = URL.applicationSupportDirectory.appending(path: "Fuel/usage.json")
    private var hasActivity = false
    private var failures = 0
    private var lastCheck = Date.distantPast
    private var timer: Timer?

    func start() {
        usage = try? JSONDecoder().decode(Usage.self, from: Data(contentsOf: file))
        onChange()
        watchProjects()
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [unowned self] _ in
            MainActor.assumeIsolated { didWake() }
        }
        check()
    }

    /// For when the popover opens.
    func refreshIfOld() {
        if (usage?.date ?? .distantPast).timeIntervalSinceNow < -minute { check() }
    }

    private func check() {
        guard !isChecking else { return }
        isChecking = true
        hasActivity = false
        lastCheck = .now
        Task {
            do {
                let latest = try await source.fetch()
                usage = latest
                try? JSONEncoder().encode(latest).write(to: file, options: .atomic)
                // Claude Code reuses an answer for a minute. Anything older means it couldn't refresh.
                problem = latest.date.timeIntervalSinceNow > -2 * minute ? nil : .noAnswer
            } catch {
                problem = error as? UsageError ?? .noAnswer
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
            // Claude Code repeats its answer for a minute, so checking sooner has no use.
            let soonest = lastCheck + 65
            next = hasActivity ? soonest : lastCheck + 5 * minute
            if let reset = (usage?.limits ?? []).compactMap(\.resetsAt).filter({ $0 > lastCheck }).min() {
                next = min(next, max(reset + 5, soonest))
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

    private func projectsChanged() {
        hasActivity = true
        if !isChecking { schedule() }
    }

    private func watchProjects() {
        var context = FSEventStreamContext()
        context.info = Unmanaged.passUnretained(self).toOpaque()
        let stream = FSEventStreamCreate(
            nil,
            { _, info, _, _, _, _ in
                let monitor = Unmanaged<UsageMonitor>.fromOpaque(info!).takeUnretainedValue()
                MainActor.assumeIsolated { monitor.projectsChanged() }
            },
            &context, [projectsFolder.path] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            10, FSEventStreamCreateFlags(kFSEventStreamCreateFlagNone)
        )!
        FSEventStreamSetDispatchQueue(stream, .main)
        FSEventStreamStart(stream)
    }
}
