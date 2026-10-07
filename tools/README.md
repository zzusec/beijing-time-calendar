# 调试工具

状态栏 / 弹窗这类问题用肉眼看截图很难定位，这些一次性小工具是用来量化的。
都是独立 Swift 脚本，编译方式：

```sh
swiftc -O axbar.swift -o axbar
```

**已编译的可执行文件也提交在仓库里**（`axbar`、`wins`、`clickat`、`px`、`panel`），
因为复现问题时经常是先把现场冻结下来再分析，重新编译会打乱节奏。改了 `.swift`
记得重新编译一份。

## 定位与几何

| 工具 | 用法 | 说明 |
|---|---|---|
| `axbar` | `axbar <pid>` | 通过辅助功能 API 读状态栏项的位置/尺寸，打印 centerX |
| `wins` | `wins <pid>` | 列出该进程所有窗口（含 layer），弹窗窗口的 frame 从这里看 |
| `screeninfo` | `screeninfo` | 屏幕 frame / visibleFrame / scale |
| `poll` | `poll <pid>` | 高频轮询窗口 frame，观察布局是否被系统反复覆盖 |
| `panel` | `panel <img> <x0> <y0>` | 从截图里找出面板的实际范围 |

## 截图与像素

| 工具 | 用法 | 说明 |
|---|---|---|
| `px` | `px <img> <x0> <y0> <x1> <y1>` | 区域内颜色直方图，并标记高饱和色（用于比对配色） |
| `cols` | `cols <img> <y0> <y1> <x0> <x1>` | 把非背景像素按列分组，用于量文字/角标的位置 |
| `colscan` / `colcolor` / `colorbox` / `diffbox` / `orangecols` / `findorange` | 见各自 `usage` | 颜色与区域的细粒度分析 |
| `toprow` / `lastrow` / `ascii` | 见各自 `usage` | 从 PNG 提取首/末个深色行、或转 ASCII 看版式 |
| `stitch` | `stitch <out> <gap> <img1> <img2>` | 并排拼接两张截图，用于 A/B 对比 |
| `ocr` | `ocr <img>` | 视觉识别文字，用于确认弹窗渲染内容 |

## 交互与进程

| 工具 | 用法 | 说明 |
|---|---|---|
| `clickat` | `clickat <x> <y>` | 合成真实鼠标点击（全局坐标，单位是点） |
| `allw` / `allw2` / `win2` / `appwin` | `<pid>` | 列窗口的不同写法，排查窗口层级用 |
| `menubar` / `geom` | 见 `usage` | 菜单栏与几何辅助 |
| `movewin` / `vruns` / `burst` | 见 `usage` | 早期实验用，`burst` 连拍会拿到黑帧，已弃用 |

## 坑

- **快速连拍 `screencapture` 会返回黑帧**，不能用于逐帧分析。要看几何变化用 `poll`。
- `frontapp` 会崩（退出码 133）：`NSApp` 在 app 上下文之外是 nil。已弃用。
- `NSApp.windows` 里同时有 `NSStatusBarWindow`（状态栏项，layer 25）和弹窗窗口，
  用 `String(describing: type(of:))` 过滤。
- 测试多个实例时会看到重复的状态栏项，测之前先 `pkill` 干净。
