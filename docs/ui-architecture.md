# 赣青二课代理平台 · 架构与 UI 规范

> 适用范围：`lib/` 下全部代码。新增页面、组件或模块时以本文为准。

## 1. 技术栈

| 能力 | 选型 |
| --- | --- |
| 框架 | Flutter（Dart SDK `^3.9.0`） |
| 目标平台 | Android、Windows（桌面端适配见第 17 节） |
| 状态管理 | `flutter_riverpod` 2.x（`Notifier` 家族） |
| 网络 | `dio` + 自研 `CryptoInterceptor` |
| UI 基础库 | `prism_ui` 0.1.3（自绘组件、液态玻璃、容器变换、无 Material 依赖） |
| 主题取色 | `dynamic_color`（Android 12+ 取壁纸色） |
| 其他 | `cached_network_image`、`shared_preferences`、`package_info_plus`、`connectivity_plus`、`qr_flutter`、`url_launcher`、`markdown`、`pub_semver` |

视觉层以 `prism_ui` 与项目内设计系统为主，不使用 `MaterialApp` 与 Material 3 的主题体系。

## 2. 目录与分层

```
lib/
  main.dart                入口：初始化绑定、预读系统色、启动 GqekApp
  app/                     装配层（只做组装，不含业务）
    app.dart               PrismApp：主题、字号、玻璃、语言、首页 RootGate
    l10n/                  中英文案委托
    pages/boot_page.dart   启动校验页
    pages/root_gate.dart   登录门控
    providers/             全局 Provider 汇总（ApiClient / Session / Storage）
    shell/root_shell.dart  三 Tab 主骨架 + 悬浮导航栏
    theme/                 app_appearance.dart（外观记录）+ app_theme.dart（主题构建）
  core/                    基础层（无业务语义）
    config/                常量与构建期开关
    crypto/                AES / RSA / MD5 与临时密钥
    network/               ApiClient、拦截器、请求编解码、错误与结果类型
    services/              原生通道封装
    state/                 全局重载信号
    storage/               shared_preferences 封装与键常量
    ui/                    设计系统（tokens、design、widgets）与全局提示
    utils/                 日志、错误文案、网络状态、JSON 读取
  modules/                 业务模块（按业务域闭合）
    <module>/{domain,data,state,ui}
```

平台壳：`android/`（原生下载/安装通道与签名）、`windows/`（Win32 runner）、`tool/installer.iss`（Inno Setup 安装包脚本）。

依赖规则：

1. `core` 不得依赖 `modules`；`app` 可依赖两者；`modules` 之间禁止互相 import。
2. 跨模块通信只允许三条路径：页面跳转、`app/providers` 暴露的 Provider、`core` 的全局服务（Toast、存储、原生能力）。
3. UI 只读 `state/` 暴露的 Provider，不直接调用 `data/`；`data/` 只依赖 `core/network`。

## 3. 启动链路

```
main.dart
  └─ GqekApp (PrismApp)
       └─ RootGate
            ├─ 未完成校验 → BootPage
            ├─ 未登录     → LoginPage
            └─ 已登录     → RootShell（活动 / 待办 / 关于）
```

- `main.dart` 先创建 `ProviderContainer`，读取 `systemSeedsProvider`（壁纸色）后再启动 App，保证首帧主题就是最终配色。
- `GqekApp` 使用 `PrismApp` 而非 `MaterialApp`，它负责：亮/暗 `ThemeData`、`themeMode`、全局字号缩放（`0.8`~`1.4`）、液态玻璃质量、`zh_CN` 语言、全局 `DefaultTextStyle`、`TonalButtonTheme`、`ViewScope`（宽度 < 600 视为手机）。
- `RootGate` 只做三态判断，不承载业务。
- `RootShell` 在首帧后调用 `maybeCheckForUpdates`，启动时静默检查更新。

## 4. 导航与转场

**没有命名路由表，也不使用 go_router。** 所有页面都是普通 Widget，通过构造参数接收数据。

