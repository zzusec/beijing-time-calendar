import SwiftUI
import AppKit
import Combine
import ServiceManagement

// MARK: - 开机自启（登录项）

enum LoginItem {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }
    static func set(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("登录项设置失败: \(error.localizedDescription)")
        }
    }
}

/// 纯状态栏应用：没有主窗口，入口由 main.swift 手动建立 NSApplication。
/// 不用 SwiftUI 的 App/MenuBarExtra——MenuBarExtra 会把面板右缘钉在状态栏项右缘上，
/// 无法让弹窗居中于状态栏项正下方。
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private var cancellables = Set<AnyCancellable>()
    /// 本地点击监听：点弹窗外面就收起。应用是 accessory（不抢焦点），
    /// 只靠 popover.behavior = .transient 收不到外部点击。
    private var outsideClickMonitor: Any?
    private var outsideClickGlobal: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 启动即加载当前年 ± 1 的节假日数据；超 7 天则后台刷新。
        Task { @MainActor in HolidayService.shared.bootstrap() }

        let clock = Clock.shared
        let settings = AppSettings.shared
        let layout = PopoverLayout.shared

        popover.behavior = .transient
        // 固定浅色外观以配合纯白背景，避免系统切到深色模式后出现白底浅字或深色尖角。
        popover.appearance = NSAppearance(named: .aqua)
        // 关闭系统自带的展开动画：动画期间弹窗会先按旧内容渲染一帧，看起来是闪烁。
        popover.animates = false
        let host = NSHostingController(
            rootView: CalendarPopover()
                .environmentObject(clock)
                .environmentObject(settings)
                .environmentObject(layout)
                .environmentObject(HolidayService.shared)
        )
        // 内容高度变化（展开/收起设置）时让弹窗跟着变高，不需要手动改窗口 frame。
        host.sizingOptions = [.preferredContentSize]
        popover.contentViewController = host

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.title = clock.menuBarText(settings: settings)
            button.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
            button.target = self
            button.action = #selector(togglePopover)
        }

        clock.$now
            .sink { [weak self] _ in self?.refreshTitle() }
            .store(in: &cancellables)
        // 设置变化（秒数开关、时区）也要重画状态栏文字。
        settings.objectWillChange
            .sink { [weak self] _ in DispatchQueue.main.async { self?.refreshTitle() } }
            .store(in: &cancellables)
    }

    /// 弹窗关掉后应用继续留在状态栏。
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    private func refreshTitle() {
        statusItem?.button?.title = Clock.shared.menuBarText(settings: AppSettings.shared)
    }

    @objc private func togglePopover() {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            closePopover()
        } else {
            PopoverLayout.shared.update(for: button.window?.screen ?? NSScreen.main)
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            startWatchingOutsideClicks()
        }
    }

    private func closePopover() {
        stopWatchingOutsideClicks()
        popover.performClose(nil)
    }

    /// 点弹窗外面就收起。用两个监听覆盖两种情况：
    /// - global：点击落在别的应用上（本应用不会收到该事件）
    /// - local：点击落在本应用自己的其他窗口/状态栏项上
    /// 点在弹窗内部、或点状态栏项（那是切换开关）时不收起。
    private func startWatchingOutsideClicks() {
        stopWatchingOutsideClicks()
        let handler: (NSEvent) -> Void = { [weak self] event in
            guard let self, self.popover.isShown else { return }
            guard let contentWindow = self.popover.contentViewController?.view.window else { return }
            let screenPoint = NSEvent.mouseLocation
            if contentWindow.frame.contains(screenPoint) { return }
            if let button = self.statusItem.button, button.window?.frame.contains(screenPoint) == true { return }
            self.closePopover()
        }
        outsideClickGlobal = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown], handler: handler)
        outsideClickMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { event in
            handler(event)
            return event
        }
    }

    private func stopWatchingOutsideClicks() {
        if let m = outsideClickGlobal { NSEvent.removeMonitor(m); outsideClickGlobal = nil }
        if let m = outsideClickMonitor { NSEvent.removeMonitor(m); outsideClickMonitor = nil }
    }
}

