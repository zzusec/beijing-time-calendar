import SwiftUI
import AppKit

// MARK: - 日历导航模型

final class CalendarModel: ObservableObject {
    @Published var anchor: Date   // 显示月份内任意一天
    @Published var selected: Date

    private var lastToday: Date

    init(now: Date = Date()) {
        anchor = now
        selected = now
        lastToday = now
    }

    func shiftMonth(_ delta: Int, tz: TimeZone) {
        let cal = CN.gregorian(tz)
        if let d = cal.date(byAdding: .month, value: delta, to: anchor) { anchor = d }
    }

    func goToday() {
        anchor = Date()
        selected = Date()
        lastToday = Date()
    }

    /// 跨午夜时若用户仍停留在「今天」（未手动选其他日期），则让选中跟随到新的今天；
    /// 若当时正停在旧「今天」所在的月份（未手动翻月），跨月时一并翻到新月份。
    /// 状态栏 App 可以连续运行数周，否则跨月后点开弹窗仍会停在上个月。
    func refreshToday(_ now: Date, tz: TimeZone) {
        let cal = CN.gregorian(tz)
        guard !cal.isDate(now, inSameDayAs: lastToday) else { return }
        if cal.isDate(selected, inSameDayAs: lastToday) {
            selected = now
            if cal.isDate(anchor, equalTo: lastToday, toGranularity: .month) {
                anchor = now
            }
        }
        lastToday = now
    }
}

// MARK: - 主弹窗

struct CalendarPopover: View {
    @EnvironmentObject var clock: Clock
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var layout: PopoverLayout
    @StateObject private var model = CalendarModel()
    @State private var showSettings = false

    var body: some View {
        VStack(spacing: 0) {
            HeaderView()
            Divider()
            MonthNavBar(model: model)
            WeekdayHeader()
            MonthGrid(model: model)
                .padding(.horizontal, 10)
            Divider().padding(.top, 2)
            SelectedDetail(model: model)
            Divider()
            FooterBar(showSettings: $showSettings)
            if showSettings {
                Divider()
                ViewThatFits(in: .vertical) {
                    SettingsPanel()
                    ScrollView {
                        SettingsPanel()
                    }
                }
                .frame(maxHeight: layout.settingsMaxHeight)
            }
        }
        .frame(width: 340)
        .background(Color.white.ignoresSafeArea())
        .environment(\.colorScheme, .light)
        .onReceive(clock.$now) { model.refreshToday($0, tz: settings.timeZone) }
    }
}

// MARK: - 顶部大时间

struct HeaderView: View {
    @EnvironmentObject var clock: Clock
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        let cal = CN.gregorian(settings.timeZone)
        let c = cal.dateComponents([.year, .month, .day, .hour, .minute, .second, .weekday], from: clock.now)
        let weekday = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"][(c.weekday ?? 1) - 1]

        return VStack(spacing: 3) {
            Text(String(format: "%02d:%02d:%02d", c.hour ?? 0, c.minute ?? 0, c.second ?? 0))
                .font(.system(size: 32, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.primary)
            HStack(spacing: 8) {
                Text("\(String(c.year ?? 0))年\(c.month ?? 0)月\(c.day ?? 0)日")
                Text(weekday)
                    .foregroundStyle(((c.weekday ?? 1) == 1 || (c.weekday ?? 1) == 7) ? .red : .primary)
            }
            .font(.system(size: 13, weight: .medium))
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - 月份导航

struct MonthNavBar: View {
    @EnvironmentObject var settings: AppSettings
    @ObservedObject var model: CalendarModel

    var body: some View {
        let cal = CN.gregorian(settings.timeZone)
        let c = cal.dateComponents([.year, .month], from: model.anchor)
        return HStack {
            navButton("chevron.left") { model.shiftMonth(-1, tz: settings.timeZone) }
            Spacer()
            Text("\(String(c.year ?? 0)) 年 \(c.month ?? 0) 月")
                .font(.system(size: 15, weight: .semibold))
            Button { model.goToday() } label: {
                HStack(spacing: 3) {
                    Image(systemName: "scope").font(.system(size: 9, weight: .bold))
                    Text("今天").font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 10).padding(.vertical, 3)
                .background(Color.accentColor)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .padding(.leading, 6)
            Spacer()
            navButton("chevron.right") { model.shiftMonth(1, tz: settings.timeZone) }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
    }

    func navButton(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 13, weight: .semibold))
        }
        .buttonStyle(.borderless)
    }
}

// MARK: - 星期表头

struct WeekdayHeader: View {
    let labels = ["日", "一", "二", "三", "四", "五", "六"]
    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { i in
                Text(labels[i])
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(i == 0 || i == 6 ? .red : .secondary)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 3)
    }
}

// MARK: - 月历网格

struct MonthGrid: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var clock: Clock
    // 观察节假日数据：联网/刷新完成后立即重绘，不用等下一秒时钟 tick。
    @EnvironmentObject var holidays: HolidayService
    @ObservedObject var model: CalendarModel

