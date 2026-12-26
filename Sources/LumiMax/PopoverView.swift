import SwiftUI
import AppKit

struct PopoverView: View {
    @EnvironmentObject private var engine: BoostEngine
    @StateObject private var updater = UpdateChecker.shared

    private let amber = Color(red: 1.0, green: 0.60, blue: 0.18)
    private let coral = Color(red: 0.96, green: 0.34, blue: 0.20)

    private var factor: Double { 1.0 + max(0, min(1, engine.level)) }

    private var levelLabel: String {
        if engine.level < 0.005 { return "Sin brillo extra" }
        return String(format: "×%.2f · ≈ %d nits", factor, engine.estimatedNits)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            powerButton

            if let version = updater.availableVersion {
                updateBanner(version: version)
            }

            if let message = engine.statusMessage {
                banner(message, icon: "exclamationmark.triangle.fill", tint: amber)
            }
            if engine.isActive, let info = engine.infoMessage {
                banner(info, icon: "info.circle.fill", tint: Color(red: 0.35, green: 0.62, blue: 1.0))
            }

            levelSection
            Divider().overlay(Color.white.opacity(0.10))
            settingsSection
            Divider().overlay(Color.white.opacity(0.10))
            footer
        }
        .padding(14)
        .frame(width: 330)
        .environment(\.colorScheme, .dark)
        .background(background)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
        )
    }

    // MARK: Background

    private var background: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.045, green: 0.065, blue: 0.17),
                    Color(red: 0.065, green: 0.10, blue: 0.28)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [amber.opacity(0.30), .clear],
                center: .topTrailing,
                startRadius: 8,
                endRadius: 260
            )
            RadialGradient(
                colors: [Color(red: 0.20, green: 0.36, blue: 1.0).opacity(0.22), .clear],
                center: .bottomLeading,
                startRadius: 10,
                endRadius: 280
            )
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(LinearGradient(
                        colors: [Color(red: 1.0, green: 0.72, blue: 0.20), Color(red: 1.0, green: 0.42, blue: 0.16)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
                    .frame(width: 34, height: 34)
                Image(systemName: "sun.max.fill")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text("LumiMax")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                Text(engine.displayName)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.60))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            Text(engine.isActive ? "ACTIVADO" : "NORMAL")
                .font(.system(size: 9, weight: .bold))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    Capsule().fill(engine.isActive ? amber.opacity(0.24) : Color.white.opacity(0.12))
                )
                .foregroundStyle(engine.isActive ? amber : Color.white.opacity(0.68))
        }
    }

    // MARK: Power button

    private var powerButton: some View {
        Button(action: { engine.toggle() }) {
            HStack(spacing: 8) {
                Image(systemName: engine.isActive ? "sun.max.fill" : "sun.max")
                    .font(.system(size: 14, weight: .semibold))
                Text(engine.isActive ? "Desactivar brillo extra" : "Activar brillo extra")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Text("⌘⌥B")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .opacity(0.80)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .frame(height: 38)
        }
        .buttonStyle(.borderedProminent)
        .tint(engine.isActive ? coral : amber)
        .controlSize(.large)
    }

    // MARK: Level

    private var levelSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("Brillo extra")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white)
                Spacer()
                Text(levelLabel)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.72))
            }
            Slider(value: $engine.level, in: 0...1)
                .tint(amber)
            HStack {
                Text("Normal · 500 nits")
                Spacer()
                Text("Máximo · 1000 nits")
            }
            .font(.system(size: 10))
            .foregroundStyle(.white.opacity(0.42))

            HStack(spacing: 5) {
                Image(systemName: engine.supportsXDR ? "checkmark.seal.fill" : "xmark.seal")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(engine.supportsXDR ? Color(red: 0.42, green: 0.85, blue: 0.52) : Color.white.opacity(0.5))
                Text(headroomLabel)
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.64))
            }
        }
    }

    private var headroomLabel: String {
        if !engine.supportsXDR {
            return "Pantalla sin HDR XDR detectada"
        }
        if engine.headroom > 1.05 {
            return String(format: "HDR XDR disponible: ×%.1f de margen", engine.headroom)
        }
        return "Pantalla XDR compatible"
    }

    // MARK: Settings

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("AJUSTES")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.48))

            Toggle("Iniciar al arrancar", isOn: $engine.launchAtLogin)
                .toggleStyle(.switch)
                .tint(amber)
                .controlSize(.small)
                .font(.callout)
                .foregroundStyle(.white)

            Toggle("Protección de batería", isOn: $engine.batteryGuard)
                .toggleStyle(.switch)
                .tint(amber)
                .controlSize(.small)
                .font(.callout)
                .foregroundStyle(.white)

            if engine.batteryGuard {
                HStack(spacing: 6) {
                    Text("Apagar con batería o por debajo de")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.62))
                    Spacer()
                    Stepper(value: $engine.lowBatteryThreshold, in: 5...50, step: 5) {
                        Text("\(engine.lowBatteryThreshold) %")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.white)
                    }
                    .controlSize(.small)
                    .fixedSize()
                }
                .padding(.leading, 4)
            }

            HStack {
                Text("Apagado automático")
                    .font(.callout)
                    .foregroundStyle(.white)
                Spacer()
                Picker("Apagado automático", selection: $engine.autoOffMinutes) {
                    Text("Sin límite").tag(0)
                    Text("15 min").tag(15)
                    Text("30 min").tag(30)
                    Text("60 min").tag(60)
                    Text("2 horas").tag(120)
                }
                .labelsHidden()
                .frame(width: 118)
                .controlSize(.small)
            }

            if engine.isActive, let mins = engine.remainingMinutes {
                Text("Se apagará en \(mins) min")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.62))
                    .padding(.leading, 4)
            }

            if engine.isActive {
                HStack(spacing: 5) {
                    Image(systemName: "bolt.batteryblock")
                        .font(.system(size: 10))
                    Text(engine.onBattery
                         ? "Batería: \(engine.batteryPercent) %"
                         : "Cargador conectado · batería: \(engine.batteryPercent) %")
                        .font(.caption2)
                }
                .foregroundStyle(.white.opacity(0.62))
                .padding(.leading, 4)
            }
        }
    }

    // MARK: Footer

    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("v\(UpdateChecker.currentVersion) · Gratis")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.42))
                    .help("Sin cuentas, sin anuncios y sin telemetría.")
                Spacer(minLength: 4)
                Button(action: { updater.checkNow() }) {
                    if updater.isChecking {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Text("Buscar actualizaciones")
                    }
                }
                .buttonStyle(.plain)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.72))
                .help("Comprueba si hay una versión nueva publicada en GitHub Releases.")
                Button("Salir") {
                    NSApp.terminate(nil)
                }
                .buttonStyle(.plain)
                .font(.caption.weight(.medium))
                .foregroundStyle(amber)
            }
            if let message = updater.manualMessage {
                Text(message)
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.62))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Update notice

    private func updateBanner(version: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(amber)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Nueva versión v\(version) disponible")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                    Text("Publicada en GitHub Releases")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.60))
                }
                Spacer(minLength: 4)
                Button("Ver") {
                    if let url = updater.availableURL {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(amber)
                .controlSize(.small)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
            }
            HStack {
                Spacer()
                Button("Omitir esta versión") {
                    updater.skipAvailable()
                }
                .buttonStyle(.plain)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.55))
            }
        }
        .padding(9)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(amber.opacity(0.16))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(amber.opacity(0.35), lineWidth: 1)
        )
    }

    private func banner(_ text: String, icon: String, tint: Color) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)
                .padding(.top, 1)
            Text(text)
                .font(.caption)
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(tint.opacity(0.16)))
    }
}