// MARK: - 弹窗高度预算（防止超过屏幕 visibleFrame 导致 NSPopover 向左翻转）

@MainActor
final class PopoverLayout: ObservableObject {
    static let shared = PopoverLayout()

    /// NSPopover 顶部箭头 + 窗口外框阴影占用的额外垂直高度（实测约 46pt，预留 56pt 安全余量）。
    nonisolated static let popoverChromeReserve: CGFloat = 56
    /// 上半部分日历固定区域高度预算（Header + 月历 + 详情 + 底栏约 440pt，预留 452pt）。
    nonisolated static let calendarBaseReserve: CGFloat = 452

    @Published private(set) var settingsMaxHeight: CGFloat =
        PopoverLayout.computeSettingsMaxHeight(for: NSScreen.main?.visibleFrame.height)

    nonisolated static func computeMaxContentHeight(for visibleScreenHeight: CGFloat?) -> CGFloat {
        let h = visibleScreenHeight ?? 772
        return max(520, h - popoverChromeReserve)
    }

    nonisolated static func computeSettingsMaxHeight(for visibleScreenHeight: CGFloat?) -> CGFloat {
        max(120, computeMaxContentHeight(for: visibleScreenHeight) - calendarBaseReserve)
    }

    func update(for screen: NSScreen?) {
        let next = Self.computeSettingsMaxHeight(for: screen?.visibleFrame.height)
        if abs(next - settingsMaxHeight) > 0.5 {
            settingsMaxHeight = next
        }
    }
}

// MARK: - 时钟

@MainActor
final class Clock: ObservableObject {
    /// 全局单例：状态栏项与弹窗内容必须读同一个时钟。
    static let shared = Clock()

    enum SyncStatus: Equatable { case idle, syncing, synced(TimeSyncResult), failed(String) }

    @Published var now = Date()
    @Published var syncStatus: SyncStatus = .idle
    @Published private(set) var lastSyncAt: Date?

    private var timer: Timer?
    private var ntpOffset: TimeInterval = 0      // 真实时间 = 本地时间 + ntpOffset
    private var currentServer: String
    private let timeSyncService: TimeSyncService
    private var syncTask: Task<Void, Never>?
    private var syncGeneration = 0
    private var nextAutomaticSync = Date.distantPast
    private var consecutiveFailures = 0

    init(timeSyncService: TimeSyncService = TimeSyncService()) {
        self.timeSyncService = timeSyncService
        currentServer = UserDefaults.standard.string(forKey: "ntpServer") ?? AppSettings.defaultNTP
        scheduleNextTick()
        sync()
    }

    deinit {
        syncTask?.cancel()
    }

    /// 切换/重设首选校时服务器并立即校时。旧请求即使晚到也不会覆盖新状态。
    func setServer(_ host: String) {
        let h = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !h.isEmpty else { return }
        currentServer = h
        consecutiveFailures = 0
        startSync()
    }

    /// 手动校时会绕过自动重试的退避时间。
    func sync() {
        startSync()
    }

    private func startSync() {
        syncGeneration &+= 1
        let generation = syncGeneration
        let server = currentServer
        syncTask?.cancel()
        syncStatus = .syncing

        let service = timeSyncService
        syncTask = Task { [weak self] in
            do {
                let result = try await service.synchronize(preferredHost: server)
                guard !Task.isCancelled, let self, self.syncGeneration == generation else { return }
                self.syncTask = nil
                self.ntpOffset = result.offset
                self.syncStatus = .synced(result)
                self.lastSyncAt = Date().addingTimeInterval(abs(result.offset) >= 1 ? result.offset : 0)
                self.consecutiveFailures = 0
                self.nextAutomaticSync = Date().addingTimeInterval(3600)
            } catch is CancellationError {
                // 被新的校时请求取代，不更新界面或重试节奏。
            } catch {
                guard !Task.isCancelled, let self, self.syncGeneration == generation else { return }
                self.syncTask = nil
                self.syncStatus = .failed((error as? LocalizedError)?.errorDescription ?? "校时服务暂不可用")
                self.consecutiveFailures += 1
                let delays: [TimeInterval] = [5 * 60, 15 * 60, 30 * 60, 60 * 60]
                let index = min(self.consecutiveFailures - 1, delays.count - 1)
                self.nextAutomaticSync = Date().addingTimeInterval(delays[index])
            }
        }
    }

