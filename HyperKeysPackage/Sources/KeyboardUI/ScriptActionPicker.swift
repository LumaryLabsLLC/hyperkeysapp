import AppKit
import KeyBindings
import SwiftUI

struct ScriptActionPicker: View {
    let currentAction: BoundAction?
    let onAssign: (BoundAction) -> Void

    @State private var problem: String?

    var body: some View {
        VStack(spacing: 0) {
            if case .runScript(let path, let name) = currentAction {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 1) {
                        PickerSectionHeader(title: "Current")
                        PickerRow(title: ScriptRunner.title(path: path, name: name), subtitle: path, isSelected: true) {
                        } leading: {
                            IconTile(symbol: ActionKind.script.symbol, color: ActionKind.script.color, size: 24)
                        } trailing: {
                            Image(systemName: "checkmark")
                                .foregroundStyle(Color.accentColor)
                        }
                    }
                    .padding(8)
                }
            } else {
                PickerMessage(
                    symbol: ActionKind.script.symbol, title: "Run a script",
                    message: "Choose any executable file. Its shebang picks the interpreter."
                )
            }

            Divider()
            HStack {
                Text(problem ?? "Runs in the background. You're notified if it fails.")
                    .font(.caption)
                    .foregroundStyle(problem == nil ? Color.secondary : Color.red)
                Spacer()
                Button("Choose…", action: choose)
                    .hkButtonStyle()
            }
            .padding(12)
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        panel.message = "Choose an executable script to run with this shortcut"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard FileManager.default.isExecutableFile(atPath: url.path) else {
            problem = "“\(url.lastPathComponent)” isn't executable. Run chmod +x on it first."
            return
        }
        problem = nil
        onAssign(.runScript(path: (url.path as NSString).abbreviatingWithTildeInPath, name: nil))
    }
}
