import AppKit
import HostCore
import ServiceManagement
import SwiftUI

/// Reads the Mac once a second and sends the dongle what changed; looks
/// for the dongle while there is none; stands aside while Keyboard Writer
/// runs (it needs the same port, and its greeting).
@MainActor
final class HostModel: ObservableObject {
    static let keyboardWriter = "com.github.russwinch.keyboard-writer"
    static let everythingEvery = 5  // seconds: all of it again, for a dongle that restarted
    static let lookEvery = 3        // seconds between looks for the dongle

    @Published private(set) var dongle: String?
    @Published private(set) var pausedForWriter = false
    @Published private(set) var shown: HostState?
    @Published private(set) var update: AppRelease?
    @Published private(set) var updateProblem: String?
    @Published private(set) var updating = false
    @Published var openAtLogin = SMAppService.mainApp.status == .enabled

    let pretend: Bool
    private let sink: FeedSink
    private let link = DispatchQueue(label: "dongle link")
    private var looking = false
    private var sent: HostState?
    private var ticks = 0
    private var frontApp: String?
    private var timer: Timer?

    init(sink: FeedSink, pretend: Bool) {
        self.sink = sink
        self.pretend = pretend
        frontApp = NSWorkspace.shared.frontmostApplication.flatMap(Self.name)
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            Task { @MainActor in self?.activated(app) }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        tick()
        if !pretend { checkForUpdate() }
    }

    /// The app now in front, unless it is this one (its menu opening).
    private func activated(_ app: NSRunningApplication?) {
        guard let app, app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        frontApp = Self.name(app)
    }

    private static func name(_ app: NSRunningApplication) -> String? { app.localizedName }

    private func tick() {
        ticks += 1
        let writer = !pretend && NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == Self.keyboardWriter }
        pausedForWriter = writer
        if writer {
            link.async { [sink] in sink.disconnect() }
            dongle = nil
            sent = nil
            return
        }

        let state = MacReadings.state(frontApp: frontApp)
        shown = state
        dongle = sink.connected
        if dongle == nil {
            sent = nil
            if !looking && (ticks % Self.lookEvery == 1 || pretend) {
                looking = true
                link.async { [weak self, sink] in
                    sink.connect()
                    DispatchQueue.main.async { self?.looking = false }
                }
            }
            return
        }
        let lines = FeedLines.changes(from: sent, to: state, everything: ticks % Self.everythingEvery == 0)
        sent = state
        link.async { [sink] in sink.send(lines) }
    }

    func setOpenAtLogin(_ on: Bool) {
        do {
            if on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            updateProblem = "Couldn't change Open at Login: \(error.localizedDescription)"
        }
        openAtLogin = SMAppService.mainApp.status == .enabled
    }

    // MARK: updates, as Keyboard Writer does them

    var version: AppVersion? {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String).flatMap(AppVersion.init)
    }

    func checkForUpdate() {
        guard let running = version, !running.isLocalBuild else { return }
        Task {
            if let newer = try? await AppUpdates.newer(than: running) { update = newer }
        }
    }

    func installUpdate() {
        guard let update, !updating, let identifier = Bundle.main.bundleIdentifier else { return }
        let bundle = Bundle.main.bundleURL
        updating = true
        updateProblem = nil
        Task {
            do {
                try await AppUpdates.install(update, replacing: bundle, bundleIdentifier: identifier)
                try AppUpdates.relaunch(bundle)
                NSApp.terminate(nil)
            } catch {
                updateProblem = error.localizedDescription
                updating = false
            }
        }
    }
}
