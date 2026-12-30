import Foundation

struct Usage: Codable {
    struct Limit: Codable {
        let name: String
        let percent: Int
        let resetsAt: Date?
    }

    /// Paid usage on top of the plan. The amounts are in the currency's smallest unit, like cents.
    struct ExtraUsage: Codable {
        let isEnabled: Bool
        // Claude also turns it off once the monthly limit is reached.
        let spendLimitReached: Bool?
        let usedCredits: Double?
        let monthlyLimit: Double?
        let currency: String?
        let decimalPlaces: Int?
    }

    let session: Limit?
    let weekly: Limit?
    let models: [Limit]
    let extraUsage: ExtraUsage?
    let date: Date

    var limits: [Limit] { [session, weekly].compactMap { $0 } + models }
}

enum UsageError: Error {
    case notFound, notSignedIn, noLimits, noAnswer
}

/// Asks the locally installed Claude Code through its experimental `get_usage` request.
struct UsageSource {
    func fetch() async throws -> Usage {
        let binaries = installedBinaries()
        if binaries.isEmpty { throw UsageError.notFound }

        // A version too old for get_usage gives no reply, so try the next one.
        for binary in binaries {
            guard let reply = try? await ask(binary) else { continue }
            guard let limits = reply.rateLimits else {
                if reply.subscriptionType != nil { throw UsageError.noAnswer }
                // API keys and cloud providers have no limits, but they do have a token source or another provider.
                throw reply.account == nil || reply.account?.tokenSource == "none"
                    ? UsageError.notSignedIn : UsageError.noLimits
            }
            return Usage(
                session: limit("Session", limits.fiveHour),
                weekly: limit("Weekly", limits.sevenDay),
                models: (limits.modelScoped ?? []).compactMap { limit("Weekly · \($0.displayName ?? "model")", $0) },
                extraUsage: limits.extraUsage?.value,
                // When offline, Claude Code repeats its last answer. This is when that answer was true.
                date: date(limits.sevenDayBreakdown?.asOf) ?? .now
            )
        }
        throw UsageError.noAnswer
    }

    private func installedBinaries() -> [String] {
        let home = NSHomeDirectory()
        let paths = [
            "\(home)/.local/bin/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude",
            "\(home)/.npm-global/bin/claude", "\(home)/.bun/bin/claude", "\(home)/.volta/bin/claude",
        ]
            + versions(in: "\(home)/.nvm/versions/node", prefix: "v", binary: "bin/claude")
            + [".cursor", ".vscode"].flatMap {
                versions(
                    in: "\(home)/\($0)/extensions", prefix: "anthropic.claude-code-",
                    binary: "resources/native-binary/claude"
                )
            }
            // The desktop app's own copy.
            + versions(in: "\(home)/Library/Application Support/Claude/claude-code", prefix: "", binary: "").flatMap {
                versions(in: $0, prefix: "", binary: "claude.app/Contents/MacOS/claude")
            }
        return paths.filter(FileManager.default.isExecutableFile)
    }

    /// The binary's path in each version folder, newest version first.
    private func versions(in folder: String, prefix: String, binary: String) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? [])
            .filter { $0.hasPrefix(prefix) }
            .sorted { $0.compare($1, options: .numeric) == .orderedDescending }
            .map { "\(folder)/\($0)/\(binary)" }
    }

    private func ask(_ binary: String) async throws -> Reply? {
        let folder = URL.applicationSupportDirectory.appending(path: "Fuel/empty")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let input = Pipe()
        let output = Pipe()
        let process = Process()
        process.executableURL = URL(filePath: binary)
        process.arguments = [
            "-p", "--input-format", "stream-json", "--output-format", "stream-json", "--verbose",
            "--safe-mode", "--strict-mcp-config", "--no-session-persistence",
        ]
        process.currentDirectoryURL = folder
        process.environment = ProcessInfo.processInfo.environment.filter { key, _ in
            !["ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN", "CLAUDECODE"].contains(key) && !key.hasPrefix("CLAUDE_CODE_")
        }
        // Some npm installs need node, which is usually next to claude or in one of the other two folders.
        let path = process.environment?["PATH"] ?? "/usr/bin:/bin"
        let binFolder = (binary as NSString).deletingLastPathComponent
        process.environment?["PATH"] = "\(binFolder):/opt/homebrew/bin:/usr/local/bin:\(path)"
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice

        // Without this, writing to a process that already quit would end the app.
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        try process.run()
        let timeout = Task {
            try await Task.sleep(for: .seconds(20))
            // The minus sign also stops any processes it started.
            kill(-process.processIdentifier, SIGKILL)
        }
        defer { timeout.cancel() }

        try input.fileHandleForWriting.write(contentsOf: Data("""
            {"type":"control_request","request_id":"init","request":{"subtype":"initialize"}}
            {"type":"control_request","request_id":"usage","request":{"subtype":"get_usage","skip_behaviors":true}}

            """.utf8))

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        var account: Reply.Account?
        var reply: Reply?
        // Runs until the process exits, so two checks never overlap.
        for try await line in output.fileHandleForReading.bytes.lines {
            guard let response = try? decoder.decode(Message.self, from: Data(line.utf8)).response else { continue }
            if response.requestId == "init" {
                account = response.response?.account
            } else if response.requestId == "usage" {
                reply = response.response
                reply?.account = account
                try input.fileHandleForWriting.close()
            }
        }
        return reply
    }

    private func limit(_ name: String, _ window: Reply.Window?) -> Usage.Limit? {
        guard let window, let percent = window.utilization else { return nil }
        return Usage.Limit(name: name, percent: Int(percent.rounded()), resetsAt: date(window.resetsAt))
    }

    private func date(_ text: String?) -> Date? {
        try? text.map { try Date($0.replacing(/\.\d+/, with: ""), strategy: .iso8601) }
    }
}

private struct Message: Decodable {
    struct Response: Decodable {
        let requestId: String?
        let response: Reply?
    }

    let response: Response?
}

private struct Reply: Decodable {
    struct Account: Decodable {
        let tokenSource: String?
    }

    struct Window: Decodable {
        let displayName: String?
        let utilization: Double?
        let resetsAt: String?
    }

    struct Breakdown: Decodable {
        let asOf: String?
    }

    /// Without a value when the data looks different than expected, so it can't hide the limits too.
    struct ExtraUsage: Decodable {
        let value: Usage.ExtraUsage?

        init(from decoder: any Decoder) {
            value = try? Usage.ExtraUsage(from: decoder)
        }
    }

    struct Limits: Decodable {
        let fiveHour: Window?
        let sevenDay: Window?
        let modelScoped: [Window]?
        let extraUsage: ExtraUsage?
        let sevenDayBreakdown: Breakdown?
    }

    var account: Account?
    let subscriptionType: String?
    let rateLimits: Limits?
}
