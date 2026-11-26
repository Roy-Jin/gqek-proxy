# 赣青二课代理平台 · Flutter 客户端

赣青二课平台的 Android 原生客户端，提供活动浏览、报名签到、待办处理与账号管理等功能，并支持基于 GitHub Releases 的应用内自动更新。

## 环境要求

- Flutter（Dart SDK `^3.9.0`）
- JDK 17
- Android SDK（版本见 `android/app/build.gradle.kts`）

## 本地运行

```bash
flutter pub get
flutter run
```

## 构建

```bash
# 发布用：按 ABI 拆包
flutter build apk --release --split-per-abi

# 通用包（包含全部 ABI）
flutter build apk --release
```

产物位于 `build/app/outputs/flutter-apk/`。

## 发布与自动更新

推送 `v*` tag 会触发 [release.yml](.github/workflows/release.yml) 自动构建并创建 Release：

```bash
git tag v0.1.0
git push origin v0.1.0
```

- `versionName` 取 tag（去掉 `v`）；`versionCode` 由语义化版本计算，保证不重置：
  `major*1000000 + minor*10000 + patch*100 + 99`，预发布版本用 1~98。
- Release 产物：`gqek-proxy-arm64-v8a.apk`、`gqek-proxy-armeabi-v7a.apk`、`gqek-proxy-x86_64.apk`、`gqek-proxy-universal.apk`、`SHA256SUMS.txt`。
- tag 含 `-`（如 `v0.1.0-beta.1`）会自动标记为预发布。
- Release 说明由 [release-notes.sh](.github/scripts/release-notes.sh) 按提交前缀（`feat:` / `fix:` 等）自动分类生成。

客户端通过 GitHub REST API 检查更新：启动时只关注最新正式版，预发布仅在用户手动「检查更新」时提示；下载时自动匹配设备 ABI，并调用系统下载器与安装器完成更新。

## 签名

签名材料随仓库提交（`android/key.properties` + `android/app/keystore.jks`），使 CI 与本地构建的签名保持一致，从而支持覆盖安装更新。

> 更换签名会导致已安装用户无法自动更新，必须卸载重装。

## 文档

- [架构与 UI 规范](docs/ui-architecture.md)