    var body: some View {
        let tz = settings.timeZone
        let days = gridDays(anchor: model.anchor, tz: tz)
        let cols = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)
        return LazyVGrid(columns: cols, spacing: 0) {
            ForEach(days) { info in
                DayCellView(
                    info: info,
                    isToday: sameDay(info.date, clock.now, tz),
                    isSelected: sameDay(info.date, model.selected, tz)
                )
                .onTapGesture { model.selected = info.date }
            }
        }
    }

    func gridDays(anchor: Date, tz: TimeZone) -> [DayInfo] {
        let cal = CN.gregorian(tz)
        let comps = cal.dateComponents([.year, .month], from: anchor)
        let displayedMonth = comps.month ?? 1
        guard let first = cal.date(from: DateComponents(year: comps.year, month: comps.month, day: 1)) else { return [] }
        let firstWeekday = cal.component(.weekday, from: first) // 1=周日
        let start = cal.date(byAdding: .day, value: -(firstWeekday - 1), to: first)!
        return (0..<42).compactMap { i in
            guard let d = cal.date(byAdding: .day, value: i, to: start) else { return nil }
            return DayInfoBuilder.build(date: d, displayedMonth: displayedMonth, tz: tz)
        }
    }

    func sameDay(_ a: Date, _ b: Date, _ tz: TimeZone) -> Bool {
        CN.gregorian(tz).isDate(a, inSameDayAs: b)
    }
}

// MARK: - 单元格

struct DayCellView: View {
    let info: DayInfo
    let isToday: Bool
    let isSelected: Bool

    /// 非本月单元格的淡化系数
    private var monthOpacity: Double { info.isCurrentMonth ? 1 : 0.55 }

    var numberColor: Color {
        if isToday { return .white }
        // 休息日 / 节日：非本月也保持红色（淡化）。这样 12 月视图里的 1 月 1 日元旦
        // 会和本月节假日一样是红色并带「休」角标，而不是灰掉看不出放假。
        if info.holiday == .rest || info.isFestivalDay {
            return .red.opacity(monthOpacity)
        }
        // 调休上班日不算周末休息
        if info.holiday == .work {
            return info.isCurrentMonth ? .primary : Color.secondary.opacity(0.5)
        }
        if !info.isCurrentMonth { return Color.secondary.opacity(0.4) }
        if info.weekday == 1 || info.weekday == 7 { return .red }
        return .primary
    }

    var subColor: Color {
        if isToday { return .white.opacity(0.95) }
        // 节气原先用 .orange，在浅灰底上的小字对比太弱（用户反馈“不明显”），
        // 改用和节日/周末一致的红色，和「今天」的橘色底也不会再撞色。
        // 非本月同样保留（淡化），避免下月的「元旦」「小寒」等变成灰色。
        if info.isFestivalDay || info.solarTerm != nil {
            return .red.opacity(monthOpacity)
        }
        if !info.isCurrentMonth { return Color.secondary.opacity(0.35) }
        return .secondary
    }