    /// 对齐到整秒边界刷新。时区不影响秒数；正常情况下秒数始终读取本机时间。
    private func scheduleNextTick() {
        let nowTI = Date().timeIntervalSinceReferenceDate
        // 下一个整秒 + 20ms 余量，确保读到的就是新的整秒
        let delay = floor(nowTI) + 1.0 + 0.02 - nowTI
        let t = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                let systemNow = Date()
                // 系统时钟只存在毫秒级偏移时，不让网络校时改变秒钟显示。
                self.now = systemNow.addingTimeInterval(abs(self.ntpOffset) >= 1 ? self.ntpOffset : 0)
                if systemNow >= self.nextAutomaticSync, self.syncTask == nil { self.startSync() }
                self.scheduleNextTick()
            }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func menuBarText(settings: AppSettings) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = settings.timeZone
        let c = cal.dateComponents([.month, .day, .hour, .minute, .second, .weekday], from: now)
        let weekday = ["日", "一", "二", "三", "四", "五", "六"][(c.weekday ?? 1) - 1]
        let m = c.month ?? 1, d = c.day ?? 1
        let h = c.hour ?? 0, mi = c.minute ?? 0
        var s = "周\(weekday) \(m)/\(d) "
        s += String(format: "%02d:%02d", h, mi)
        if settings.showSeconds {
            let seconds = abs(ntpOffset) < 1 ? cal.component(.second, from: Date()) : (c.second ?? 0)
            s += String(format: ":%02d", seconds)
        }
        return s
    }
}

/// 距上次校时的相对描述："刚刚 / N 分钟前 / N 小时前"
func relativeAgo(_ seconds: TimeInterval) -> String {
    let m = Int(max(0, seconds) / 60)
    if m < 1 { return "刚刚" }
    if m < 60 { return "\(m) 分钟前" }
    return "\(m / 60) 小时前"
}

// MARK: - 设置（持久化）

final class AppSettings: ObservableObject {
    /// 全局单例：状态栏项与弹窗内容必须读同一份设置。
    static let shared = AppSettings()

    @AppStorage("timeZoneID") var timeZoneID: String = "Asia/Shanghai" {
        didSet { objectWillChange.send() }
    }
    @AppStorage("showSeconds") var showSeconds: Bool = false {
        didSet { objectWillChange.send() }
    }
    @AppStorage("ntpServer") var ntpServer: String = AppSettings.defaultNTP {
        didSet { objectWillChange.send() }
    }
    // 是否使用自定义 NTP 服务器（选「自定义」时为 true）
    @AppStorage("ntpUseCustom") var useCustomNTP: Bool = false {
        didSet { objectWillChange.send() }
    }

    var timeZone: TimeZone {
        TimeZone(identifier: timeZoneID) ?? TimeZone(identifier: "Asia/Shanghai")!
    }

    static let defaultNTP = "ntp.aliyun.com"

    // 常用 NTP 校时服务器
    static let ntpServers: [(String, String)] = [
        ("ntp.aliyun.com", "阿里云"),
        ("ntp.ntsc.ac.cn", "国家授时中心"),
        ("cn.pool.ntp.org", "NTP Pool 中国"),
        ("time.apple.com", "Apple"),
        ("time.windows.com", "Microsoft"),
        ("time.cloudflare.com", "Cloudflare")
    ]

    // 常用时区候选
    static let commonZones: [(String, String)] = [
        ("Asia/Shanghai", "北京 / 上海"),
        ("Asia/Hong_Kong", "香港"),
        ("Asia/Taipei", "台北"),
        ("Asia/Tokyo", "东京"),
        ("Asia/Singapore", "新加坡"),
        ("Europe/London", "伦敦"),
        ("Europe/Paris", "巴黎"),
        ("America/New_York", "纽约"),
        ("America/Los_Angeles", "洛杉矶"),
        ("America/Chicago", "芝加哥"),
        ("Australia/Sydney", "悉尼")
    ]
}
