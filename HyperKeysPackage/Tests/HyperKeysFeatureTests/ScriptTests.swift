import Foundation
import Testing
@testable import KeyBindings

@MainActor
struct ScriptTests {
    private func script(_ body: String, executable: Bool = true) throws -> String {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("hk-test-\(UUID().uuidString).sh")
        try "#!/bin/sh\n\(body)\n".write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: executable ? 0o755 : 0o644], ofItemAtPath: url.path)
        return url.path
    }

    @Test func runScriptRoundTripsThroughShortcutsHotkeysAndAliases() throws {
        let json = """
        {
          "shortcuts": [{ "key": "v", "runScript": "~/bin/toggle-vpn.sh", "name": "Toggle VPN" }],
          "hotkeys": [{ "shortcut": "ctrl+cmd+b", "runScript": "~/bin/build.sh" }],
          "aliases": [{ "alias": "vpn", "runScript": "~/bin/toggle-vpn.sh" }]
        }
        """
        let (settings, warnings) = ConfigCodec.settings(from: try ConfigCodec.decode(Data(json.utf8)))
        #expect(warnings.isEmpty)
        #expect(settings.bindings.first?.action == .runScript(path: "~/bin/toggle-vpn.sh", name: "Toggle VPN"))
        #expect(settings.hotkeys.first?.action == .runScript(path: "~/bin/build.sh", name: nil))
        #expect(settings.aliases.first?.action == .runScript(path: "~/bin/toggle-vpn.sh", name: nil))

        let data = try ConfigCodec.encode(ConfigCodec.document(from: settings))
        let (reloaded, _) = ConfigCodec.settings(from: try ConfigCodec.decode(data))
        #expect(reloaded.bindings.map(\.action) == settings.bindings.map(\.action))
        #expect(reloaded.hotkeys.map(\.action) == settings.hotkeys.map(\.action))
        #expect(reloaded.aliases.map(\.action) == settings.aliases.map(\.action))
    }

    @Test func deeplinksCantRunScripts() {
        #expect(Deeplink.url(for: .runScript(path: "~/bin/x.sh", name: nil)) == nil)
    }

    @Test func titleIsTheNameOrTheFileName() {
        #expect(ScriptRunner.title(path: "~/bin/toggle-vpn.sh", name: nil) == "toggle-vpn.sh")
        #expect(ScriptRunner.title(path: "~/bin/toggle-vpn.sh", name: "Toggle VPN") == "Toggle VPN")
    }

    @Test func aSuccessfulScriptReportsNothing() async throws {
        #expect(await ScriptRunner.run(path: try script("echo hi; echo warn >&2")) == nil)
    }

    @Test func aFailingScriptReportsItsExitCodeAndFirstStderrLine() async throws {
        let failure = await ScriptRunner.run(path: try script("echo out\necho '' >&2\necho '  boom  ' >&2\necho more >&2\nexit 3"))
        #expect(failure == "Exited with code 3: boom")
        #expect(await ScriptRunner.run(path: try script("exit 1")) == "Exited with code 1.")
    }

    @Test func aMissingOrNonExecutableFileIsReported() async throws {
        #expect(await ScriptRunner.run(path: try script("true", executable: false))?.contains("isn't an executable file") == true)
        #expect(await ScriptRunner.run(path: "/nonexistent/script.sh")?.contains("isn't an executable file") == true)
    }

    @Test func homebrewIsOnThePath() {
        #expect(ScriptRunner.environment(["PATH": "/usr/bin:/bin"])["PATH"] == "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin")
        #expect(ScriptRunner.environment(["PATH": "/usr/local/bin:/usr/bin"])["PATH"] == "/opt/homebrew/bin:/usr/local/bin:/usr/bin")
    }
}
