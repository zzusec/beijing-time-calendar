import XCTest
@testable import BeijingTimeCalendar

final class ChineseCalendarTests: XCTestCase {

    private let tz = TimeZone(identifier: "Asia/Shanghai")!

    @MainActor
    private func build(_ y: Int, _ m: Int, _ d: Int) -> DayInfo {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        let date = cal.date(from: DateComponents(year: y, month: m, day: d))!
        return DayInfoBuilder.build(date: date, displayedMonth: m, tz: tz)
    }

    // MARK: - 二十四节气

    /// 节气表结构自检：2000–2099 共 100 年，每年 24 个日期，月内两个节气日期递增且合法。
    func testSolarTermTableIntegrity() {
        XCTAssertEqual(CN.solarTermTable.count, 100)
        for (offset, row) in CN.solarTermTable.enumerated() {
            let days = row.split(separator: ",").compactMap { Int($0) }
            XCTAssertEqual(days.count, 24, "\(2000 + offset) 年应有 24 个节气")
            for k in 0..<12 {
                let first = days[k * 2], second = days[k * 2 + 1]
                XCTAssertTrue((1...31).contains(first), "\(2000 + offset)-\(k + 1) 节气日期非法")
                XCTAssertTrue((1...31).contains(second), "\(2000 + offset)-\(k + 1) 节气日期非法")
                XCTAssertLessThan(first, second, "\(2000 + offset)-\(k + 1) 两个节气日期应递增")
            }
        }
    }

    /// 回归：旧「寿星公式」在闰年和个别年份有 1–2 天偏差，以下日期必须正确。
    func testSolarTermRegressionDates() {
        // 2024（Y%4==0）旧公式大面积偏晚一天
        XCTAssertEqual(CN.solarTerm(year: 2024, month: 3, day: 5), "惊蛰")
        XCTAssertNil(CN.solarTerm(year: 2024, month: 3, day: 6))
        XCTAssertEqual(CN.solarTerm(year: 2024, month: 12, day: 21), "冬至")
        XCTAssertNil(CN.solarTerm(year: 2024, month: 12, day: 23))

        // 2025 冬至
        XCTAssertEqual(CN.solarTerm(year: 2025, month: 12, day: 21), "冬至")
        XCTAssertNil(CN.solarTerm(year: 2025, month: 12, day: 22))

        // 2026 雨水（23:51 CST，旧公式算成 2-19）
        XCTAssertEqual(CN.solarTerm(year: 2026, month: 2, day: 18), "雨水")
        XCTAssertNil(CN.solarTerm(year: 2026, month: 2, day: 19))
        // 2026 大雪 / 冬至（截图所在月份）
        XCTAssertEqual(CN.solarTerm(year: 2026, month: 12, day: 7), "大雪")
        XCTAssertEqual(CN.solarTerm(year: 2026, month: 12, day: 22), "冬至")

        // 2027 冬至（旧公式算成 12-23）
        XCTAssertEqual(CN.solarTerm(year: 2027, month: 12, day: 22), "冬至")
        XCTAssertNil(CN.solarTerm(year: 2027, month: 12, day: 23))
        XCTAssertEqual(CN.solarTerm(year: 2027, month: 1, day: 5), "小寒")
        XCTAssertEqual(CN.solarTerm(year: 2027, month: 2, day: 19), "雨水")
        XCTAssertEqual(CN.solarTerm(year: 2027, month: 3, day: 6), "惊蛰")
    }

    func testSolarTermOutOfTableRangeIsNil() {
        XCTAssertNil(CN.solarTerm(year: 1999, month: 1, day: 6))
        XCTAssertNil(CN.solarTerm(year: 2100, month: 1, day: 5))
    }

    // MARK: - 农历节日与闰月

    /// 闰月不能套用正常月份的农历节日：2025 年闰六月初五不是端午。
    @MainActor
    func testLeapMonthDoesNotTriggerLunarFestival() {
        let leap = build(2025, 7, 29) // 闰六月初五
        XCTAssertTrue(leap.isLeapMonth)
        XCTAssertEqual(leap.lunarMonth, 6)
        XCTAssertEqual(leap.lunarDay, 5)
        XCTAssertNil(leap.festival, "闰六月初五不应显示端午")
        XCTAssertEqual(leap.primaryText, "初五")

        // 正常五月初五仍是端午
        let normal = build(2025, 5, 31)
        XCTAssertFalse(normal.isLeapMonth)
        XCTAssertEqual(normal.lunarMonth, 5)
        XCTAssertEqual(normal.lunarDay, 5)
        XCTAssertEqual(normal.festival, "端午")
    }

    @MainActor
    func testLeapMonthTextHasPrefix() {
        let first = build(2025, 7, 25) // 闰六月初一
        XCTAssertTrue(first.isLeapMonth)
        XCTAssertEqual(first.lunarDay, 1)
        XCTAssertEqual(first.lunarText, "闰六月")
        XCTAssertEqual(CN.lunarMonthName(6, isLeap: true), "闰六月")
        XCTAssertEqual(CN.lunarMonthName(11), "冬月")
    }

    @MainActor
    func testNewYearEveAndSpringFestival() {
        let eve = build(2026, 2, 16)
        XCTAssertEqual(eve.festival, "除夕")
        let spring = build(2026, 2, 17)
        XCTAssertEqual(spring.festival, "春节")
    }

    // MARK: - 内置 2027 节假日兜底

    func testBuiltin2027MatchesOfficialSchedule() {
        let (rest, work) = HolidayParser.builtin2027

        // 元旦 1/1–1/3（今天是 12/31 时，明天元旦必须能显示「休」）
        for d in 1...3 {
            XCTAssertTrue(rest.contains("2027-1-\(d)"), "2027-1-\(d) 应为休")
        }
        // 春节 2/5（除夕）–2/13，共 9 天
        for d in 5...13 {
            XCTAssertTrue(rest.contains("2027-2-\(d)"), "2027-2-\(d) 应为休")
        }
        // 国庆 10/1–10/7
        for d in 1...7 {
            XCTAssertTrue(rest.contains("2027-10-\(d)"), "2027-10-\(d) 应为休")
        }
        XCTAssertEqual(rest.count, 29)
        // 调休上班
        XCTAssertEqual(work, ["2027-1-31", "2027-2-14", "2027-5-8", "2027-9-26", "2027-10-9"])
        XCTAssertFalse(rest.contains("2027-1-31"))
        XCTAssertFalse(rest.contains("2027-2-14"))
    }

    /// 与界面显示一致：2027 全年的休/班数据在内存里都能通过 `Holidays.kind` 查到。
    @MainActor
    func testHolidayKindResolves2027NewYear() {
        XCTAssertEqual(Holidays.kind(year: 2027, month: 1, day: 1), .rest)
        XCTAssertEqual(Holidays.kind(year: 2027, month: 1, day: 31), .work)
    }
}
