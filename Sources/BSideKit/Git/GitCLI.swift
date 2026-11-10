import Foundation
import OSLog

public enum GitCLI {
    static let logger = Logger(subsystem: "dev.mabeck.bside", category: "git")

    public struct CommandError: Error, Sendable, CustomStringConvertible {
        public let arguments: [String]
        public let status: Int32
        public let stderr: String

        public var description: String {
            "git \(arguments.joined(separator: " ")) failed (\(status)): \(stderr)"
        }
    }

    public static func isGitRepository(at path: URL) async -> Bool {
        (try? await run(["rev-parse", "--is-inside-work-tree"], in: path)) != nil
    }

    public static func initRepository(at path: URL) async throws {
        _ = try await run(["init"], in: path)
    }

    public static func currentBranch(at path: URL) async -> String? {
        guard let output = try? await runText(["branch", "--show-current"], in: path) else {
            return nil
        }
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    public static func originRemote(at path: URL) async -> String? {
        guard let output = try? await runText(["remote", "get-url", "origin"], in: path) else {
            return nil
        }
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Never blocks the calling actor: read via readability handlers on a background queue.
    @discardableResult
    static func run(
        _ arguments: [String],
        in directory: URL,
        allowedExitStatuses: Set<Int32> = []
    ) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            // `--no-optional-locks`: git's optional index lock rewrites `index` on every refresh, retriggering `WorktreeWatcher` in a loop.
            process.arguments = ["git", "--no-optional-locks"] + arguments
            process.currentDirectoryURL = directory
            process.environment = environment()

            let stdout = Pipe()
            let stderr = Pipe()
            process.standardOutput = stdout
            process.standardError = stderr

            let stdoutAccumulator = DataAccumulator()
            let stderrAccumulator = DataAccumulator()

            // Termination can fire before a pipe's last readability callback; resume only after exit *and* EOF on both pipes, or output truncates.
            let group = DispatchGroup()
            group.enter()  // stdout EOF
            group.enter()  // stderr EOF
            group.enter()  // termination

            stdout.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                if data.isEmpty {
                    handle.readabilityHandler = nil
                    group.leave()
                } else {
                    stdoutAccumulator.append(data)
                }
            }
            stderr.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                if data.isEmpty {
                    handle.readabilityHandler = nil
                    group.leave()
                } else {
                    stderrAccumulator.append(data)
                }
            }

            process.terminationHandler = { _ in
                group.leave()
            }

            group.notify(queue: .global()) {
                let outData = stdoutAccumulator.data
                let errData = stderrAccumulator.data
                if process.terminationStatus == 0 || allowedExitStatuses.contains(process.terminationStatus) {
                    continuation.resume(returning: outData)
                } else {
                    let errText = String(data: errData, encoding: .utf8) ?? ""
                    logger.error(
                        "git \(arguments.joined(separator: " "), privacy: .public) failed: \(errText, privacy: .public)"
                    )
                    continuation.resume(
                        throwing: CommandError(arguments: arguments, status: process.terminationStatus, stderr: errText)
                    )
                }
            }

            do {
                try process.run()
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }

    @discardableResult
    static func runText(_ arguments: [String], in directory: URL) async throws -> String {
        let data = try await run(arguments, in: directory)
        return String(data: data, encoding: .utf8) ?? ""
    }

    static func splitNulDelimited(_ data: Data) -> [String] {
        data.split(separator: 0)
            .compactMap { String(data: Data($0), encoding: .utf8) }
    }
}

/// Filled from a `readabilityHandler`, which fires on an arbitrary background queue.
final class DataAccumulator: @unchecked Sendable {
    private let lock = NSLock()
    private var storage = Data()

    func append(_ chunk: Data) {
        lock.lock()
        storage.append(chunk)
        lock.unlock()
    }

    var data: Data {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
}
