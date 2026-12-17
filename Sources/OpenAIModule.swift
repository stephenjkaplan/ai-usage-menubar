import Cocoa
import Security

// MARK: - API

struct Usage {
    var today = 0.0, week = 0.0, month = 0.0
    var byProject: [(name: String, month: Double)] = []
}

enum APIError: Error, LocalizedError {
    case noKey, http(Int, String), bad
    var errorDescription: String? {
        switch self {
        case .noKey: return "No admin key set"
        case .http(let c, let m): return "HTTP \(c): \(m)"
        case .bad: return "Unexpected response"
        }
    }
}

func get(_ path: String, _ query: [URLQueryItem], key: String) async throws -> [String: Any] {
    var c = URLComponents(string: "https://api.openai.com\(path)")!
    c.queryItems = query
    var r = URLRequest(url: c.url!)
    r.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
    let (data, resp) = try await URLSession.shared.data(for: r)
    let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
    let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    guard code == 200, let j = json else {
        let msg = ((json?["error"] as? [String: Any])?["message"] as? String) ?? "request failed"
        throw APIError.http(code, msg)
    }
    return j
}

func fetchUsage(key: String, projectFilter: String) async throws -> Usage {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "UTC")!   // OpenAI buckets are UTC days
    let now = Date()
    let monthStart = cal.date(from: cal.dateComponents([.year, .month], from: now))!
    let todayStart = cal.startOfDay(for: now)
    let weekStart = cal.date(byAdding: .day, value: -6, to: todayStart)!

    // project id -> name
    var names: [String: String] = [:]
    var after: String? = nil
    repeat {
        var q = [URLQueryItem(name: "limit", value: "100")]
        if let a = after { q.append(.init(name: "after", value: a)) }
        let j = try await get("/v1/organization/projects", q, key: key)
        for p in (j["data"] as? [[String: Any]]) ?? [] {
            if let id = p["id"] as? String, let n = p["name"] as? String { names[id] = n }
        }
        after = (j["has_more"] as? Bool == true) ? j["last_id"] as? String : nil
    } while after != nil

    let filter = projectFilter.trimmingCharacters(in: .whitespaces).lowercased()
    var u = Usage()
    var perProject: [String: Double] = [:]
    var page: String? = nil
    repeat {
        var q = [URLQueryItem(name: "start_time", value: String(Int(monthStart.timeIntervalSince1970))),
                 URLQueryItem(name: "bucket_width", value: "1d"),
                 URLQueryItem(name: "limit", value: "31"),
                 URLQueryItem(name: "group_by", value: "project_id")]
        if let p = page { q.append(.init(name: "page", value: p)) }
        let j = try await get("/v1/organization/costs", q, key: key)
        for b in (j["data"] as? [[String: Any]]) ?? [] {
            let start = Date(timeIntervalSince1970: (b["start_time"] as? Double) ?? 0)
            for r in (b["results"] as? [[String: Any]]) ?? [] {
                let amt = ((r["amount"] as? [String: Any])?["value"] as? Double) ?? 0
                let pid = r["project_id"] as? String ?? ""
                let name = names[pid] ?? (pid.isEmpty ? "(no project)" : pid)
                if !filter.isEmpty && !name.lowercased().contains(filter) { continue }
                u.month += amt
                if start >= weekStart { u.week += amt }
                if start >= todayStart { u.today += amt }
                perProject[name, default: 0] += amt
            }
        }
        page = (j["has_more"] as? Bool == true) ? j["next_page"] as? String : nil
    } while page != nil
    u.byProject = perProject.map { ($0.key, $0.value) }.sorted { $0.1 > $1.1 }
    return u
}

// MARK: - Module

private let keyService = "UsageBar.OpenAIAdminKey"

func money(_ v: Double) -> String { String(format: "$%.2f", v) }

final class OpenAIModule: NSObject {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let logo = loadLogo("openai")
    var usage: Usage?
    var error: String?
    var updated: Date?
    var timer: Timer?

    static let horizons = ["Today", "Last 7 days", "This month"]
    var horizon: Int {
        get { UserDefaults.standard.integer(forKey: "openai.horizon") }
        set { UserDefaults.standard.set(newValue, forKey: "openai.horizon") }
    }
    var filter: String {
        get { UserDefaults.standard.string(forKey: "openai.projectFilter") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "openai.projectFilter") }
    }

    func start() {
        rebuild()
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in self?.refresh() }
        if Keychain.get(keyService) == nil { setKey() }
    }

    @objc func refresh() {
        guard let key = Keychain.get(keyService) else { error = "No admin key set"; rebuild(); return }
        let f = filter
        Task { @MainActor in
            do { usage = try await fetchUsage(key: key, projectFilter: f); error = nil; updated = Date() }
            catch { self.error = error.localizedDescription }
            rebuild()
        }
    }

    @objc func pickHorizon(_ s: NSMenuItem) { horizon = s.tag; rebuild() }

    func rebuild() {
        var title = " …"
        if error != nil { title = " ⚠︎" }
        else if let u = usage { title = " " + money([u.today, u.week, u.month][horizon]) }
        item.button?.image = statusImage(logo: logo, bars: [])
        item.button?.imagePosition = .imageLeft
        item.button?.title = title

        let m = NSMenu()
        m.addItem(infoItem("OpenAI API · \(filter.isEmpty ? "all projects" : filter)", bold: true))
        if let e = error { m.addItem(infoItem("⚠︎ \(e)")) }
        if let u = usage {
            m.addItem(infoItem("Today:        \(money(u.today))"))
            m.addItem(infoItem("Last 7 days:  \(money(u.week))"))
            m.addItem(infoItem("This month:   \(money(u.month))"))
            if u.byProject.count > 1 {
                m.addItem(.separator()); m.addItem(infoItem("By project (month)"))
                for p in u.byProject.prefix(8) { m.addItem(infoItem("   \(p.name): \(money(p.month))")) }
            }
        }
        if let t = updated { m.addItem(.separator()); m.addItem(infoItem("Updated \(timeString(t))  (UTC days)")) }
        m.addItem(.separator())
        m.addItem(actionItem("Refresh", #selector(refresh), self, key: "r"))
        m.addItem(choiceItem("Menu Bar Shows", options: OpenAIModule.horizons, selected: horizon, target: self, action: #selector(pickHorizon(_:))))
        m.addItem(actionItem("Set Admin Key…", #selector(setKey), self))
        m.addItem(actionItem("Set Project Filter…", #selector(setFilter), self))
        m.addItem(actionItem("Open OpenAI Usage Page", #selector(openUsage), self))
        m.addItem(.separator())
        m.addItem(quitItem())
        item.menu = m
    }

    @objc func setKey() {
        if let k = prompt("OpenAI Admin Key",
                          "Usage/cost data needs an Admin key (sk-admin-…), created at platform.openai.com → Settings → Admin keys. Stored in your Keychain.",
                          "", secure: true), !k.isEmpty {
            Keychain.set(keyService, k.trimmingCharacters(in: .whitespacesAndNewlines)); refresh()
        }
    }
    @objc func setFilter() {
        if let f = prompt("Project filter", "Only count projects whose name contains this text. Leave empty for the whole organization.", filter, secure: false) {
            filter = f; refresh()
        }
    }
    @objc func openUsage() { NSWorkspace.shared.open(URL(string: "https://platform.openai.com/usage")!) }
}
