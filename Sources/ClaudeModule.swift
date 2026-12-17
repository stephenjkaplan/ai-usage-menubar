import Cocoa

// Claude plan usage (subscription), shown as bars.
//
// Data source: Claude Code's documented status line feature. claude-statusline.sh is set as
// Claude Code's `statusLine` command; Claude Code pipes it JSON that includes `rate_limits`
// (five_hour / seven_day: used_percentage 0–100, resets_at epoch seconds) and the script saves
// it to ~/.cache/usagebar/claude.json. This module just watches that file: no tokens, no network.
// Numbers therefore update while Claude Code is in use.

struct Limit {
    let key: String
    let label: String
    let pct: Double        // 0–100
    let resets: Date?
}

private let dataPath = NSString(string: "~/.cache/usagebar/claude.json").expandingTildeInPath

private let labelMap: [String: String] = [
    "five_hour": "Current session (5 hr)",
    "seven_day": "Weekly · all models",
    "seven_day_opus": "Weekly · Opus",
    "seven_day_sonnet": "Weekly · Sonnet",
    "spend_limit": "Spend limit",
]

/// Reads the saved snapshot. Windows whose reset time has passed are dropped (their usage is back to 0).
func readClaudeSnapshot() -> (limits: [Limit], updated: Date)? {
    guard let data = FileManager.default.contents(atPath: dataPath),
          let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let rl = root["rate_limits"] as? [String: Any] else { return nil }
    let updated = Date(timeIntervalSince1970: (root["updated"] as? Double) ?? 0)
    var limits: [Limit] = []
    for (k, v) in rl {
        guard let o = v as? [String: Any], let u = (o["used_percentage"] as? NSNumber)?.doubleValue else { continue }
        let resets = (o["resets_at"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) }
        if let r = resets, r < Date() { continue }
        limits.append(Limit(key: k, label: labelMap[k] ?? k.replacingOccurrences(of: "_", with: " ").capitalized,
                            pct: min(max(u, 0), 100), resets: resets))
    }
    let order = ["five_hour", "seven_day", "seven_day_opus", "seven_day_sonnet", "spend_limit"]
    limits.sort {
        let a = order.firstIndex(of: $0.key) ?? 99, b = order.firstIndex(of: $1.key) ?? 99
        return a != b ? a < b : $0.key < $1.key
    }
    return (limits, updated)
}

final class ClaudeModule: NSObject {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let logo = loadLogo("claude")
    var limits: [Limit] = []
    var updated: Date?
    var hasFile = false
    var lastSignature = ""
    var timer: Timer?

    // What the menu bar shows.
    static let modes = ["Session bar", "Weekly bar", "Session + weekly bars",
                        "Session %", "Weekly %", "Session % · Weekly %"]
    var mode: Int {
        get { UserDefaults.standard.integer(forKey: "claude.mode") }
        set { UserDefaults.standard.set(newValue, forKey: "claude.mode") }
    }

    func start() {
        refresh()
        // Cheap local file read, so poll often: the bars move as you use Claude Code.
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.refresh() }
    }

    @objc func refresh() {
        let snap = readClaudeSnapshot()
        hasFile = snap != nil
        limits = snap?.limits ?? []
        updated = snap?.updated
        // Redraw when data changes, or when a minute passes (reset countdowns / "as of" text).
        let sig = limits.map { "\($0.key):\($0.pct)" }.joined(separator: ",") + "|\(Int(Date().timeIntervalSince1970) / 60)|\(hasFile)"
        if sig != lastSignature { lastSignature = sig; rebuild() }
    }

    @objc func pickMode(_ s: NSMenuItem) { mode = s.tag; lastSignature = ""; refresh() }
    @objc func openUsagePage() { NSWorkspace.shared.open(URL(string: "https://claude.ai/settings/usage")!) }

    func pct(_ key: String) -> Double? { limits.first { $0.key == key }?.pct }

    func rebuild() {
        let s = pct("five_hour"), w = pct("seven_day")
        var bars: [Double] = [], title = ""
        switch mode {
        case 0: bars = [s].compactMap { $0 }
        case 1: bars = [w].compactMap { $0 }
        case 2: bars = [s, w].compactMap { $0 }
        case 3: title = s.map { String(format: " %.0f%%", $0) } ?? ""
        case 4: title = w.map { String(format: " %.0f%%", $0) } ?? ""
        default:
            let parts = [s, w].compactMap { $0 }.map { String(format: "%.0f%%", $0) }
            title = parts.isEmpty ? "" : " " + parts.joined(separator: " · ")
        }
        if !hasFile { title = " –" }
        item.button?.image = statusImage(logo: logo, bars: bars)
        item.button?.imagePosition = .imageLeft
        item.button?.title = title

        let m = NSMenu()
        m.addItem(infoItem("Claude plan usage", bold: true))
        if !hasFile {
            m.addItem(infoItem("Waiting for Claude Code…"))
            m.addItem(infoItem("Send a message in Claude Code to start."))
        } else if limits.isEmpty {
            m.addItem(infoItem("No active limit windows right now."))
        }
        for l in limits {
            let mi = NSMenuItem()
            mi.view = BarView(label: l.label, pct: l.pct, caption: relativeReset(l.resets))
            m.addItem(mi)
        }
        if let t = updated {
            m.addItem(.separator())
            let age = Int(Date().timeIntervalSince(t) / 60)
            m.addItem(infoItem("As of \(timeString(t))" + (age >= 2 ? " (\(age) min ago, updates while Claude Code runs)" : "")))
        }
        m.addItem(.separator())
        m.addItem(choiceItem("Menu Bar Shows", options: ClaudeModule.modes, selected: mode, target: self, action: #selector(pickMode(_:))))
        m.addItem(actionItem("Open Claude Usage Settings", #selector(openUsagePage), self))
        m.addItem(.separator())
        m.addItem(quitItem())
        item.menu = m
    }
}
