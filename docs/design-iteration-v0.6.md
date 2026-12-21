# 视觉迭代 v0.6 — 纸与墨 v2

> 2026-12-21。目标：在不破坏 [UI/UX 设计系统](03-UI-UX.md) 的「纸与墨」前提下，
> 把界面从「可读」推进到「有编辑感、有一致的呼吸节奏」。
> 不引入渐变、玻璃拟态或新的强调色。

## 设计取舍三条

1. **一屏只有一个朱砂点。** 新增的刻度（section tick）与活跃 Tab 胶囊都使用已有的
   `accent / accentSoft`，不再增加色彩噪声。
2. **层级靠字号与留白，不靠阴影。** 书架问候语降为 aside（19pt 衬线），
   主标题只留「今天读到哪儿了？」（display 字号）；卡片加 0.8pt hairline 而不是更重的阴影。
3. **动效只让步，不表演。** Tab 胶囊使用 0.44s spring（`RDMotion.calm`）滑动，仍遵守
   Reduce Motion（按钮缩放已处理）。

## 改了什么

| 位置 | 变化 | 文件 |
|---|---|---|
| 小节标题 | 3pt 朱砂刻度 + 字距；AX 字号下仍垂直堆叠 | `DesignSystem/Components.swift` (`RDSectionHeader`) |
| 设置页 | 用 `RDSectionHeader` 统一小节抬头（之前是裸 Kicker） | `Features/Settings/SettingsView.swift` |
| 标签栏 | 活跃项加 `accentSoft` 胶囊，`matchedGeometryEffect` 切换；44pt 命中不变 | `Components.swift` (`RDTabBar`) |
| 卡片 | 0.8pt hairline 描边，保留原两层阴影 | `Components.swift` (`RDCard`) |
| 主按钮 | 8% 内描边 + 柔投影；禁用、缩放手势不变 | `Components.swift` (`RDButton`) |
| 书架 | 问候语降级；标题「今天读到哪儿了？」独立成 display；日期前加朱砂短线 | `Features/Shelf/ShelfView.swift` |
| 周复盘 | 小节标题加刻度；统计/卡片/问题块加 hairline | `Features/Archive/WeeklyReviewView.swift` |

## 截图

浅色默认字号与深色：

| | |
|---|---|
| ![shelf](screens/v0.6/shelf-light.png) | ![archive](screens/v0.6/archive-light.png) |
| ![weekly](screens/v0.6/weekly-light.png) | ![settings](screens/v0.6/settings-light.png) |
| ![dark shelf](screens/v0.6/shelf-dark.png) | |

改动前截图保留在 `build/screens/ui-pass/before-*.png`（不入库）。

## 未改变 / 明确不做

- 颜色、字体家族、22pt 页边距、卡片 20 圆角、按钮 18 圆角。
- 不加渐变、不加玻璃/毛玻璃、不加新强调色。
- Tab 标签仍封顶 `accessibility1`（否则 AX5 下标签栏占屏幕 20%）。
- 所有 accessibilityIdentifier 与文案保持，UI 用例的断言不受影响。

## 验证

- `xcodebuild build` → BUILD SUCCEEDED；`swift test` → 全绿（视觉改动不触碰 Core）。
- 模拟器 iPhone 17 / iOS 27：shelf、archive、weekly、settings、onboarding、bookDetail、
  cardDetail 浅色 + shelf/weekly 深色截图逐张目检。
- 版本 0.6.0（build 7）。
