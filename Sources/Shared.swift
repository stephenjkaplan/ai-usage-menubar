import Cocoa
import Security

// MARK: - Keychain (each service gets its own item owned by this app)

enum Keychain {
    static func get(_ service: String) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    static func set(_ service: String, _ v: String) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                   kSecAttrService as String: service]
        SecItemDelete(base as CFDictionary)
        var add = base
        add[kSecValueData as String] = v.data(using: .utf8)!
        SecItemAdd(add as CFDictionary, nil)
    }
}

// MARK: - Small UI helpers

func prompt(_ title: String, _ info: String, _ initial: String, secure: Bool) -> String? {
    NSApp.activate(ignoringOtherApps: true)
    let a = NSAlert(); a.messageText = title; a.informativeText = info
    a.addButton(withTitle: "Save"); a.addButton(withTitle: "Cancel")
    let f: NSTextField = secure ? NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
                                : NSTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
    f.stringValue = initial
    a.accessoryView = f
    a.window.initialFirstResponder = f
    return a.runModal() == .alertFirstButtonReturn ? f.stringValue : nil
}

func infoItem(_ s: String, bold: Bool = false) -> NSMenuItem {
    let mi = NSMenuItem(title: s, action: nil, keyEquivalent: "")
    if bold { mi.attributedTitle = NSAttributedString(string: s, attributes: [.font: NSFont.boldSystemFont(ofSize: 13)]) }
    mi.isEnabled = false
    return mi
}

func actionItem(_ title: String, _ sel: Selector, _ target: AnyObject, key: String = "") -> NSMenuItem {
    let mi = NSMenuItem(title: title, action: sel, keyEquivalent: key)
    mi.target = target
    return mi
}

func quitItem() -> NSMenuItem {
    NSMenuItem(title: "Quit Usage Bar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
}

/// Submenu with a checkmark on the selected option (item.tag = option index).
func choiceItem(_ title: String, options: [String], selected: Int, target: AnyObject, action: Selector) -> NSMenuItem {
    let sub = NSMenu()
    for (i, n) in options.enumerated() {
        let mi = NSMenuItem(title: n, action: action, keyEquivalent: "")
        mi.tag = i; mi.state = i == selected ? .on : .off; mi.target = target
        sub.addItem(mi)
    }
    let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
    item.submenu = sub
    return item
}

func loadLogo(_ name: String) -> NSImage? {
    Bundle.main.url(forResource: name, withExtension: "svg").flatMap { NSImage(contentsOf: $0) }
}

func barColor(_ pct: Double, normal: NSColor) -> NSColor {
    pct >= 90 ? .systemRed : pct >= 75 ? .systemOrange : normal
}

/// Menu bar image: logo, optionally followed by 1–2 thin usage bars (percents 0–100).
func statusImage(logo: NSImage?, bars: [Double]) -> NSImage {
    let h: CGFloat = 18, logoSize: CGFloat = 15
    let barW: CGFloat = 30, barH: CGFloat = 4, gap: CGFloat = 3
    let w = logoSize + (bars.isEmpty ? 0 : 5 + barW)
    let img = NSImage(size: NSSize(width: w, height: h), flipped: false) { _ in
        if let logo = logo {
            let lr = NSRect(x: 0, y: (h - logoSize) / 2, width: logoSize, height: logoSize)
            logo.draw(in: lr)
            NSColor.labelColor.set()
            lr.fill(using: .sourceAtop)      // tint to match light/dark menu bar
        }
        let total = CGFloat(bars.count) * barH + CGFloat(max(bars.count - 1, 0)) * gap
        var y = (h + total) / 2 - barH
        for p in bars {
            let track = NSRect(x: logoSize + 5, y: y, width: barW, height: barH)
            NSColor.labelColor.withAlphaComponent(0.28).setFill()
            NSBezierPath(roundedRect: track, xRadius: 2, yRadius: 2).fill()
            let frac = CGFloat(min(max(p, 0), 100) / 100)
            if frac > 0 {
                var fill = track; fill.size.width = max(barH, barW * frac)
                barColor(p, normal: .labelColor).setFill()
                NSBezierPath(roundedRect: fill, xRadius: 2, yRadius: 2).fill()
            }
            y -= barH + gap
        }
        return true
    }
    img.isTemplate = false
    return img
}

/// A dropdown row: label, percent, progress bar, small caption.
final class BarView: NSView {
    let label: String, pct: Double, caption: String
    init(label: String, pct: Double, caption: String) {
        self.label = label; self.pct = pct; self.caption = caption
        super.init(frame: NSRect(x: 0, y: 0, width: 280, height: 48))
    }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ dirtyRect: NSRect) {
        let left: CGFloat = 14, w = bounds.width - 28
        let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.labelColor]
        label.draw(at: NSPoint(x: left, y: 29), withAttributes: attrs)
        let ps = NSAttributedString(string: String(format: "%.0f%%", pct), attributes: attrs)
        ps.draw(at: NSPoint(x: left + w - ps.size().width, y: 29))
        let track = NSRect(x: left, y: 19, width: w, height: 6)
        NSColor.labelColor.withAlphaComponent(0.15).setFill()
        NSBezierPath(roundedRect: track, xRadius: 3, yRadius: 3).fill()
        let frac = CGFloat(min(max(pct, 0), 100) / 100)
        if frac > 0 {
            var fill = track; fill.size.width = max(6, w * frac)
            barColor(pct, normal: .controlAccentColor).setFill()
            NSBezierPath(roundedRect: fill, xRadius: 3, yRadius: 3).fill()
        }
        caption.draw(at: NSPoint(x: left, y: 3),
                     withAttributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor])
    }
}

func relativeReset(_ d: Date?) -> String {
    guard let d = d else { return "" }
    let s = d.timeIntervalSinceNow
    if s <= 0 { return "Resets soon" }
    if s < 24 * 3600 {
        let h = Int(s) / 3600, m = (Int(s) % 3600) / 60
        return h > 0 ? "Resets in \(h) hr \(m) min" : "Resets in \(m) min"
    }
    let f = DateFormatter(); f.dateFormat = "EEE h:mm a"
    return "Resets \(f.string(from: d))"
}

func timeString(_ d: Date) -> String {
    let f = DateFormatter(); f.timeStyle = .short
    return f.string(from: d)
}
