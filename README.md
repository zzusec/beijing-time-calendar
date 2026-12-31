<div align="center">
  <img src="icon_1024.png" width="128" alt="logo" />
  <h1>北京时间万年历</h1>
  <p>一款常驻 macOS 菜单栏的北京时间万年历 App，专为海外用户随时查看国内时间与农历而生。</p>
</div>

## ✨ 功能

- **菜单栏常驻**：实时显示北京时间 + 星期 + 日期，例如 `周一 6/8 23:45`
- **点击弹出万年历**：
  - 公历 + 农历（初一显示月名，如「五月」）
  - 24 节气（芒种、夏至、小暑…）
  - 传统与公历节日（春节、端午、儿童节、父亲节、除夕…）
  - 法定节假日 **休 / 班** 角标
- **时区切换**：北京、香港、台北、东京、纽约、伦敦等常用时区一键切换
- **一键回今天**、上/下月浏览
- **开机自启动**（基于 `SMAppService` 登录项）
- **菜单栏显示秒** 开关
- **可靠校时**：首选 NTP 不可用时自动切换多个 NTP；UDP/123 均不可达时使用 HTTPS 时间源后备，状态区会显示实际校时来源
- 原生 SwiftUI，精美、轻量（< 1 MB），无 Dock 图标

## 🛠 技术

- 纯原生 **SwiftUI + AppKit**（`NSStatusItem` + `NSPopover`），无第三方依赖
- 农历基于系统 `Calendar(.chinese)`
- 24 节气采用 2000–2099 年天文历算日期表（修正旧寿星公式在闰年与个别年份的 1–2 天偏差）
- 节日含公历固定、农历固定、按周（母亲节/父亲节/感恩节）及除夕特判
- 法定节假日 休/班 联网获取并缓存到本地，内置 2026、2027 兜底数据

## 📦 安装

从 [Releases](https://github.com/zzusec/beijing-time-calendar/releases/latest) 下载 `.dmg`，
打开后把 App 拖进「应用程序」。

App 未做 Apple 公证（ad-hoc 签名），首次打开若提示「已损坏」或「无法验证开发者」，
在 App 上**右键 → 打开 → 打开**即可；或用命令行去掉隔离标记：

```bash
xattr -dr com.apple.quarantine /Applications/北京时间万年历.app
```

之后 App 内的「检查更新」可自动升级，不受此限制。

## 🛠 构建运行

需要 macOS 13+ 与 Xcode（含 Swift 5.9+）。

```bash
git clone https://github.com/zzusec/beijing-time-calendar.git
cd beijing-time-calendar
./build_app.sh           # 编译并打包为「北京时间万年历.app」
open 北京时间万年历.app    # 运行
```

把生成的 `北京时间万年历.app` 拖到「应用程序」即可正式安装，并在 App 内开启「开机自启动」。

重新生成图标（可选）：

```bash
swift make_icon.swift    # 生成 icon_1024.png
# 再用 iconutil 转 Resources/AppIcon.icns
```

## 🗓 维护假日数据

休/班 调休安排每年由国务院公布，App 会联网从
[NateScarlet/holiday-cn](https://github.com/NateScarlet/holiday-cn) 自动更新并缓存。
离线兜底数据在
[`Sources/BeijingTimeCalendar/HolidayService.swift`](Sources/BeijingTimeCalendar/HolidayService.swift)
的 `HolidayParser.builtin` 中，新年份按 `"yyyy-M-d"` 格式同步补充并更新测试即可。

农历、农历节日、节气均为自动计算/查表，无需维护；节气表覆盖 2000–2099 年，
位于 `ChineseCalendar.swift` 的 `CN.solarTermTable`。

## 📄 许可

[MIT](LICENSE)
