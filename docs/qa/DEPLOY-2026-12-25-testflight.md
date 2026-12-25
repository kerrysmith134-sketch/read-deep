# TestFlight 部署记录 — 2026-12-25

- 版本：**0.9.0 (10)**，bundle `com.readdeep.app`，team `XC9LAN9MW9`（CAIGANG CHU）
- App Store Connect app id：**6852106309**（name `ReadDeep`，SKU `readdeep-001`，zh-Hans）
- 归档：`build/TestFlight/ReadDeep-0.9.0-10.xcarchive`
- 已签名 IPA：`build/TestFlight/export/ReadDeep.ipa`
  - 描述文件 `iOS Team Store Provisioning Profile: com.readdeep.app`（beta-reports-active=true，get-task-allow=false）
- 上传：`xcodebuild -exportArchive`（destination=upload）→ **Upload succeeded 21:38:58**
  - build id `b85231e1-a21d-4ec2-8afa-bb0639f3fea8`，processingState=`VALID`
  - usesNonExemptEncryption=false
- TestFlight：内部测试组 **「内部测试」**（`f8136ff2-5614-4a2f-8b64-4427aee25b5b`，isInternalGroup=true）
  已包含该 build；内部测试者 kerry.chu@icloud.com（betaTester `cb6e81e9…`，INVITED）
  - `internalBuildState = IN_BETA_TESTING`，autoNotifyEnabled=true
  - 已写 zh-Hans what's-new 文案
- 链接：https://appstoreconnect.apple.com/apps/6852106309/testflight/ios

## 手机安装

1. 在 iPhone 上打开 TestFlight（或先装 App Store 的 TestFlight）。
2. 用 kerry.chu@icloud.com 接受「ReadDeep」测试邀请（邮件 / TestFlight 内）。
3. 安装 **ReadDeep 0.9.0 (10)**。

## 备注

- App Store Connect API 不能创建 app 记录：本次先在网页新建，之后全程 API 完成
  （注册 bundle id → 自动签名归档 → 导出 → 上传 → 创建内部组 → 加 tester → 写 whats-new）。
- 首次启动是引导页：可填入自己的模型 Key（BYOK）或稍后配置；CloudKit 容器未启用（本地 SQLite）。
- 环境 API Key：`~/.appstoreconnect/private_keys/AuthKey_3M257TGQXS.p8`，Issuer
  `73bc0f9a-1746-4977-85b3-1b7fe25dba2b`（不入库）。
- 注意：`xcrun altool --upload-app` 在本机卡住（12 分钟无输出、CPU 持续占用）；
  改为 `xcodebuild -exportArchive` + `destination=upload` 即成功。后续发版用后者。
