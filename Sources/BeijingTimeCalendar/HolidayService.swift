import Foundation

// MARK: - 节假日数据服务（网络为主 + 内置兜底 + 磁盘缓存）

/// 运行时获取法定节假日（休/班），替代旧版硬编码集合。
///
/// 策略：启动时优先使用磁盘缓存并联网更新；网络不可用时回退到内置数据兜底。
/// 成功联网后每 7 天节流一次。数据源依次降级（主源 → 两个 CDN 备份）。
///
/// `Holidays.kind()` 同步读取本服务的 `rest`/`work` 集合，因此现有 `DayInfoBuilder`
/// 与视图层无需改动签名 —— 只要持有本 ObservableObject 即可在数据更新后自动重绘。
@MainActor
final class HolidayService: ObservableObject {

    static let shared = HolidayService()

    /// 键格式 "yyyy-M-d"，与 `Holidays.kind` 一致（无前导零）
    @Published private(set) var rest: Set<String> = []
    @Published private(set) var work: Set<String> = []

    /// 上次成功联网时间（仅联网成功才更新；读缓存/兜底不更新）
    @Published private(set) var lastFetch: Date?

    /// 当前是否正在联网刷新（供设置面板按钮 disabled 与 UI 提示）
    @Published private(set) var isRefreshing = false

    /// 最近一次刷新是否失败（失败时提示「使用内置数据」）
    @Published private(set) var lastRefreshFailed = false

    /// 已有数据的年份（缓存 / 内置兜底 / 联网成功）
    private var loadedYears: Set<Int> = []
    /// 正在联网拉取的年份，避免启动和翻页同时重复请求同一年
    private var fetchingYears: Set<Int> = []
    private var refreshTask: Task<Void, Never>?

    /// 多源降级：主源 + 两个 CDN 备份。年份填入模板生成 URL。
    private static func sources(year: Int) -> [URL] {
        let raw = "https://raw.githubusercontent.com/NateScarlet/holiday-cn/master/\(year).json"
        let jsd = "https://cdn.jsdelivr.net/gh/NateScarlet/holiday-cn@master/\(year).json"
        let fast = "https://fastly.jsdelivr.net/gh/NateScarlet/holiday-cn@master/\(year).json"
        return [raw, jsd, fast].compactMap { URL(string: $0) }
    }

    /// 距上次成功联网是否已过 7 天（节流窗口）
    private static let refreshInterval: TimeInterval = 7 * 24 * 3600
    private func isStale() -> Bool {
        guard let last = lastFetch else { return true }
        return Date().timeIntervalSince(last) > Self.refreshInterval
    }

    /// 与界面显示保持同一时区（设置里可切换时区），避免跨年时算错「当前年」。
    private static func appTimeZone() -> TimeZone {
        if let id = UserDefaults.standard.string(forKey: "timeZoneID"),
           let tz = TimeZone(identifier: id) {
            return tz
        }
        return TimeZone.current
    }

    private init() {
        // 启动时先把磁盘缓存载入内存（若有），保证首屏不空白。
        loadCacheFromDisk()
        // 缓存里没有的年份立即注入内置数据，确保离线首启（包括跨年）也能显示。
        for year in HolidayParser.builtin.keys.sorted() where !hasData(year: year) {
            applyBuiltin(year: year)
        }
    }

    // MARK: - 对外入口

    /// 启动入口：加载当前年 ± 1；若距上次联网超过 7 天则在后台刷新。
    func bootstrap() {
        let cal = CN.gregorian(Self.appTimeZone())
        let year = cal.component(.year, from: Date())
        for y in [year - 1, year, year + 1] {
            loadIfNeeded(year: y)
        }
        if isStale() {
            Task { await refreshLoadedYears() }
        }
    }

    /// 月历翻页时调用：缺哪个年份就加载哪个。
    func loadIfNeeded(year: Int) {
        guard !loadedYears.contains(year), !fetchingYears.contains(year) else { return }
        if hasData(year: year) {
            loadedYears.insert(year)
            return
        }
        Task { await refresh(year: year) }
    }

    /// 设置面板「立即刷新」：忽略节流，强制联网已加载的年份（至少当前年 ± 1）。
    func forceRefresh() {
        let previous = refreshTask
        previous?.cancel()
        refreshTask = Task { [weak self] in
            _ = await previous?.value
            guard let self, !Task.isCancelled else { return }
            let cal = CN.gregorian(Self.appTimeZone())
            let current = cal.component(.year, from: Date())
            let years = Set([current - 1, current, current + 1])
                .union(self.loadedYears)
                .sorted()
            for y in years {
                if Task.isCancelled { return }
                await self.refresh(year: y)
            }
        }
    }

