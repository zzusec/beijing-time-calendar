import XCTest
@testable import BeijingTimeCalendar

final class HolidayServiceTests: XCTestCase {

    /// 解析 NateScarlet/holiday-cn 格式 JSON：休/班归类正确，日期键归一化去掉前导零。
    func testParsesHolidayJSONAndNormalizesDateKey() throws {
        let json = #"""
        {
          "year": 2026,
          "papers": ["https://www.gov.cn/example.htm"],
          "days": [
            { "name": "国庆节", "date": "2026-10-07", "isOffDay": true },
            { "name": "国庆节", "date": "2026-10-08", "isOffDay": true },
            { "name": "国庆节", "date": "2026-10-10", "isOffDay": false }
          ]
        }
        """#.data(using: .utf8)!

        let (rest, work) = try HolidayParser.parse(data: json, expectedYear: 2026)

        // 前导零被去掉，与 Holidays.kind 的 "y-M-d" 键格式一致
        XCTAssertTrue(rest.contains("2026-10-7"), "应归一化为 2026-10-7")
        XCTAssertTrue(rest.contains("2026-10-8"))
        XCTAssertFalse(rest.contains("2026-10-07"), "不应保留前导零")
        XCTAssertEqual(rest.count, 2)

        XCTAssertTrue(work.contains("2026-10-10"))
        XCTAssertEqual(work.count, 1)
    }

    /// 年份不匹配时应抛错，防止缓存串年。
    func testRejectsYearMismatch() {
        let json = #"{"year": 2025, "days": []}"#.data(using: .utf8)!
        XCTAssertThrowsError(try HolidayParser.parse(data: json, expectedYear: 2026))
    }

    /// 日期归一化：合法 ISO → "y-M-d"；非法输入返回 nil。
    func testNormalizeDate() {
        XCTAssertEqual(HolidayParser.normalizeDate("2026-01-01"), "2026-1-1")
        XCTAssertEqual(HolidayParser.normalizeDate("2026-12-31"), "2026-12-31")
        XCTAssertNil(HolidayParser.normalizeDate("2026/10/7"))
        XCTAssertNil(HolidayParser.normalizeDate("not-a-date"))
    }

    /// 内置 2026 兜底数据必须与官方安排一致（国庆 10-8 不在休，10-10 在班）。
    func testBuiltin2026MatchesOfficialNationalDay() {
        let (rest, work) = HolidayParser.builtin2026
        // 国庆假期 10-1..10-7 全休
        for d in 1...7 {
            XCTAssertTrue(rest.contains("2026-10-\(d)"), "2026-10-\(d) 应为休")
        }
        // 关键回归点：10-8 不再是休（修复前的 bug）
        XCTAssertFalse(rest.contains("2026-10-8"), "2026-10-8 不应为休（已恢复上班）")
        // 10-10 调休上班
        XCTAssertTrue(work.contains("2026-10-10"), "2026-10-10 应为班")
    }
}
