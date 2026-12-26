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
        BoostEngine.shared.start()
        if CommandLine.arguments.contains("--selftest") {
            DispatchQueue.main.async {
                BoostEngine.shared.runSelfTest()
            }
        }
        if CommandLine.arguments.contains("--panel-preview") {
            let active = CommandLine.arguments.contains("--active")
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