| 场景 | 方式 | 说明 |
| --- | --- | --- |
| 打开二级页（卡片、列表行） | `OpenContainer`（zoom 容器变换） | 由 `AppOpenRow(page:)` 或活动行统一封装，新页从点击位置放大展开 |
| 打开普通子页（如调试子页） | `BaseNavigator.push(context, page)` | prism_ui 提供的 push 包装，复用统一转场 |
| 对话框 | `showFloatingDialog` | 悬浮卡片式弹窗，更新弹窗、确认框均用它 |
| 底部弹层 | `showAppSheet` / `showAppConfirm` | 项目内封装，带统一圆角与标题 |
| 返回 | `Navigator.maybePop` / `AppBackButton` | 子页标题栏左侧返回键 |

约定：

- 二级页面统一使用 `AppSubpageScaffold`，根页面使用 `AppPageScaffold`。
- 页面之间传参用构造函数，不引入全局路由参数解析。
- 共享元素动画统一走 `OpenContainer` 的容器变换，页面内不再手写 `Hero`。

## 5. 主题与外观

外观由单条记录 `AppAppearance` 描述并持久化（键 `gqek:appearance`），修改后整个 App 立即重绘，无需重启。

| 字段 | 取值 | 作用 |
| --- | --- | --- |
| `themeMode` | `system` / `light` / `dark` | 亮暗模式 |
| `seed` | 青碧、海蓝、靛青、紫罗兰、蔷薇、琥珀、苔绿、石墨 | 种子色 |
| `colorStyle` | `vivid` / `tinted` / `soft` / `monochrome` | prism_ui 配色风格 |
| `glass` | `off` / `standard` / `ultra` | 液态玻璃强度 |
| `textSize` | 小 0.92 / 标准 1.0 / 大 1.08 / 特大 1.18 | 全局字号缩放 |
| `tabAnimation` | `none` / `slide` / `fade` | 主 Tab 切换动画 |
| `useSystemColor` | bool | 是否用壁纸色替代种子色 |

主题构建：

- `AppTheme.of(appearance, brightness, systemSeed:)` 统一调用 `ColorScheme.fromSeed(seedColor, brightness, style)`，亮暗两套由同一记录生成。
- `systemSeedsProvider` 通过 `DynamicColorPlugin.getCorePalette()` 取 Android 12+ 核心色（浅色取 tone 40、深色取 tone 80），失败回退 `getAccentColor()`，再失败则使用配置种子色。
- 选中具体色卡时调用 `selectSeed`，会同时关闭 `useSystemColor`，避免"选了色却仍是壁纸色"。
- 语义色（信息/成功/警告/禁用/图片蒙层）集中在 `AppSemanticColors`，通过 `ColorScheme.semantic` 扩展取用，随亮暗自动切换。

## 6. 设计令牌

定义在 [tokens.dart](lib/core/ui/tokens.dart)，页面不得硬编码数值。

| 令牌 | 内容 |
| --- | --- |
| `AppRadii` | xs 8、sm 12、group 14、md 16、card 20、lg 24、sheet 28、xl 32、pill 999 |
| `AppSpacing` | page 16、section 16、card 16、gap 12、dockGap 28 |
| `AppMotion` | fast 150ms、base 220ms、slow 320ms；`standard` = easeOutCubic，`emphasized` = cubic(0.05, 0.7, 0.1, 1) |
| `appContentMaxWidth` | 720，宽屏下正文最大宽度 |
| `AppHeroTag` | 共享元素 Tag 生成器（保留给后续 Hero 场景） |

## 7. 组件清单

全部通过 `core/ui/design/design.dart` 统一导出，页面只 import 这一个文件。

**页面骨架**

| 组件 | 用途 |
| --- | --- |
| `AppPageScaffold` | 根页面骨架：标题、`actions`、可选搜索栏，body 在标题栏下滚动且标题栏常驻 |
| `AppSubpageScaffold` | 被推入的页面骨架：紧凑标题 + 返回键，可选 `bottomBar`、键盘避让 |
| `AppPageHeader` | 标题栏本体（根页大标题 / 子页紧凑标题），由 `PrismScaffold` 挂载 |
| `AppBackButton` | 玻璃返回键，使用自有返回图标 |
| `AppBarIconButton` | 标题栏右侧图标按钮，玻璃底由标题栏提供 |

**卡片与列表**