    // 角标：调休上班 = 班；法定假日 = 休。非本月也显示，跨月的放假安排不被藏掉。
    var badge: (String, Color)? {
        if info.holiday == .work { return ("班", .blue) }
        if info.holiday == .rest { return ("休", .green) }
        return nil
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 8)
                .fill(isToday ? Color.orange : (isSelected ? Color.accentColor.opacity(0.16) : Color.clear))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(isSelected && !isToday ? Color.accentColor : Color.clear, lineWidth: 1.2)
                )

            VStack(spacing: 1) {
                Text("\(info.solarDay)")
                    .font(.system(size: 16, weight: isToday ? .bold : .regular, design: .rounded))
                    .foregroundStyle(numberColor)
                    .overlay(alignment: .topTrailing) {
                        if let b = badge {
                            Text(b.0)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(isToday ? .white : b.1)
                                .frame(width: 17, height: 17)
                                .overlay(
                                    HandDrawnCircle(seed: info.date.timeIntervalSince1970 / 86_400)
                                        .stroke(
                                            isToday ? Color.white : b.1,
                                            style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round)
                                        )
                                )
                                .opacity(info.isCurrentMonth || isToday ? 1 : 0.65)
                                .offset(x: 16, y: -6)
                        }
                    }
                Text(info.primaryText)
                    .font(.system(size: 9))
                    .foregroundStyle(subColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 3)
        }
        .frame(height: 42)
        .contentShape(Rectangle())
    }
}

// MARK: - 手绘感圆圈（休 / 班 角标外圈）

/// 故意画得不规整的圆圈：轻微倾斜、半径有起伏，收笔越过起笔一点，
/// 看起来像随手用笔圈的；不同日期由 seed 决定各自的歪斜方式，避免每个圈一模一样。
struct HandDrawnCircle: Shape {
    var seed: Double

    func path(in rect: CGRect) -> Path {
        let box = rect.insetBy(dx: 0.8, dy: 0.8)
        let cx = box.midX, cy = box.midY
        let rx = box.width / 2, ry = box.height / 2

        func rnd(_ n: Int) -> Double {
            let v = sin(seed * 12.9898 + Double(n) * 78.233) * 43_758.5453
            return v - floor(v)
        }

        let start = (-90 + (rnd(1) - 0.5) * 34) * .pi / 180
        let sweep = (372 + rnd(2) * 24) * .pi / 180   // 略多绕一小段，收笔压住起笔
        let tilt = (rnd(3) - 0.5) * 0.22              // 整个圈轻微歪斜
        let wobbleA = 0.035 + rnd(4) * 0.04
        let wobbleB = 0.025 + rnd(5) * 0.035
        let phaseA = rnd(6) * 2 * .pi
        let phaseB = rnd(7) * 2 * .pi
        let steps = 40

        var path = Path()
        for i in 0...steps {
            let t = Double(i) / Double(steps)
            let a = start + sweep * t
            let wob = 1 + wobbleA * sin(a * 2 + phaseA) + wobbleB * sin(a * 3 + phaseB)
            let px = cos(a) * rx * wob
            let py = sin(a) * ry * wob
            let x = cx + px * cos(tilt) - py * sin(tilt)
            let y = cy + px * sin(tilt) + py * cos(tilt)
            if i == 0 {
                path.move(to: CGPoint(x: x, y: y))
            } else {
                path.addLine(to: CGPoint(x: x, y: y))
            }
        }
        return path
    }
}

// MARK: - 选中日详情