    /// 后台周期刷新所有已加载年份。
    private func refreshLoadedYears() async {
        for y in loadedYears.sorted() {
            if Task.isCancelled { return }
            await refresh(year: y)
        }
    }

    // MARK: - 联网

    /// 依次尝试多源拉取指定年份，任一成功即停；全失败则保留旧数据（该年无数据时注入兜底）。
    func refresh(year: Int) async {
        guard !fetchingYears.contains(year) else { return }
        fetchingYears.insert(year)
        isRefreshing = true
        defer {
            fetchingYears.remove(year)
            isRefreshing = !fetchingYears.isEmpty
        }

        var errors: [String] = []
        for url in Self.sources(year: year) {
            if Task.isCancelled { return }
            do {
                let (restKeys, workKeys) = try await fetchAndParse(url: url, year: year)
                replaceYear(year: year, rest: restKeys, work: workKeys)
                lastFetch = Date()
                lastRefreshFailed = false
                saveCacheToDisk(year: year, rest: restKeys, work: workKeys)
                return
            } catch is CancellationError {
                return
            } catch {
                errors.append("\(url.host ?? url.absoluteString): \(error.localizedDescription)")
            }
        }

        // 所有源均失败
        NSLog("节假日刷新失败（年份 \(year)）：\(errors.joined(separator: " | "))")
        lastRefreshFailed = true
        if !hasData(year: year) {
            applyBuiltin(year: year)
        }
    }

    private func fetchAndParse(url: URL, year: Int) async throws -> (Set<String>, Set<String>) {
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        req.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw HolidayError.badResponse
        }
        return try HolidayParser.parse(data: data, expectedYear: year)
    }

    // MARK: - 年份数据合并

    private func hasData(year: Int) -> Bool {
        let prefix = "\(year)-"
        return rest.contains { $0.hasPrefix(prefix) } || work.contains { $0.hasPrefix(prefix) }
    }

    /// 整年替换，避免官方调整放假安排后旧日期残留在内存里。
    private func replaceYear(year: Int, rest newRest: Set<String>, work newWork: Set<String>) {
        let prefix = "\(year)-"
        rest = rest.filter { !$0.hasPrefix(prefix) }
        work = work.filter { !$0.hasPrefix(prefix) }
        rest.formUnion(newRest)
        work.formUnion(newWork)
        loadedYears.insert(year)
    }

    private func applyBuiltin(year: Int) {
        guard let data = HolidayParser.builtin[year] else { return }
        replaceYear(year: year, rest: data.rest, work: data.work)
    }

    // MARK: - 磁盘缓存

    private struct CachePayload: Codable {
        var lastFetch: TimeInterval
        var restByYear: [String: [String]]
        var workByYear: [String: [String]]
    }

    private var cacheURL: URL {
        let fm = FileManager.default
        let base = (try? fm.url(for: .applicationSupportDirectory,
                                in: .userDomainMask,
                                appropriateFor: nil,
                                create: true))
            ?? fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent(
            Bundle.main.bundleIdentifier ?? "BeijingTimeCalendar", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("holidays.json")
    }

    private func loadCacheFromDisk() {
        guard let data = try? Data(contentsOf: cacheURL),
              let payload = try? JSONDecoder().decode(CachePayload.self, from: data) else { return }
        lastFetch = Date(timeIntervalSince1970: payload.lastFetch)
        for (yr, keys) in payload.restByYear {
            guard let y = Int(yr) else { continue }
            rest.formUnion(keys)
            loadedYears.insert(y)
        }
        for (yr, keys) in payload.workByYear {
            guard let y = Int(yr) else { continue }
            work.formUnion(keys)
            loadedYears.insert(y)
        }
        // 缓存里没有有效日期的年份不算已加载，后续可重新联网拉取。
        loadedYears = loadedYears.filter { hasData(year: $0) }
    }

    private func saveCacheToDisk(year: Int, rest: Set<String>, work: Set<String>) {
        let url = cacheURL
        // 先读旧缓存，合并后整体写回
        var payload: CachePayload
        if let data = try? Data(contentsOf: url),
           let existing = try? JSONDecoder().decode(CachePayload.self, from: data) {
            payload = existing
        } else {
            payload = CachePayload(lastFetch: 0, restByYear: [:], workByYear: [:])
        }
        payload.lastFetch = Date().timeIntervalSince1970
        payload.restByYear["\(year)"] = Array(rest)
        payload.workByYear["\(year)"] = Array(work)
        if let data = try? JSONEncoder().encode(payload) {
            try? data.write(to: url, options: .atomic)
        }
    }
}