| 组件 | 用途 |
| --- | --- |
| `AppCard` | 通用内容卡 |
| `AppSectionTitle` / `SectionHeader` | 区块标题 |
| `AppListGroup` | 分组容器，自动处理首尾行圆角 |
| `AppTile` / `AppIconBadge` | 图标 + 标题 + 副标题 + 尾部的信息行 |
| `AppSwitchTile` | 整行可点的开关项 |
| `AppSegmentedTile<T>` / `AppOptionsRow<T>` | 多选一设置项（分段、下拉选项） |
| `AppSliderTile` | 带滑块的数值项 |
| `AppListRow` / `AppOpenRow` / `AppToggleRow` | 纯展示行 / 带容器变换的跳转行 / 开关行 |
| `AppSection` | 带标题的设置分组 |
| `AppPill` / `StatusChip` | 小标签与状态胶囊 |

**弹层与提示**

| 组件 | 用途 |
| --- | --- |
| `AppSheetBody` + `showAppSheet` | 底部弹层内容与打开入口 |
| `appSheetHeightOf` | 弹层高度计算（屏高占比，宽屏下封顶） |
| `showAppConfirm` / `showConfirmDialog` | 确认框 |
| `showResultDialog` | 结果提示框（成功/失败/信息） |
| `ToastService` | 全局轻提示，`info/success/error` |
| `AppStateView` / `AppEmpty` / `AppErrorState` / `AppSkeleton` / `AppLoading` | 状态占位 |

**搜索、Tab 与导航**

| 组件 | 用途 |
| --- | --- |
| `AppBarSearch` | 标题栏搜索框（液态玻璃、可展开动效） |
| `BarSearchMotion` / `BarSearchOverlay` | 搜索展开/收起动画与浮层 |
| `AppTabStrip` | 页内分段 Tab（如活动页的志愿/文体） |
| `AppNavDock` + `AppNavDestination` | 悬浮液态玻璃底部导航，`insetOf(context)` 提供安全区高度 |
| `ScrollRegistry` | Tab 滚动位置注册表，用于"再点当前 Tab 回到顶部" |

**图片**

| 组件 | 用途 |
| --- | --- |
| `AppNetworkImage` | 带占位、错误与 `memCacheWidth` 的图片 |
| `AppLogo` | 应用标识 |

## 8. 页面结构规范

1. 根 Tab 页统一使用 `AppPageScaffold`，搜索栏通过 `search` 传入，展开状态由 `searching` / `onSearchingChanged` 受控。
2. 二级页统一使用 `AppSubpageScaffold`；需要底部操作区的页面把组件传给 `bottomBar`，由骨架处理安全区。
3. 列表页必须包含：首屏骨架、空态、错误重试、触底加载；列表页的滚动控制器需在 `initState` 中 `ScrollRegistry.attach`，`dispose` 中 `detach`。
4. 页面底部留白使用 `BottomInsetScope` 与 `AppNavDock.insetOf(context)`，禁止写死像素值，避免被悬浮导航栏遮挡。
5. 宽屏下正文以 `appContentMaxWidth` 居中约束。
6. 间距只用 `AppSpacing`，圆角只用 `AppRadii`。

## 9. 状态管理规范

- 控制器统一为 `Notifier<T>`，通过 `NotifierProvider<Controller, State>` 暴露，命名 `xxxProvider`。
- 数据层 API 以 `Provider<XxxApi>` 暴露，控制器内用 `ref.read` 获取。
- 状态类不可变，提供 `copyWith`；对外方法只做"改状态 + 落盘"两件事。
- 持久化统一走 `AppStorage`，控制器 `build()` 中读取、写方法中 `writeJson`，保证启动即恢复。
- UI 用 `ref.watch` 订阅，能用 `select` 收窄的必须收窄（如 `appAppearanceProvider.select(...)`）。
- 全局共享的 Provider 放在 `app/providers/app_providers.dart`；模块私有 Provider 留在模块内。

## 10. 网络与加密

`ApiClient` 是唯一的 HTTP 出口：

```dart
Future<ApiResult> request(url, {method, params, data, headers, isToken, isEncrypt, token, timeout, timestampDifference})
Future<ApiResult> get / post / put / delete(...)
```

