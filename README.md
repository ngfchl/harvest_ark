# 收割机 · Harvest ArkUI-X

Harvest 的独立 ArkUI-X 跨平台客户端。工程目录为 `/Users/ngf/DevecostudioProjects/harvest_arkui`，与原 HarmonyOS 工程 `/Users/ngf/DevecostudioProjects/harvest_ark` 分离。桌面显示名为「收割机」，包名为 `com.harvest.ark`，版本 `2026.1221.01+306`。在鸿蒙设备上安装会替换同包名的原鸿蒙 Harvest。

## 工程结构

- `entry/src/main/ets` 是共用的 ArkTS 页面、模型和服务。
- `.arkui-x/android` 是 Android 原生工程。
- `.arkui-x/ios` 是 iOS 原生工程。
- `CrossPlatform.ets` 统一调用原生桥接。Android 使用 Keystore 加密凭据，iOS 使用 Keychain。浏览器打开和系统分享也通过原生实现。
- `scripts/stage-arkts.py` 将同一份 ArkTS 编译结果同步到两个原生工程。

## 构建

当前环境使用 ArkUI-X SDK `26.0.1.110`，路径 `/Users/ngf/Library/ArkUI-X/Sdk`，OpenHarmony SDK 为 `26.0.0.38`。

```sh
cd /Users/ngf/DevecostudioProjects/harvest_arkui
scripts/build-android.sh
scripts/build-ios.sh device
scripts/build-ios.sh simulator
```

Android APK 输出在 `.arkui-x/android/app/build/outputs/apk/debug/app-debug.apk`。iOS 模拟器应用输出在 `.arkui-x/ios/build/outputs/app/app.app`。iOS 真机未签名 IPA 输出在 `build/`。

Android Studio 自带 Java 21，Android SDK 位于 `/Users/ngf/Library/Android/sdk`。可通过 `DEVECO_STUDIO_HOME`、`ARKUIX_SDK_HOME`、`ANDROID_HOME` 覆盖脚本默认值。

## 设备安装

```sh
adb -s <设备序列号> install -r .arkui-x/android/app/build/outputs/apk/debug/app-debug.apk
xcrun devicectl device install app --device <UDID> <已签名的.app或.ipa路径>
```

小米 14 Pro 的已验证序列号为 `d1040e27`。iPhone 12 Pro Max 的 UDID 为 `00008101-000E35040A83001E`。iOS 上的原 Harvest 包名 `com.ptools.harvest` 与本工程不同，安装不会覆盖原应用。

## 已完成的适配与验证

- ArkTS 页面已能在 Android 和 iOS 原生窗口中渲染。
- Android 顶部重复安全区域已移除。浅色状态栏使用深色图标，背景跟随当前主题。
- Android 真机已验证登录恢复、真实仪表数据和状态栏显示。安卓模拟器验证了站点、站点详情、任务、下载器列表和站内通知历史。
- 下载器实时速度与名称、站点卡片、任务列表和通知历史可显示。没有执行真实下载、替换、删除或推送操作。
- iOS 真机 arm64 架构编译通过，iOS 模拟器构建和启动通过。
- iOS 模拟器的 Metal/Vulkan 空白画面已通过仅模拟器生效的 GPU 能力兼容处理修复。登录页、浅色布局、顶部间距和深色主题渲染已截图验证。真机编译不会启用该兼容处理。
- iOS 已补齐应用图标、版本号、本地 HTTP 服务访问和本地网络权限说明。

## 当前外部依赖与待验证项

- iOS 真机安装需要有效的 Apple 开发证书和匹配的描述文件。Xcode 当前只保存了登录被拒绝的 netgyz@163.com，需要在 Xcode 的 Accounts 中登录 guyuan / yuan gu 开发者账号。本机原有开发证书已过期，iPhone 也已明确拒绝该签名。登录完成后可执行 scripts/install-ios-device.sh。
- iPhone 上已有 `com.ptools.harvest` 可以启动。AllSign 中已有团队 `6A4B7VT47N` 的签名材料，但现有描述文件对应其他应用标识，P12 还需要其原有密码，因此没有直接用于本工程。
- iOS 模拟器的登录、真实数据、分享和 Keychain 写入尚待交互验证。iOS 真机已完成安装与登录页渲染，联网授权、登录、分享与凭据恢复尚待交互验证。
- 系统通知的原生授权与投递、文件导入导出和长截图的跨平台回归仍待补齐。普通 RSS、内置 RSS、跨站推送、双下载器大库与站点修改等清单继续沿用原 README 记录，不能将 HarmonyOS 验证直接记为 ArkUI-X 验证。
- 测试使用用户提供的 `http://127.0.0.1:5173` 后台及已有登录态，没有另起服务器。真实外部操作未执行。

## 安全说明

工程不保存账号密码、JWT、证书私钥或签名密码。本机签名材料只用于用户授权的安装与验证，不应复制到仓库。

## 仓库迁移记录

2026-12-31 使用 harvest_arkui 工程覆盖本仓库。覆盖前的旧工程代码已按功能提交，完整备份位于 `/Users/ngf/DevecostudioProjects/harvest_ark_before_arkui_20261231`。Git 历史与 `.sign` 本机签名材料已保留，签名材料不会提交。
