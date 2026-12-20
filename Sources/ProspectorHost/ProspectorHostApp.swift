import AppKit
import HostCore
import SwiftUI

/// A menu-bar app: no window and no Dock icon (LSUIElement), only the
/// menu. `--pretend <file>` sends to that file instead of the dongle, opens
/// the menu's view in a window for screenshots, and puts PRETEND on it; with
/// `--quit-after <seconds>` it then quits (the smoke run).
@main
struct ProspectorHostApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            StatusView().environmentObject(AppDelegate.model)
        } label: {
            MenuIcon().environmentObject(AppDelegate.model)
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    @MainActor static let model: HostModel = {
        let arguments = CommandLine.arguments
        if let at = arguments.firstIndex(of: "--pretend"), at + 1 < arguments.count {
            return HostModel(sink: FileSink(URL(fileURLWithPath: arguments[at + 1])), pretend: true)
        }
        return HostModel(sink: DongleLink(), pretend: false)
    }()

    private var window: NSWindow?

    @MainActor func applicationDidFinishLaunching(_ notification: Notification) {
        let model = Self.model
        guard model.pretend else { return }
        let window = NSWindow(
            contentRect: NSRect(x: 200, y: 200, width: 320, height: 360), styleMask: [.titled], backing: .buffered,
            defer: false)
        window.title = "Prospector Host (pretend)"
        window.contentView = NSHostingView(rootView: StatusView().environmentObject(model))
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = window
        let arguments = CommandLine.arguments
        if let at = arguments.firstIndex(of: "--quit-after"), at + 1 < arguments.count,
            let seconds = Double(arguments[at + 1])
        {
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { NSApp.terminate(nil) }
        }
    }
}

/// The menu bar's icon: filled while the dongle is getting the feed.
struct MenuIcon: View {
    @EnvironmentObject var model: HostModel

    var body: some View {
        Image(systemName: model.dongle != nil ? "display" : "display.trianglebadge.exclamationmark")
    }
}

struct StatusView: View {
    @EnvironmentObject var model: HostModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if model.pretend {
                Text("PRETEND: sending to a file, not a dongle")
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .padding(4)
                    .frame(maxWidth: .infinity)
                    .background(.orange)
            }
            HStack {
                Circle().fill(dotColor).frame(width: 9, height: 9)
                Text(linkText).font(.headline)
            }
            if let state = model.shown {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                    row("App", state.app ?? "–")
                    row("Volume", state.muted ? "muted" : state.volume.map { "\($0)%" } ?? "–")
                    row("Keyboard", state.input ?? "–")
                    row("Mic / camera", "\(state.mic ? "in use" : "off") / \(state.camera ? "in use" : "off")")
                    row("Battery", state.battery.map { "\($0)%\(state.charging ? ", charging" : "")" } ?? "none")
                }
                .font(.callout)
            }
            Divider()
            Toggle("Open at login", isOn: Binding(get: { model.openAtLogin }, set: { model.setOpenAtLogin($0) }))
                .disabled(model.pretend)
            if let update = model.update {
                Button(model.updating ? "Updating…" : "Update to \(update.version)") { model.installUpdate() }
                    .disabled(model.updating)
            }
            if let problem = model.updateProblem {
                Text(problem).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Text("Version \(model.version?.description ?? "?")").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
        .padding(14)
        .frame(width: 300)
    }

    private var dotColor: Color {
        model.dongle != nil ? .green : model.pausedForWriter ? .orange : .red
    }

    private var linkText: String {
        if let dongle = model.dongle { return "Sending to \(dongle)" }
        if model.pausedForWriter { return "Paused while Keyboard Writer runs" }
        return "Looking for the dongle…"
    }

    private func row(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(label).foregroundStyle(.secondary)
            Text(value)
        }
    }
}