- `isToken` 控制是否附带登录态；`isEncrypt` 控制请求体是否加密；`timestampDifference` 用于签名时间校正。
- `CryptoInterceptor` 在 `onRequest` 完成参数签名与 AES/RSA 加密、在 `onResponse` 完成响应解密，元信息通过 `CryptoMeta` 随请求 `extra` 传递。
- 加解密在独立 isolate 中执行（`RequestCrypto.prepareAsync` / `decodeAsync`），主线程只做模型映射。
- 失败统一抛 `ApiException`（携带 `ApiErrorKind`：网络、超时、离线等），UI 用 `errorMessage(error)` 转中文文案。
- 请求结果统一为 `ApiResult`（`ok` / `status` / `headers` / `data` / `raw`）。

## 11. 持久化

| 键 | 内容 |
| --- | --- |
| `app-global` | 全局状态（当前账号等） |
| `app-accounts` | 已保存账号列表 |
| `app-settings` | 通用设置（默认启动入口等） |
| `app-update-settings` | 更新偏好（自动检查、代理开关与顺序） |
| `gqek:appearance` | 外观记录 |

## 12. 原生能力

`NativeService` 是平台能力的唯一出口：Android 走 `MethodChannel`（`MainActivity` 实现）；Windows 的更新下载与安装由 `DesktopUpdateService` 以 Dart 实现同一契约（共享类型在 `download_snapshot.dart`），其余不支持的调用静默降级：

| 方法 | 作用 |
| --- | --- |
| `openExternal` | 用系统浏览器打开链接 |
| `copyText` / `shareText` | 复制到剪贴板 / 系统分享（平台不支持时回退剪贴板） |
| `appVersion` / `appBuild` | 读取 versionName / versionCode（两端语义一致） |
| `supportedAbis` | 设备支持的 ABI 列表（Android） |
| `startUpdateDownload` | 开始下载安装包（Android 系统下载器，Windows Dio 下载） |
| `updateDownloadProgress` | 查询下载进度（`DownloadSnapshot`） |
| `cancelUpdateDownload` | 取消下载 |
| `installUpdate` | 唤起安装（Android FileProvider 安装器，Windows 启动 Inno 安装包） |
| `moveToBackground` | 退到后台（Android `moveTaskToBack`；桌面端无操作） |

## 13. 业务模块

| 模块 | 页面 | 主要状态 |
| --- | --- | --- |
| `activity` | `ActivityListPage`（志愿/文体双 Tab、搜索、分页）、`ActivityDetailPage`（报名、签到签退、成员） | `ActivityListController` |
| `todo` | `TodoPage`（待办/已办双 Tab、搜索） | `TodoController` |
| `auth` | `LoginPage` | `SessionController`、`AccountsController` |
| `about` | `AboutPage`（账号/设置/应用三分组）、`AccountsPage`、`ProjectPage` | `SettingsController`、`debugUnlockedProvider` |
| `settings` | `AppearancePage`（外观主题） | `SettingsController`、`AppAppearanceController` |
| `debug` | `DebugHomePage` 与账号、网络、日志、桥接、代理、存储六个子页 | `DebugUnlockController`、各页本地状态 |
| `update` | `UpdateDialog`（悬浮弹窗） | `UpdateController` |

`about` 页是设置的唯一入口：外观、启动入口、更新选项、账号管理、项目信息、恢复默认设置都在这里；调试入口默认隐藏，解锁后才出现。

## 14. 更新模块

- 检查：自动检查走 GitHub `releases/latest`（仅正式版），手动检查走 `releases` 列表（含预发布），版本比较用 `pub_semver`。GitHub 请求失败时回退 Gitee 的 `releases` 列表（预发布按 tag 识别，且只接受包含当前平台安装包的版本：Android 匹配 APK、Windows 匹配 exe）；Gitee 附件由人工上传，下载失败时同样会作为回退线路（含预发布）。
- 选包：Android 按设备 ABI 顺序匹配 `arm64-v8a` → `armeabi-v7a` → `x86_64`，无匹配回退通用包（`assetForAbi`）；Windows 优先匹配 x64 安装包（`assetForWindows`）。
- 下载与安装：`NativeService` 接管，下载进度 500ms 轮询回写状态；Android 由系统下载器与安装器完成，Windows 下载到应用支持目录 `update/` 后启动 Inno 安装器覆盖安装（安装器自动关闭运行中的旧版本）。
- 弹窗：`UpdateDialog` 用状态机驱动（检查中 / 已是最新 / 有更新 / 错误），更新说明由 `ReleaseNotesView` 渲染 GitHub Release 的 Markdown。

