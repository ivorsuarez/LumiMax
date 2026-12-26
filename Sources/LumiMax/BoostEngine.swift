import AppKit
import Carbon
import Combine
import CoreGraphics
import Foundation
import IOKit.ps
import ServiceManagement

/// Main controller of LumiMax. All calls run on the main thread.
final class BoostEngine: ObservableObject {
    static let shared = BoostEngine()

    // MARK: Preferences

    @Published var level: Double {
        didSet {
            let clamped = max(0, min(1, level))
            defaults.set(clamped, forKey: Keys.level)
            desiredFactor = 1.0 + clamped
            if isActive { tick() }
        }
    }
    @Published var launchAtLogin: Bool {
        didSet {
            guard !isSyncingLoginItem else { return }
            defaults.set(launchAtLogin, forKey: Keys.launchAtLogin)
            updateLoginItem()
        }
    }
    @Published var batteryGuard: Bool {
        didSet {
            defaults.set(batteryGuard, forKey: Keys.batteryGuard)
            if isActive { evaluateBatteryGuardNow() }
        }
    }
    @Published var lowBatteryThreshold: Int {
        didSet {
            defaults.set(lowBatteryThreshold, forKey: Keys.lowBatteryThreshold)
            if isActive { evaluateBatteryGuardNow() }
        }
    }
    @Published var autoOffMinutes: Int {
        didSet {
            defaults.set(autoOffMinutes, forKey: Keys.autoOffMinutes)
            resetAutoOffTimer()
        }
    }

    // MARK: UI state

    @Published private(set) var isActive = false
    @Published private(set) var statusMessage: String?
    @Published private(set) var infoMessage: String?
    @Published private(set) var headroom: Double = 1.0
    @Published private(set) var displayName: String = "Buscando pantalla…"
    @Published private(set) var supportsXDR = false
    @Published private(set) var appliedFactor: Double = 1.0
    @Published private(set) var onBattery = false
    @Published private(set) var batteryPercent = 100
    @Published private(set) var remainingMinutes: Int?
    @Published private(set) var isPausedForInvert = false

    var iconName: String { isActive ? "sun.max.fill" : "sun.max" }

    /// Estimated screen brightness in nits (500 nits = normal maximum of XDR panels).
    var estimatedNits: Int {
        Int((500.0 * (1.0 + max(0, min(1, level)))).rounded())
    }

    // MARK: Private state

    private enum Keys {
        static let level = "level"
        static let launchAtLogin = "launchAtLogin"
        static let batteryGuard = "batteryGuard"
        static let lowBatteryThreshold = "lowBatteryThreshold"
        static let autoOffMinutes = "autoOffMinutes"
    }

    private let defaults = UserDefaults.standard
    private let overlay: EDROverlay? = EDROverlay.create()
    private var booster: GammaBooster?
    private var targetDisplayID: CGDirectDisplayID = CGMainDisplayID()
    private var desiredFactor: Double = 1.6

    private var tickTimer: Timer?
    private var isRunning = false
    private var hotKey: HotKey?

    private var lastPowerCheck = Date.distantPast
    private var lastWatchdog = Date.distantPast
    private var lastFrame = Date.distantPast
    private var lastEDRRefresh = Date.distantPast
    private var lowHeadroomSince: Date?
    private var autoOffDeadline: Date?
    private var pausedForInvert = false
    private var isSyncingLoginItem = false

    private var workspaceObservers: [NSObjectProtocol] = []
    private var centerObservers: [NSObjectProtocol] = []
    private var distributedObservers: [NSObjectProtocol] = []
    private var signalSources: [DispatchSourceSignal] = []

    private init() {
        let d = UserDefaults.standard
        if d.object(forKey: Keys.level) == nil { d.set(0.6, forKey: Keys.level) }
        if d.object(forKey: Keys.batteryGuard) == nil { d.set(true, forKey: Keys.batteryGuard) }
        if d.object(forKey: Keys.lowBatteryThreshold) == nil { d.set(20, forKey: Keys.lowBatteryThreshold) }
        if d.object(forKey: Keys.autoOffMinutes) == nil { d.set(0, forKey: Keys.autoOffMinutes) }

        let storedLevel = max(0, min(1, d.double(forKey: Keys.level)))
        level = storedLevel
        batteryGuard = d.bool(forKey: Keys.batteryGuard)
        lowBatteryThreshold = d.integer(forKey: Keys.lowBatteryThreshold)
        autoOffMinutes = d.integer(forKey: Keys.autoOffMinutes)
        launchAtLogin = SMAppService.mainApp.status == .enabled
        desiredFactor = 1.0 + storedLevel
    }

