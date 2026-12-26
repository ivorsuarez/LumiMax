import SwiftUI
import AppKit

@main
struct LumiMaxApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var engine = BoostEngine.shared

    var body: some Scene {
        MenuBarExtra {
            PopoverView()
                .environmentObject(engine)
        } label: {
            Image(systemName: engine.iconName)
        }
        .menuBarExtraStyle(.window)
    }
}

final class PreviewWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var previewWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let args = CommandLine.arguments

        // Console mode: check GitHub Releases for a newer version and exit.
        if args.contains("--check-updates") {
            var override: String?
            if let index = args.firstIndex(of: "--check-updates"),
               index + 1 < args.count,
               !args[index + 1].hasPrefix("--") {
                override = args[index + 1]
            }
            UpdateChecker.shared.runCLI(currentVersionOverride: override) {
                exit(0)
            }
            return
        }

        BoostEngine.shared.start()
        if !args.contains("--panel-preview") && !args.contains("--selftest") {
            UpdateChecker.shared.checkIfDue()
        }

        if args.contains("--selftest") {
            DispatchQueue.main.async {
                BoostEngine.shared.runSelfTest()
            }
        }
        if args.contains("--panel-preview") {
            let active = args.contains("--active")
            if args.contains("--fake-update") {
                UpdateChecker.shared.previewSimulateUpdate()
            }
            DispatchQueue.main.async { [weak self] in
                self?.showPanelPreview(active: active)
            }
        }
    }

    /// Dev helper: shows the panel in a normal window, for README screenshots.
    private func showPanelPreview(active: Bool) {
        let engine = BoostEngine.shared
        if active { engine.activate() }
        let hosting = NSHostingView(rootView: PopoverView().environmentObject(engine))
        let size = hosting.fittingSize
        hosting.frame = NSRect(origin: .zero, size: size)
        let window = PreviewWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.contentView = hosting
        window.center()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        previewWindow = window
    }

    func applicationWillTerminate(_ notification: Notification) {
        BoostEngine.shared.shutdown()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