## 15. 动效规范

| 场景 | 实现 |
| --- | --- |
| 主 Tab 切换 | `AppTabAnimation` 三档：`slide` 位移、`fade` 原地淡入、`none` 直切；时长取 `AppMotion.fast` |
| Tab 页面保活 | 离屏页保留状态（`KeepScope` + `PageActivityScope`），关闭动画与焦点（`TickerMode`、`ExcludeFocus`） |
| 打开二级页 | `OpenContainer` 容器变换，从触发元素放大展开 |
| 再点当前 Tab | `ScrollRegistry.scrollToTop` 回到顶部 |
| 悬停/选中反馈 | `AnimatedContainer` + `AppMotion.fast` + `AppMotion.emphasized` |

## 16. 编码约定

1. 注释一律使用简短英文；面向用户的文案使用中文。
2. 文件命名 `snake_case.dart`，类名 `PascalCase`，常量放 `tokens.dart` 或模块内 `domain`。
3. 所有可 `const` 的 Widget 保持 `const`。
4. 模块内部文件不外泄：跨模块只 import 对方的 `ui/` 页面或暴露的 Provider。
5. 新增共享组件必须放进 `core/ui/design` 或 `core/ui/widgets`，并在 `design.dart` 中导出。
6. 提交前执行 `flutter analyze` 与 `flutter test`，两者必须零问题。

## 17. Windows 桌面适配

- 平台壳：`windows/`（Win32 runner）。窗口标题为应用名，初始 430×930（手机竖屏比例，工作区不足时等比缩小）居中显示，最小 360×560；应用图标复用 Android 启动图标（`windows/runner/resources/app_icon.ico`）。
- 缓存：`CacheService` 统一使用 `getApplicationCacheDirectory()`（Android 为应用 cache 目录，Windows 为 `%LOCALAPPDATA%` 下应用专属目录，而不是共享 `%TEMP%`），网络图片（`CacheService.imageCache`）与「清理缓存」只读写该目录。
- 版本信息：exe 的 `ProductVersion` 写入 `versionName+buildNumber`，`package_info_plus` 解析后的 version / buildNumber 与 Android 的 versionName / versionCode 语义一致，更新比较无需区分平台。
- 打包：`tool/installer.iss`（Inno Setup 6.3+ / 7.x，中文语言文件内置在 `tool/Languages/`）生成 `gqek-proxy-windows-x64-setup.exe`，随后 `tool/patch-installer.ps1` 将 exe 的加载器 manifest 等长改写为 `requireAdministrator`（Inno 默认 `asInvoker`，会先解包到 `%TEMP%` 再提权，在拦截非管理员创建临时目录的环境里会直接报错误 5）。安装器请求管理员权限，默认装到 `{autopf}\gqek-proxy`（Program Files），`AppId` 固定保证覆盖安装；`CloseApplications=force` 让安装器自动关闭运行中的旧版本。发布流水线（`release.yml` 的 `windows` job）自动构建、打补丁并随 Release 分发。
- UI：底部弹层高度统一经 `appSheetHeightOf` 计算，宽屏下封顶 640px；子页按 Esc 返回（搜索态先收起搜索栏）；关闭窗口即退出应用，不存在移动端的「返回退后台」语义。
- 更新：桌面端把安装包下载到应用支持目录 `update/`，`download_state.json` 记录已下载包（文件存在即视为下载完成，与 Android `DownloadManager` 语义一致）；「立即安装」经 PowerShell `Start-Process -Verb RunAs` 以管理员身份启动 Inno 安装器（触发 UAC；CreateProcess 无法拉起 requireAdministrator 清单的 exe），用户取消安装或 UAC 则保留安装包继续提示。清理安装包会真实删除 `update/` 目录下的包文件。
