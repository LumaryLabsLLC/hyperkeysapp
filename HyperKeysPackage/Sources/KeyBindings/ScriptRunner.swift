import AppKit
import Foundation
import UserNotifications

public enum ScriptRunner {
    public static func title(path: String, name: String?) -> String {
        name ?? (path as NSString).lastPathComponent
    }

    public static func run(path: String) async -> String? {
        let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
        guard FileManager.default.isExecutableFile(atPath: url.path) else {
            return "\((url.path as NSString).abbreviatingWithTildeInPath) isn't an executable file."
        }

        let stderrURL = FileManager.default.temporaryDirectory.appendingPathComponent("hyperkeys-script-\(UUID().uuidString)")
        FileManager.default.createFile(atPath: stderrURL.path, contents: nil)
        defer { try? FileManager.default.removeItem(at: stderrURL) }

        let process = Process()
        process.executableURL = url
        process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        process.environment = environment(ProcessInfo.processInfo.environment)
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice

        let status: Int32
        do {
            let stderr = try FileHandle(forWritingTo: stderrURL)
            defer { try? stderr.close() }
            process.standardError = stderr
            status = try await withCheckedThrowingContinuation { continuation in
                process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
                do {
                    try process.run()
                } catch {
                    process.terminationHandler = nil
                    continuation.resume(throwing: error)
                }
            }
        } catch {
            return error.localizedDescription
        }

        guard status != 0 else { return nil }
        let firstLine = (try? String(contentsOf: stderrURL, encoding: .utf8))?
            .split(whereSeparator: \.isNewline)
            .lazy
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty }
        return "Exited with code \(status)" + (firstLine.map { ": \($0)" } ?? ".")
    }

    static func environment(_ base: [String: String]) -> [String: String] {
        var environment = base
        let path = base["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
        let existing = Set(path.split(separator: ":").map(String.init))
        let missing = ["/opt/homebrew/bin", "/usr/local/bin"].filter { !existing.contains($0) }
        environment["PATH"] = (missing + [path]).joined(separator: ":")
        return environment
    }

    @MainActor
    public static func notifyFailure(title: String, message: String) async {
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else {
            NSSound.beep()
            return
        }
        let content = UNMutableNotificationContent()
        content.title = "\(title) failed"
        content.body = message
        try? await center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }
}
