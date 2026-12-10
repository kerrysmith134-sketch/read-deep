# 读透 ReadDeep · iOS 前端

> SwiftUI 可运行原型。设计说明见 [docs/03-UI-UX.md](../docs/03-UI-UX.md)。
> 预览：[六屏总览](../prototype/shots/overview.png) · [静态评审板](../prototype/review.html)。已加入 v0.5.3 的 Onboarding/BYOK、发送范围、陪读偏好、版本冲突、语音回退；仍是原型，不含真实网络、同步与模型调用。

## 跑起来

需要 Xcode 16+（本机用 27.2 验证）、[XcodeGen](https://github.com/yonaskolb/XcodeGen)。

```bash
cd ios
xcodegen generate
xcodebuild -project ReadDeep.xcodeproj -scheme ReadDeep \
  -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 17' \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO build

xcrun simctl boot "iPhone 17" || true
xcrun simctl install booted build/Build/Products/Debug-iphonesimulator/ReadDeep.app
xcrun simctl launch booted com.readdeep.app
```

也可以直接 `open ReadDeep.xcodeproj`，在 Xcode 里选 iPhone 模拟器运行。

## 演示路由

启动参数用于截图/评审，不影响正常使用：

```bash
xcrun simctl launch booted com.readdeep.app -demoScreen book
```

| 值 | 界面 |
|---|---|
| `home` | 书架（默认） |
| `add` / `addpicker` | 加书搜索 / 加书状态选择 |
| `book` | 书详情 |
| `session` / `voice` | 陪读 / 语音转写 |
| `card` | 思考卡草稿 |
| `archive` / `carddetail` / `weekly` | 档案 / 卡片回看 / 周复盘 |
| `settings` / `memory` | 我的 / AI 记忆 |
| `picker` | 换一本书 |
| `onboarding` / `onboarding-byok` | 首次启动 / 直接看 BYOK 屏 |
| `preference` | 陪读偏好提议 |
| `conflict` | 卡片版本冲突 |
| `voice-offline` | 语音离线不可用 |
| `empty` | 书架空态 |



## 结构

- `ReadDeep/DesignSystem/` — 令牌、字体、图标、组件；所有界面只从这里取值。
- `ReadDeep/Features/` — 九个界面与浮层。
- `ReadDeep/Resources/Fonts/` — Noto Serif CJK SC 子集（OFL，见 `OFL.txt`），启动时注册。
- `tools/make_icon.py` — 生成 1024px 印章图标。

## 这一版的边界

数据来自 `SampleData`（4 本书、4 张卡、一段陪读会话与一周复盘）；AI 回复是预置文本，语音是模拟转写；没有 Core Data、CloudKit、真实模型和埋点。所有界面状态与交互可点、可返回、可撤销，用来评审 UI/UX 与信息架构，而不是功能验收。

## 已知问题

- 模拟器首次安装后字体注册需要数秒，首帧会慢；后续启动正常。
- 衬线/阅读正文随动态字体缩放，导航与标签仍是固定字号。
- 已入档的卡只读，版本历史未做。
- 书与章节的软删除、恢复未接真实存储。