// MARK: - 纯解析（非隔离，便于单元测试）

/// 节假日 JSON 解析与日期键归一化。无副作用、不访问主线程状态。
enum HolidayParser {

    /// 解析 NateScarlet/holiday-cn 的 JSON，归一化日期键为 "y-M-d"。
    static func parse(data: Data, expectedYear: Int) throws -> (Set<String>, Set<String>) {
        struct HolidayFile: Decodable {
            let year: Int
            let days: [Day]
            struct Day: Decodable { let name: String; let date: String; let isOffDay: Bool }
        }
        let file: HolidayFile
        do {
            file = try JSONDecoder().decode(HolidayFile.self, from: data)
        } catch {
            throw HolidayError.decode(error.localizedDescription)
        }
        guard file.year == expectedYear else { throw HolidayError.yearMismatch }

        var rest = Set<String>()
        var work = Set<String>()
        for d in file.days {
            guard let key = normalizeDate(d.date) else { continue }
            if d.isOffDay { rest.insert(key) } else { work.insert(key) }
        }
        return (rest, work)
    }

    /// "2026-10-07" → "2026-10-7"，与 `Holidays.kind` 键格式对齐（去掉前导零）。
    static func normalizeDate(_ iso: String) -> String? {
        let parts = iso.split(separator: "-")
        guard parts.count == 3,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]) else {
            return nil
        }
        return "\(y)-\(m)-\(d)"
    }

    /// 内置兜底数据（离线首启或全源失败时使用），依据国务院放假安排。
    static let builtin: [Int: (rest: Set<String>, work: Set<String>)] = [
        2026: (
            // 休（放假）
            ["2026-1-1", "2026-1-2", "2026-1-3",
             "2026-2-15", "2026-2-16", "2026-2-17", "2026-2-18", "2026-2-19", "2026-2-20", "2026-2-21", "2026-2-22", "2026-2-23",
             "2026-4-4", "2026-4-5", "2026-4-6",
             "2026-5-1", "2026-5-2", "2026-5-3", "2026-5-4", "2026-5-5",
             "2026-6-19", "2026-6-20", "2026-6-21",
             "2026-9-25", "2026-9-26", "2026-9-27",
             "2026-10-1", "2026-10-2", "2026-10-3", "2026-10-4", "2026-10-5", "2026-10-6", "2026-10-7"],
            // 班（调休上班）
            ["2026-1-4",
             "2026-2-14", "2026-2-28",
             "2026-5-9",
             "2026-9-20", "2026-10-10"]
        ),
        2027: (
            // 休（放假）
            ["2027-1-1", "2027-1-2", "2027-1-3",
             "2027-2-5", "2027-2-6", "2027-2-7", "2027-2-8", "2027-2-9", "2027-2-10", "2027-2-11", "2027-2-12", "2027-2-13",
             "2027-4-3", "2027-4-4", "2027-4-5",
             "2027-5-1", "2027-5-2", "2027-5-3", "2027-5-4", "2027-5-5",
             "2027-6-9",
             "2027-9-15",
             "2027-10-1", "2027-10-2", "2027-10-3", "2027-10-4", "2027-10-5", "2027-10-6", "2027-10-7"],
            // 班（调休上班）
            ["2027-1-31",
             "2027-2-14",
             "2027-5-8",
             "2027-9-26",
             "2027-10-9"]
        )
    ]

    /// 与国务院 2026 年放假安排一致的内置数据（保留给旧调用与测试使用）。
    static var builtin2026: (Set<String>, Set<String>) {
        let d = builtin[2026]!
        return (d.rest, d.work)
    }

    /// 与国务院 2027 年放假安排一致的内置数据。
    static var builtin2027: (Set<String>, Set<String>) {
        let d = builtin[2027]!
        return (d.rest, d.work)
    }
}

enum HolidayError: Error, LocalizedError {
    case badResponse
    case yearMismatch
    case decode(String)

    var errorDescription: String? {
        switch self {
        case .badResponse: return "节假日数据源响应异常"
        case .yearMismatch: return "节假日数据年份不匹配"
        case .decode: return "节假日数据解析失败"
        }
    }
}
