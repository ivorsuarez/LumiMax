import CoreGraphics
import Foundation

/// A copy of a display's gamma transfer table.
struct GammaTable {
    var r: [CGGammaValue]
    var g: [CGGammaValue]
    var b: [CGGammaValue]
    var count: Int { r.count }
}

/// Multiplies the display's gamma table by a factor > 1.
/// With EDR active, values above 1.0 render in the unlocked HDR headroom.
final class GammaBooster {
    let displayID: CGDirectDisplayID
    /// The table as it was before LumiMax touched it.
    private var baseline: GammaTable?
    /// The last table LumiMax wrote, used to detect system resets.
    private var lastWritten: GammaTable?

    /// 256 samples on purpose: passing the hardware capacity (1024) makes
    /// WindowServer clamp values above 1.0 and highlights clip to white.
    private static let sampleCount: UInt32 = 256
    private static let maxTableValue = 8.0

    init(displayID: CGDirectDisplayID) {
        self.displayID = displayID
    }

    // MARK: Table I/O

    private func readLive() -> GammaTable? {
        let n = Int(Self.sampleCount)
        var r = [CGGammaValue](repeating: 0, count: n)
        var g = [CGGammaValue](repeating: 0, count: n)
        var b = [CGGammaValue](repeating: 0, count: n)
        var count: UInt32 = 0
        let err = CGGetDisplayTransferByTable(displayID, Self.sampleCount, &r, &g, &b, &count)
        guard err == .success, count > 0 else { return nil }
        let c = min(Int(count), n)
        return GammaTable(r: Array(r.prefix(c)), g: Array(g.prefix(c)), b: Array(b.prefix(c)))
    }

    private func write(_ table: GammaTable) -> Bool {
        var r = table.r
        var g = table.g
        var b = table.b
        let err = CGSetDisplayTransferByTable(displayID, UInt32(table.count), &r, &g, &b)
        return err == .success
    }

    /// Highest value in the live table, for diagnostics.
    func liveMaxValue() -> Double? {
        guard let live = readLive() else { return nil }
        return Double(max(live.r.max() ?? 0, live.g.max() ?? 0, live.b.max() ?? 0))
    }

    // MARK: Helpers

    private static func isClose(_ a: GammaTable, _ b: GammaTable, tolerance: Double) -> Bool {
        guard a.count == b.count, a.count > 0 else { return false }
        for i in 0..<a.count {
            if abs(Double(a.r[i]) - Double(b.r[i])) > tolerance { return false }
            if abs(Double(a.g[i]) - Double(b.g[i])) > tolerance { return false }
            if abs(Double(a.b[i]) - Double(b.b[i])) > tolerance { return false }
        }
        return true
    }

    /// A table with no values above 1.0 is unboosted.
    private static func looksPlain(_ table: GammaTable) -> Bool {
        let limit: CGGammaValue = 1.02
        return table.r.allSatisfy { $0 <= limit }
            && table.g.allSatisfy { $0 <= limit }
            && table.b.allSatisfy { $0 <= limit }
    }

    // MARK: Public API

    /// Captures the current table as baseline if needed and writes baseline × factor.
    @discardableResult
    func apply(factor: Double) -> Bool {
        guard let live = readLive() else { return false }

        if baseline == nil {
            baseline = live
        } else if let base = baseline {
            if let written = lastWritten {
                // System reset / profile change while boosted.
                if !Self.isClose(live, written, tolerance: 0.015), Self.looksPlain(live) {
                    baseline = live
                }
            } else {
                // Between activations: adopt a new plain table (e.g. new profile).
                if Self.looksPlain(live), !Self.isClose(live, base, tolerance: 0.02) {
                    baseline = live
                }
            }
        }
        guard let base = baseline else { return false }

        let k = max(1.0, min(factor, Self.maxTableValue))
        let limit = Self.maxTableValue
        let table = GammaTable(
            r: base.r.map { CGGammaValue(min(Double($0) * k, limit)) },
            g: base.g.map { CGGammaValue(min(Double($0) * k, limit)) },
            b: base.b.map { CGGammaValue(min(Double($0) * k, limit)) }
        )
        guard write(table) else { return false }
        lastWritten = table
        return true
    }

    /// Restores the baseline, but only if the live table is still ours.
    func restore() {
        defer { lastWritten = nil }
        guard let base = baseline, let live = readLive(), let written = lastWritten else { return }
        if Self.isClose(live, written, tolerance: 0.02) {
            _ = write(base)
        }
    }
}