struct SelectedDetail: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var holidays: HolidayService
    @ObservedObject var model: CalendarModel

    var body: some View {
        let tz = settings.timeZone
        let cal = CN.gregorian(tz)
        let info = DayInfoBuilder.build(date: model.selected,
                                        displayedMonth: cal.component(.month, from: model.selected),
                                        tz: tz)
        let lc = CN.lunarCalendar(tz).dateComponents([.year], from: model.selected)
        let weekday = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"][info.weekday - 1]
        let c = cal.dateComponents([.year, .month, .day], from: model.selected)

        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(String(c.year ?? 0))年\(c.month ?? 0)月\(c.day ?? 0)日 \(weekday)")
                    .font(.system(size: 13, weight: .semibold))
                Text("农历\(CN.ganzhiYear(lc.year ?? 1))年〔\(CN.zodiacName(lc.year ?? 1))〕 \(CN.lunarMonthName(info.lunarMonth, isLeap: info.isLeapMonth))\(CN.lunarDayName(info.lunarDay))")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 3) {
                if let f = info.festival { badge(f, .red) }
                if let t = info.solarTerm { badge(t, .red) }
                if info.holiday == .work {
                    badge("调休上班", .blue)
                } else if info.holiday == .rest {
                    badge("放假", .green)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
    }

    func badge(_ text: String, _ color: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .medium))
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(color.opacity(0.15))
            .foregroundStyle(color)
            .clipShape(Capsule())
    }
}

// MARK: - 底部栏

struct FooterBar: View {
    @Binding var showSettings: Bool
    var body: some View {
        HStack {
            Button {
                // 不用 withAnimation：包裹后弹窗尺寸不会随内容变化重新测量，
                // 展开的设置面板会被裁切。直接切换让 NSHostingController 重新出尺寸。
                showSettings.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "gearshape")
                    Text("设置")
                    Image(systemName: "chevron.up")
                        .font(.system(size: 9, weight: .semibold))
                        .rotationEffect(.degrees(showSettings ? 0 : 180))
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.borderless)
            Spacer()
            Button {
                NSApp.terminate(nil)
            } label: {
                Label("退出", systemImage: "power")
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.red)
        }
        .font(.system(size: 12))
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
    }
}

// MARK: - 设置面板

