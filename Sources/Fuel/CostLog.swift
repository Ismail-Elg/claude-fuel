import Foundation

struct Costs {
    struct Amount {
        var dollars = 0.0
        var tokens = 0.0

        static func += (total: inout Amount, amount: Amount) {
            total.dollars += amount.dollars
            total.tokens += amount.tokens
        }
    }

    var today = Amount()
    var yesterday = Amount()
    var last30Days = Amount()
}

/// Where Claude Code keeps its session logs.
private let projectsFolder = URL(
    filePath: ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"] ?? NSHomeDirectory() + "/.claude"
).appending(path: "projects")

/// Adds up the tokens and estimates their cost from the counts in Claude Code's session logs.
actor CostLog {
    private var readUpTo: [String: Int] = [:]
    // By message ID, because the logs repeat a reply for each of its parts and in resumed sessions.
    private var replies: [String: (date: Date, amount: Costs.Amount)] = [:]

    func costs() -> Costs {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!
        let firstDay = calendar.date(byAdding: .day, value: -29, to: today)!

        readNewLines(since: firstDay)

        var costs = Costs()
        for reply in replies.values where reply.date >= firstDay {
            costs.last30Days += reply.amount
            if reply.date >= today {
                costs.today += reply.amount
            } else if reply.date >= yesterday {
                costs.yesterday += reply.amount
            }
        }
        return costs
    }

    private func readNewLines(since firstDay: Date) {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey]
        let files = FileManager.default.enumerator(at: projectsFolder, includingPropertiesForKeys: Array(keys))
        var line: UnsafeMutablePointer<CChar>?
        var capacity = 0
        defer { free(line) }

        while let file = files?.nextObject() as? URL {
            guard file.pathExtension == "jsonl",
                  let values = try? file.resourceValues(forKeys: keys),
                  let changed = values.contentModificationDate, changed >= firstDay,
                  let size = values.fileSize, size != readUpTo[file.path],
                  let handle = fopen(file.path, "r") else { continue }
            defer { fclose(handle) }

            var position = readUpTo[file.path] ?? 0
            if position > size { position = 0 }
            fseek(handle, position, SEEK_SET)
            while true {
                let length = getline(&line, &capacity, handle)
                // Claude Code may still be writing the last line. Without a line break, it waits for next time.
                guard length > 0, let line, line[length - 1] == 10 else { break }
                if memmem(line, length, "\"usage\"", 7) != nil {
                    read(Data(bytes: line, count: length))
                }
                position += length
            }
            readUpTo[file.path] = position
        }
    }

    private func read(_ line: Data) {
        guard let entry = try? decoder.decode(Entry.self, from: line),
              let date = try? Date(entry.timestamp, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)),
              let price = price(of: entry.message.model) else { return }

        let usage = entry.message.usage
        let cacheReads = usage.cacheReadInputTokens ?? 0
        let cacheWrites = usage.cacheCreationInputTokens ?? 0
        let hourWrites = usage.cacheCreation?.ephemeral1HInputTokens ?? 0
        let promptTokens = usage.inputTokens + cacheReads + cacheWrites
        let cost = usage.inputTokens * price.input
            + usage.outputTokens * price.output
            + cacheReads * price.cacheRead
            + (cacheWrites - hourWrites) * price.input * 1.25
            + hourWrites * price.input * 2
        // Haiku 5.5 costs five times as much when the prompt is over 100,000 tokens.
        let isLongHaiku = entry.message.model.hasPrefix("claude-haiku-5-5")
            && promptTokens > 100_000
        replies[entry.message.id] = (date, Costs.Amount(
            dollars: cost / 1_000_000 * (usage.speed == "fast" ? 2 : 1) * (isLongHaiku ? 5 : 1),
            tokens: promptTokens + usage.outputTokens
        ))
    }

    private let decoder = {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }()
}

private struct Entry: Decodable {
    struct Message: Decodable {
        let id: String
        let model: String
        let usage: Usage
    }

    struct Usage: Decodable {
        let inputTokens: Double
        let outputTokens: Double
        let cacheReadInputTokens: Double?
        let cacheCreationInputTokens: Double?
        let cacheCreation: CacheCreation?
        let speed: String?
    }

    struct CacheCreation: Decodable {
        let ephemeral1HInputTokens: Double?
    }

    let timestamp: String
    let message: Message
}

/// Dollars per million tokens, from https://platform.claude.com/docs/en/about-claude/pricing.
/// The first four are the current prices. They also cover new models until those get their own line.
private let prices: [String: (input: Double, output: Double, cacheRead: Double)] = [
    "claude-fable": (8, 40, 0.20),
    "claude-opus": (4, 20, 0.20),
    "claude-sonnet": (2, 10, 0.10),
    "claude-haiku": (0.10, 0.50, 0.01),

    "claude-fable-5-1": (10, 50, 0.25),
    "claude-fable-5": (10, 50, 1),
    "claude-opus-5": (5, 25, 0.50),
    "claude-opus-4-8": (5, 25, 0.50),
    "claude-opus-4-7": (5, 25, 0.50),
    "claude-opus-4-6": (5, 25, 0.50),
    "claude-opus-4-5-20251101": (5, 25, 0.50),
    "claude-sonnet-5": (2, 10, 0.20),
    "claude-sonnet-4-6": (3, 15, 0.30),
    "claude-haiku-4-5-20251001": (1, 5, 0.10),
]

private func price(of model: String) -> (input: Double, output: Double, cacheRead: Double)? {
    prices[model] ?? prices[model.split(separator: "-").prefix(2).joined(separator: "-")]
}
