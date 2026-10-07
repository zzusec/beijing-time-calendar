import Foundation

// MARK: - 节假日数据服务（网络为主 + 内置兜底 + 磁盘缓存）

/// 运行时获取法定节假日（休/班），替代旧版硬编码集合。
///
/// 策略：启动时优先联网拉取最新数据并缓存到磁盘；网络不可用时回退到内置的 2026
/// 数据兜底。成功联网后每 7 天节流一次。数据源依次降级（主源 → 两个 CDN 备份）。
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

    private var loadedYears: Set<Int> = []      // 已有数据（缓存或兜底）的年份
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

    private init() {
        // 启动时先把磁盘缓存载入内存（若有），保证首屏不空白。
        loadCacheFromDisk()
        // 内存为空时立即注入内置 2026 数据，确保离线首启也能显示。
        if rest.isEmpty, work.isEmpty {
            applyBuiltin2026()
        }
    }

    // MARK: - 对外入口

    /// 启动入口：加载当前年 ± 1；若距上次联网超过 7 天则在后台刷新。
    func bootstrap() {
        let cal = CN.gregorian(TimeZone.current)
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
        guard !loadedYears.contains(year) else { return }
        loadedYears.insert(year)           // 先占位，避免重入时重复发起请求
        if loadYearFromCache(year) { return }
        Task { await refresh(year: year) }
    }

    /// 设置面板「立即刷新」：忽略节流，强制联网当前已加载的年份（至少当前年）。
    func forceRefresh() {
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            guard let self else { return }
            let cal = CN.gregorian(TimeZone.current)
            let year = cal.component(.year, from: Date())
            await self.refresh(year: year)
        }
    }

    /// 后台周期刷新所有已加载年份。
    private func refreshLoadedYears() async {
        let years = loadedYears.sorted()
        for y in years {
            await refresh(year: y)
        }
    }

    // MARK: - 联网

    /// 依次尝试多源拉取指定年份，任一成功即停；全失败则保留旧数据（内存为空时注入兜底）。
    func refresh(year: Int) async {
        isRefreshing = true
        defer { isRefreshing = false }

        var errors: [String] = []
        for url in Self.sources(year: year) {
            if Task.isCancelled { return }
            do {
                let (restKeys, workKeys) = try await fetchAndParse(url: url, year: year)
                rest.formUnion(restKeys)
                work.formUnion(workKeys)
                loadedYears.insert(year)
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
        if rest.isEmpty, work.isEmpty {
            applyBuiltin2026()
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
            loadedYears.insert(y)
            rest.formUnion(keys)
        }
        for (yr, keys) in payload.workByYear {
            guard let y = Int(yr) else { continue }
            loadedYears.insert(y)
            work.formUnion(keys)
        }
    }

    private func loadYearFromCache(_ year: Int) -> Bool {
        // 缓存已在 init 时整批载入；这里只判断该年份是否已有数据。
        let hasData = rest.contains { $0.hasPrefix("\(year)-") } || work.contains { $0.hasPrefix("\(year)-") }
        return hasData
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

    // MARK: - 内置兜底（2026）

    /// 与国务院 2026 年放假安排一致的内置数据，离线首启或全源失败时使用。
    private func applyBuiltin2026() {
        let (r, w) = HolidayParser.builtin2026
        rest.formUnion(r)
        work.formUnion(w)
        loadedYears.insert(2026)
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

    /// 与国务院 2026 年放假安排一致的内置数据，离线首启或全源失败时使用。
    static let builtin2026: (Set<String>, Set<String>) = (
        // 休（放假）— 依据 holidays-calendar.net 官方安排
        ["2026-1-1", "2026-1-2", "2026-1-3",
         "2026-2-15", "2026-2-16", "2026-2-17", "2026-2-18", "2026-2-19", "2026-2-20", "2026-2-21", "2026-2-22", "2026-2-23",
         "2026-4-4", "2026-4-5", "2026-4-6",
         "2026-5-1", "2026-5-2", "2026-5-3", "2026-5-4", "2026-5-5",
         "2026-6-19", "2026-6-20", "2026-6-21",
         "2026-9-25", "2026-9-26", "2026-9-27",
         "2026-10-1", "2026-10-2", "2026-10-3", "2026-10-4", "2026-10-5", "2026-10-6", "2026-10-7"],
        // 班（调休上班）— 依据 holidays-calendar.net 官方安排
        ["2026-1-4",
         "2026-2-14", "2026-2-28",
         "2026-5-9",
         "2026-9-20", "2026-10-10"]
    )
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