struct SettingsPanel: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var clock: Clock
    @StateObject private var updater = Updater()
    @State private var launchAtLogin = LoginItem.isEnabled
    @State private var customInput = ""

    /// 选择预置服务器：固定地址，只读
    private func selectPreset(_ host: String) {
        settings.useCustomNTP = false
        settings.ntpServer = host
        clock.setServer(host)
    }
    /// 切到自定义模式：下方显示输入框
    private func enableCustom() {
        settings.useCustomNTP = true
        customInput = AppSettings.ntpServers.contains { $0.0 == settings.ntpServer } ? "" : settings.ntpServer
    }
    /// 应用自定义输入的服务器
    private func applyCustom() {
        let h = customInput.trimmingCharacters(in: .whitespaces)
        guard !h.isEmpty else { return }
        settings.ntpServer = h
        clock.setServer(h)
    }

    /// 设置行统一骨架：左标签 + 右控件，右缘对齐
    private func row<C: View>(_ title: String, muted: Bool = false, @ViewBuilder control: () -> C) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: muted ? 11 : 12, weight: muted ? .regular : .medium))
                .foregroundStyle(muted ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
            Spacer(minLength: 8)
            control().frame(width: 150, alignment: .trailing)
        }
        .frame(height: 20)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            row("时区") {
                Menu(zoneLabel) {
                    ForEach(AppSettings.commonZones, id: \.0) { z in
                        Button(z.1) { settings.timeZoneID = z.0 }
                    }
                }
            }
            row("菜单栏显示秒") {
                Toggle("", isOn: Binding(
                    get: { settings.showSeconds },
                    set: { settings.showSeconds = $0 }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
            }
            row("开机自启动") {
                Toggle("", isOn: Binding(
                    get: { launchAtLogin },
                    set: { v in launchAtLogin = v; LoginItem.set(v) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
            }

            Divider()

            // NTP 网络校时
            row("校时服务器") {
                Menu(ntpLabel) {
                    ForEach(AppSettings.ntpServers, id: \.0) { s in
                        Button("\(s.1)  (\(s.0))") { selectPreset(s.0) }
                    }
                    Divider()
                    Button("自定义…") { enableCustom() }
                }
            }
            if settings.useCustomNTP {
                // 自定义模式：可输入
                HStack(spacing: 6) {
                    TextField("输入自定义 NTP 服务器", text: $customInput)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 11))
                        .onSubmit { applyCustom() }
                    Button("应用") { applyCustom() }
                        .controlSize(.small)
                        .disabled(customInput.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } else {
                // 预置模式：只读展示地址
                row("地址", muted: true) {
                    Text(settings.ntpServer)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .lineLimit(1)
                }
            }

            HStack(spacing: 8) {
                syncStatusView
                Spacer(minLength: 8)
                Button {
                    clock.setServer(settings.ntpServer)
                } label: {
                    Text("立即校时").font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(clock.syncStatus == .syncing)
            }
            .frame(height: 20)

            Divider()

            HStack(spacing: 8) {
                Text("版本 \(AppInfo.version)").font(.system(size: 12, weight: .medium))
                Spacer(minLength: 8)
                updateArea
            }
            .frame(height: 20)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .onAppear {
            launchAtLogin = LoginItem.isEnabled
            if settings.useCustomNTP { customInput = settings.ntpServer }
        }
    }

    /// 距上次成功校时多久，随 clock.now 每秒重算
    var syncAgoText: String? {
        guard let t = clock.lastSyncAt else { return nil }
        return relativeAgo(clock.now.timeIntervalSince(t))
    }

    var zoneLabel: String {
        AppSettings.commonZones.first { $0.0 == settings.timeZoneID }?.1 ?? settings.timeZoneID
    }

    var ntpLabel: String {
        if settings.useCustomNTP { return "自定义" }
        return AppSettings.ntpServers.first { $0.0 == settings.ntpServer }?.1 ?? settings.ntpServer
    }

    @ViewBuilder
    var syncStatusView: some View {
        switch clock.syncStatus {
        case .idle:
            EmptyView()
        case .syncing:
            HStack(spacing: 4) {
                ProgressView().controlSize(.small).scaleEffect(0.7)
                Text("校时中…").font(.system(size: 11)).foregroundStyle(.secondary)
            }
        case .synced:
            HStack(spacing: 4) {
                Text("已校准").font(.system(size: 11)).foregroundStyle(.green)
                if let ago = syncAgoText {
                    Text(ago).font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
        case .failed:
            Text("校时失败，请检查网络").font(.system(size: 11)).foregroundStyle(.red)
        }
    }

    /// 版本行右侧的唯一更新控件：发现新版时“检查更新”原位变成“立即更新”。
    @ViewBuilder
    var updateArea: some View {
        switch updater.status {
        case .idle:
            checkUpdateButton
        case .checking:
            HStack(spacing: 4) {
                ProgressView().controlSize(.small).scaleEffect(0.7)
                Text("检查中…").font(.system(size: 11)).foregroundStyle(.secondary)
            }
        case .upToDate:
            Text("已是最新").font(.system(size: 11)).foregroundStyle(.secondary)
            checkUpdateButton
        case .available(let v, let url):
            Button {
                updater.upgrade(version: v, url: url)
            } label: {
                Text("立即更新").font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 3)
                    .background(Color.orange).clipShape(Capsule())
            }
            .buttonStyle(.plain)
        case .upgrading(let text):
            HStack(spacing: 4) {
                ProgressView().controlSize(.small).scaleEffect(0.7)
                Text(text).font(.system(size: 11)).foregroundStyle(.secondary)
            }
        case .failed(let msg):
            Text(msg).font(.system(size: 11)).foregroundStyle(.red)
            checkUpdateButton
        }
    }

    var checkUpdateButton: some View {
        Button {
            updater.check()
        } label: {
            Text("检查更新").font(.system(size: 11, weight: .medium))
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
    }
}