    // MARK: Lifecycle

    func start() {
        guard !isRunning else { return }
        isRunning = true

        registerHotKey()
        installSignalHandlers()
        refreshTargetDisplay(force: true)
        updatePowerState()

        let ws = NSWorkspace.shared.notificationCenter
        let wakeNames: [Notification.Name] = [
            NSWorkspace.screensDidWakeNotification,
            NSWorkspace.didWakeNotification,
            NSWorkspace.sessionDidBecomeActiveNotification
        ]
        for name in wakeNames {
            workspaceObservers.append(ws.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.revalidateAfterEvent()
            })
        }

        centerObservers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.revalidateAfterEvent()
        })
        centerObservers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.revalidateAfterEvent()
        })

        let dnc = DistributedNotificationCenter.default()
        for name in ["com.apple.ColorSync.DeviceProfilesNotification", "com.apple.ColorSync.DisplayProfileNotification"] {
            distributedObservers.append(dnc.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
                self?.revalidateAfterEvent()
            })
        }

        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(timer, forMode: .common)
        tickTimer = timer
    }

    func shutdown() {
        if isActive {
            overlay?.disableEDR()
            booster?.restore()
            isActive = false
        } else {
            booster?.restore()
        }
        tickTimer?.invalidate()
        tickTimer = nil
        hotKey = nil
        for o in workspaceObservers { NSWorkspace.shared.notificationCenter.removeObserver(o) }
        for o in centerObservers { NotificationCenter.default.removeObserver(o) }
        for o in distributedObservers { DistributedNotificationCenter.default().removeObserver(o) }
        workspaceObservers.removeAll()
        centerObservers.removeAll()
        distributedObservers.removeAll()
    }

    private func installSignalHandlers() {
        for sig in [SIGTERM, SIGINT, SIGHUP] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler { [weak self] in
                self?.shutdown()
                exit(0)
            }
            source.resume()
            signalSources.append(source)
        }
    }

    private func registerHotKey() {
        // ⌘⌥B
        hotKey = HotKey(keyCode: UInt32(kVK_ANSI_B), modifiers: UInt32(cmdKey | optionKey)) { [weak self] in
            self?.toggle()
        }
    }

    // MARK: Public actions

    func toggle() {
        if isActive {
            deactivate(reason: nil)
        } else {
            activate()
        }
    }

    func activate() {
        refreshTargetDisplay(force: false)
        guard supportsXDR, let screen = screenForDisplay(targetDisplayID) else {
            statusMessage = "Esta pantalla no tiene modo HDR XDR. LumiMax necesita un MacBook Pro con pantalla XDR."
            return
        }
        guard let activeOverlay = overlay else {
            statusMessage = "Metal no está disponible en este Mac."
            return
        }

        updatePowerState()
        lastPowerCheck = Date()
        if batteryGuard {
            if onBattery {
                statusMessage = "Protección de batería activa. Conecta el cargador o desactívala en los ajustes."
                return
            }
            if batteryPercent <= lowBatteryThreshold {
                statusMessage = "Batería baja (\(batteryPercent)%). Carga el Mac o desactiva la protección de batería."
                return
            }
        }

        statusMessage = nil
        infoMessage = nil
        pausedForInvert = NSWorkspace.shared.accessibilityDisplayShouldInvertColors
        isActive = true
        appliedFactor = 1.0
        lowHeadroomSince = nil
        lastWatchdog = .distantPast
        lastFrame = .distantPast
        lastEDRRefresh = Date()

        activeOverlay.mount(on: screen)
        if pausedForInvert {
            infoMessage = "En pausa: Invertir colores está activado en Accesibilidad."
        } else {
            activeOverlay.enableEDR()
        }

        autoOffDeadline = autoOffMinutes > 0
            ? Date().addingTimeInterval(Double(autoOffMinutes) * 60)
            : nil
        remainingMinutes = nil
        tick()
    }

    func deactivate(reason: String?) {
        let wasActive = isActive
        isActive = false
        autoOffDeadline = nil
        remainingMinutes = nil
        pausedForInvert = false
        lowHeadroomSince = nil
        overlay?.disableEDR()
        booster?.restore()
        appliedFactor = 1.0
        headroom = 1.0
        if wasActive {
            statusMessage = reason
            if reason == nil || reason?.hasPrefix("Brillo extra apagado") == true {
                infoMessage = nil
            }
        } else if let reason {
            statusMessage = reason
        }
    }

    // MARK: Display handling

    private func isXDRCapable(_ screen: NSScreen) -> Bool {
        Double(screen.maximumPotentialExtendedDynamicRangeColorComponentValue) > 1.05
    }

    private func displayID(of screen: NSScreen) -> CGDirectDisplayID {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? CGMainDisplayID()
    }

    private func screenForDisplay(_ id: CGDirectDisplayID) -> NSScreen? {
        NSScreen.screens.first { displayID(of: $0) == id }
    }

    private func refreshTargetDisplay(force: Bool) {
        let screens = NSScreen.screens
        guard !screens.isEmpty else {
            supportsXDR = false
            displayName = "Sin pantalla"
            return
        }
        let candidates = screens.filter { isXDRCapable($0) }
        let builtIn = candidates.first { CGDisplayIsBuiltin(displayID(of: $0)) != 0 }
        let chosen = builtIn ?? candidates.first ?? NSScreen.main ?? screens[0]
        let chosenID = displayID(of: chosen)

        if force || chosenID != targetDisplayID {
            if isActive {
                deactivate(reason: nil)
            }
            targetDisplayID = chosenID
            booster = GammaBooster(displayID: chosenID)
            if isActive, let screen = screenForDisplay(chosenID) {
                overlay?.mount(on: screen)
            }
        }
        supportsXDR = !candidates.isEmpty
        displayName = candidates.isEmpty
            ? "\(chosen.localizedName) · sin XDR"
            : chosen.localizedName
        if let screen = screenForDisplay(targetDisplayID) {
            updateHeadroom(screen)
        }
    }

    private func updateHeadroom(_ screen: NSScreen) {
        let h = max(1.0, Double(screen.maximumExtendedDynamicRangeColorComponentValue))
        if abs(h - headroom) > 0.01 {
            headroom = h
        }
    }

    private func revalidateAfterEvent() {
        refreshTargetDisplay(force: false)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.tick()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            self?.tick()
        }
        tick()
    }

    // MARK: Timer tick

    private func tick() {
        guard isRunning else { return }
        let now = Date()

        if now.timeIntervalSince(lastPowerCheck) > 2.0 {
            updatePowerState()
            lastPowerCheck = now
        }

        guard isActive else { return }

        if let screen = screenForDisplay(targetDisplayID) {
            updateHeadroom(screen)
        }

        // Battery protection while active.
        if batteryGuard {
            if onBattery {
                deactivate(reason: "Brillo extra apagado: el Mac usa la batería.")
                return
            }
            if batteryPercent <= lowBatteryThreshold {
                deactivate(reason: "Brillo extra apagado: batería baja (\(batteryPercent)%).")
                return
            }
        }

        // Auto-off timer.
        if let deadline = autoOffDeadline {
            let left = deadline.timeIntervalSince(now)
            if left <= 0 {
                deactivate(reason: "Brillo extra apagado por el temporizador.")
                return
            }
            let mins = max(1, Int(ceil(left / 60)))
            if remainingMinutes != mins { remainingMinutes = mins }
        } else if remainingMinutes != nil {
            remainingMinutes = nil
        }

        // Pause while "Invert colors" is on: boosting would darken the screen.
        let invert = NSWorkspace.shared.accessibilityDisplayShouldInvertColors
        if invert != pausedForInvert {
            pausedForInvert = invert
            if invert {
                overlay?.disableEDR()
                booster?.restore()
                appliedFactor = 1.0
                infoMessage = "En pausa: Invertir colores está activado en Accesibilidad."
            } else {
                infoMessage = nil
                lastWatchdog = .distantPast
            }
        }
        guard !pausedForInvert, let screen = screenForDisplay(targetDisplayID) else { return }

        // Make sure the overlay is still on the right screen.
        overlay?.mount(on: screen)

        let h = max(1.0, Double(screen.maximumExtendedDynamicRangeColorComponentValue))
        let target = desiredFactor
        let factor = min(target, max(1.0, h))

        if factor >= 1.001 {
            lowHeadroomSince = nil
            if infoMessage == "Esperando al modo HDR de la pantalla…" { infoMessage = nil }
            let needsApply = abs(factor - appliedFactor) > 0.005
                || now.timeIntervalSince(lastWatchdog) > 1.0
            if needsApply {
                if booster?.apply(factor: factor) == true {
                    appliedFactor = factor
                } else {
                    infoMessage = "No se pudo aplicar el ajuste de color en esta pantalla."
                }
                lastWatchdog = now
            }
        } else {
            // EDR headroom has not arrived yet.
            if lowHeadroomSince == nil { lowHeadroomSince = now }
            if now.timeIntervalSince(lastEDRRefresh) > 3.0 {
                overlay?.refreshEDR()
                lastEDRRefresh = now
            }
            if let since = lowHeadroomSince, now.timeIntervalSince(since) > 6.0 {
                infoMessage = "Esperando al modo HDR de la pantalla…"
            }
        }

        if now.timeIntervalSince(lastFrame) > 2.0 {
            overlay?.renderFrame()
            lastFrame = now
        }
    }

    // MARK: Power

    private func evaluateBatteryGuardNow() {
        guard isActive else { return }
        updatePowerState()
        lastPowerCheck = Date()
        tick()
    }

    private func updatePowerState() {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else { return }
        if let type = IOPSGetProvidingPowerSourceType(blob)?.takeUnretainedValue() {
            onBattery = (type as String) == (kIOPSBatteryPowerValue as String)
        }
        if let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] {
            for source in list {
                guard let info = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any] else { continue }
                if let current = info[kIOPSCurrentCapacityKey as String] as? Int,
                   let maximum = info[kIOPSMaxCapacityKey as String] as? Int,
                   maximum > 0 {
                    let pct = Int((Double(current) / Double(maximum) * 100.0).rounded())
                    if pct != batteryPercent { batteryPercent = pct }
                    break
                }
            }
        }
    }

    // MARK: Login item

    private func updateLoginItem() {
        let service = SMAppService.mainApp
        do {
            if launchAtLogin {
                if service.status != .enabled {
                    try service.register()
                }
            } else {
                if service.status == .enabled || service.status == .requiresApproval {
                    try service.unregister()
                }
            }
        } catch {
            statusMessage = "No se pudo cambiar el inicio automático: \(error.localizedDescription)"
            isSyncingLoginItem = true
            launchAtLogin = (service.status == .enabled)
            isSyncingLoginItem = false
        }
    }

    // MARK: Diagnostics

    /// Console self-test: `LumiMax.app/Contents/MacOS/LumiMax --selftest [seconds]`
    func runSelfTest(seconds: Double = 4.0) {
        func report(_ text: String) {
            print(text)
            fflush(stdout)
        }
        report("LumiMax self-test")
        report("  display: \(displayName) | supportsXDR=\(supportsXDR) | potentialHeadroom=\(headroom)")
        report("  battery: onBattery=\(onBattery) percent=\(batteryPercent) guard=\(batteryGuard)")
        let before = booster?.liveMaxValue()
        report("  gamma before: max=\(before.map { String(format: "%.3f", $0) } ?? "nil")")
        activate()
        report("  activate: isActive=\(isActive) status=\(statusMessage ?? "-")")
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self else { return }
            let during = self.booster?.liveMaxValue()
            report("  boosted: isActive=\(self.isActive) headroom=\(String(format: "%.2f", self.headroom)) appliedFactor=\(String(format: "%.2f", self.appliedFactor)) gammaMax=\(during.map { String(format: "%.3f", $0) } ?? "nil")")
            report("  info: \(self.infoMessage ?? "-")")
            self.deactivate(reason: nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                guard let self else { return }
                let after = self.booster?.liveMaxValue()
                report("  deactivated: isActive=\(self.isActive) headroom=\(String(format: "%.2f", self.headroom)) gammaMax=\(after.map { String(format: "%.3f", $0) } ?? "nil")")
                self.shutdown()
                exit(0)
            }
        }
    }

    // MARK: Auto-off timer

    private func resetAutoOffTimer() {
        guard isActive else { return }
        autoOffDeadline = autoOffMinutes > 0
            ? Date().addingTimeInterval(Double(autoOffMinutes) * 60)
            : nil
        remainingMinutes = nil
    }
}
