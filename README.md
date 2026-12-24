# 赣青二课代理平台 · Flutter 客户端

赣青二课平台的原生客户端（Android / Windows），提供活动浏览、报名签到、待办处理与账号管理等功能，并支持基于 GitHub Releases 的应用内自动更新。

## 环境要求

- Flutter（Dart SDK `^3.9.0`）
- JDK 17 与 Android SDK（Android 构建，版本见 `android/app/build.gradle.kts`）
- Visual Studio 2022（「使用 C++ 的桌面开发」工作负载，Windows 构建）
- Inno Setup 6.3+ / 7.x（仅打包 Windows 安装包需要）

## 本地运行

```bash
flutter pub get

# Android
flutter run

# Windows
flutter run -d windows
```

## 构建

```bash
# Android 发布用：按 ABI 拆包
flutter build apk --release --split-per-abi

# Android 通用包（包含全部 ABI）
flutter build apk --release

# Windows
flutter build windows --release
```

Android 产物位于 `build/app/outputs/flutter-apk/`，Windows 产物位于 `build/windows/x64/runner/Release/`。

打包 Windows 安装包（产物输出到 `dist/gqek-proxy-windows-x64-setup.exe`）：

```bash
iscc tool\installer.iss /DAppVersion=0.1.0
pwsh -File tool\patch-installer.ps1 -Path dist\gqek-proxy-windows-x64-setup.exe
```

> Inno Setup 生成的加载器 manifest 为 `asInvoker`，会在申请管理员权限之前先解包到 `%TEMP%`；`patch-installer.ps1` 将其等长改写为 `requireAdministrator`，让 Windows 在启动时先请求 UAC 再解包，避免非管理员上下文创建临时目录被拒绝。

## 发布与自动更新

推送 `v*` tag 会触发 [release.yml](.github/workflows/release.yml) 自动构建并创建 Release：

```bash
git tag v0.1.0
git push origin v0.1.0
```

- `versionName` 取 tag（去掉 `v`）；`versionCode` 由语义化版本计算，保证不重置：
  `major*1000000 + minor*10000 + patch*100 + 99`，预发布版本用 1~98。
- Release 产物：`gqek-proxy-arm64-v8a.apk`、`gqek-proxy-armeabi-v7a.apk`、`gqek-proxy-x86_64.apk`、`gqek-proxy-universal.apk`、`gqek-proxy-windows-x64-setup.exe`、`SHA256SUMS.txt`。
- tag 含 `-`（如 `v0.1.0-beta.1`）会自动标记为预发布。
- Release 说明由 [release-notes.sh](.github/scripts/release-notes.sh) 按提交前缀（`feat:` / `fix:` 等）自动分类生成。
- CI 仍会把 Release 元信息（标题、更新说明、预发布标记）同步到 Gitee 镜像（`roy-jin/gqek-proxy`），但不再自动上传附件，附件需手动上传；客户端在 GitHub 请求失败时会回退到 Gitee Releases 检查更新与下载（含预发布 tag，按当前平台匹配 APK / Windows 安装包）。

客户端通过 GitHub REST API 检查更新：启动时只关注最新正式版，预发布仅在用户手动「检查更新」时提示；下载时自动匹配当前设备（Android 按 CPU 架构匹配 APK，Windows 匹配安装包）。Android 调用系统下载器与安装器完成更新；Windows 将安装包下载到应用私有目录后以管理员身份启动 Inno Setup 安装器覆盖安装（会弹出 UAC 确认），安装器会自动关闭正在运行的旧版本。

## 签名

### Android

签名材料随仓库提交（`android/key.properties` + `android/app/keystore.jks`），使 CI 与本地构建的签名保持一致，从而支持覆盖安装更新。

> 更换签名会导致已安装用户无法自动更新，必须卸载重装。

### Windows

安装包未做代码签名，首次双击会触发 SmartScreen 提示：点「更多信息」→「仍要运行」即可；安装器请求管理员权限（UAC），默认安装到 `C:\Program Files\gqek-proxy`。应用内更新同样会弹出 UAC 确认。

## 文档

- [架构与 UI 规范](docs/ui-architecture.md)
