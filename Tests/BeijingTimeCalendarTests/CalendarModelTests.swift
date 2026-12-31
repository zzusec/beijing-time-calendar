import XCTest
@testable import BeijingTimeCalendar

final class CalendarModelTests: XCTestCase {
    private let tz = TimeZone(identifier: "Asia/Shanghai")!

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ mi: Int = 0) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        return cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: mi))!
    }

    /// 状态栏 App 常驻数周：12/31 → 1/1 跨月时，未手动翻月的视图要跟着翻到 1 月。
    @MainActor
    func testRefreshTodayFollowsNewMonthWhenViewingTodayMonth() {
        let dec31 = date(2026, 12, 31, 23, 59)
        let jan1 = date(2027, 1, 1, 0, 1)
        let model = CalendarModel(now: dec31)

        model.refreshToday(jan1, tz: tz)

        let cal = CN.gregorian(tz)
        XCTAssertTrue(cal.isDate(model.selected, inSameDayAs: jan1))
        XCTAssertTrue(cal.isDate(model.anchor, inSameDayAs: jan1))
    }

    /// 用户手动翻到别的月份浏览时，跨午夜不应把浏览月份强行拉回今天。
    @MainActor
    func testRefreshTodayDoesNotStealManuallyBrowsedMonth() {
        let dec31 = date(2026, 12, 31, 23, 59)
        let jan1 = date(2027, 1, 1, 0, 1)
        let model = CalendarModel(now: dec31)
        let nov = date(2026, 11, 15)
        model.anchor = nov

        model.refreshToday(jan1, tz: tz)

        let cal = CN.gregorian(tz)
        // 选中的「今天」跟随到 1/1，但正在浏览的 11 月保持不变
        XCTAssertTrue(cal.isDate(model.selected, inSameDayAs: jan1))
        XCTAssertEqual(cal.component(.month, from: model.anchor), 11)
    }

    /// 用户手动选了其他日期后，跨午夜不应改掉选中日期。
    @MainActor
    func testRefreshTodayKeepsManualSelection() {
        let dec31 = date(2026, 12, 31, 23, 59)
        let jan1 = date(2027, 1, 1, 0, 1)
        let model = CalendarModel(now: dec31)
        let picked = date(2026, 12, 25)
        model.selected = picked

        model.refreshToday(jan1, tz: tz)

        let cal = CN.gregorian(tz)
        XCTAssertTrue(cal.isDate(model.selected, inSameDayAs: picked))
        // 仍停在 12 月（用户是在 12 月里点选的日子）
        XCTAssertEqual(cal.component(.month, from: model.anchor), 12)
    }
}
