# 江湖行 iOS 版（多开系列）

安卓多开系列的 iOS 移植。同一套源码，5 个构建目标：江湖行双开 / 三开 / 四开 / 五开 / 六开。

## 功能

- 启动网页锁死 `http://175.178.190.184/`，不可修改
- 每个号位独立数据存储（iOS 17+ 持久隔离），**各号位分别登录不同账号，互不影响**
- 紧凑顶栏：logo + 标题/状态行 + 号位按钮行，号位间一键热切换（不重载）
- 设置：保持屏幕常亮 / 手机紧凑显示 / 后台保活 / 沉浸模式 / 清理缓存
- 后台保活：静音音频循环（iOS 无前台服务，此为可行方案，尽力而为）

## 目录结构

```
├── project.yml                  # XcodeGen 工程定义（5 个 target）
├── Sources/                     # 全部 Swift 源码（共用）
│   ├── AppDelegate.swift
│   ├── SlotConfig.swift         # 锁定网址 / 号位配置
│   ├── SlotSession.swift        # 单号位 WebView + 独立数据存储
│   ├── SlotContainerViewController.swift  # 主界面
│   ├── SettingsViewController.swift
│   ├── KeepAliveAudio.swift     # 静音保活
│   └── Theme.swift
├── Resources/Assets.xcassets    # 图标（复用安卓版图标）
└── .github/workflows/build-ipa.yml  # 云端自动打包流水线
```

## 构建：路线 A —— 没有 Mac（推荐）

用 GitHub 的免费云 Mac 自动编译，再用 Sideloadly 签名安装：

1. 注册/登录 [GitHub](https://github.com)，新建一个**公开**仓库（公开仓库 Actions 免费）
2. 把本文件夹**全部内容**上传到仓库（网页上传或 GitHub Desktop 均可）
   - **注意**：`.github` 是隐藏文件夹，务必确认它上传成功（网页上传时它最容易漏），它里面是自动打包脚本
3. 仓库页面点 **Actions** 标签 → 左侧选 **Build Unsigned IPAs** → 右侧 **Run workflow** → 等待约 10 分钟
4. 构建完成后，在该次运行页面底部 **Artifacts** 下载 `JianghuX-unsigned-ipas.zip`，解压得到 5 个 IPA
5. 电脑（Windows/Mac 均可）安装 [Sideloadly](https://sideloadly.io)，iPhone 数据线连电脑
6. Sideloadly 里登录你的 Apple ID，把 IPA 拖进去，点 Start，手机上信任开发者后即可使用

**签名限制（苹果规定）**：
- 免费 Apple ID：签名 **7 天有效**，到期需重新连电脑签名；同时最多侧载 **3 个应用**
- 付费开发者账号（$99/年）：签名 1 年有效，数量不限
- 每次重新签名 = 卸载重装，登录数据会清空，需重新登录各号位

## 构建：路线 B —— 有 Mac

```bash
brew install xcodegen
cd 江湖行iOS
xcodegen generate        # 生成 JianghuX.xcodeproj
open JianghuX.xcodeproj  # Xcode 里选 Jianghu2~6 任一 scheme，连手机直接 Run
```

## 安装到 iPhone

### 方式一：TrollStore 永久安装（iOS 14.0 ~ 16.6.1，推荐）

装一次 TrollStore，之后所有 app **永久免签**：无 7 天限制、无 3 个 app 数量限制、不需要 Apple ID，5 个多开 app 可全部同时安装，重装系统前一直有效。

1. 一次性操作：按 [TrollStore 官方仓库](https://github.com/opa334/TrollStore) 指引在你的系统版本上装好 TrollStore（不同小版本方法不同）
2. 把 5 个 IPA 传到手机（AirDrop / Safari 直接下载 / 网盘均可，之后无需电脑）
3. 「文件」App 里长按 IPA → 共享 → **TrollStore** → Install
4. 桌面出现图标，永久可用；IPA 本身无需签名，TrollStore 直接安装

**注意**：iOS 16.7 及以上 TrollStore 不支持，只能走方式二。

### 方式二：Sideloadly 签名（其他版本 / 不装 TrollStore）

1. 电脑（Windows/Mac 均可）安装 [Sideloadly](https://sideloadly.io)，iPhone 数据线连接
2. Sideloadly 登录 Apple ID（建议用 App 专用密码），拖入 IPA → Start
3. 手机上设置 → 通用 → VPN与设备管理 → 信任你的 Apple ID
4. 免费 Apple ID 限制：签名 7 天有效、同时最多 3 个 app——五开/六开需分批签或用付费开发者账号（$99/年，1 年一签、不限数量）

## 与安卓版的差异（iOS 系统限制）

| 项目 | 安卓版 | iOS 版 |
|---|---|---|
| 号位隔离 | 每号位独立进程 | 每号位独立 WKWebsiteDataStore；iOS 17+ 系统持久隔离，iOS 14–16 由 App 内建「Cookie + localStorage 持久化补丁」在重启后自动还原各号位登录 |
| 后台保活 | 前台服务，稳定 | 静音音频保活，尽力而为；系统仍可能在极端内存压力下挂起 |
| 挂机建议 | — | 长时间挂机开启「保持屏幕常亮」+「后台保活」，并在系统设置里允许后台 App 刷新 |
| HTTP 明文 | 默认允许 | 已在 Info.plist 放行（NSAllowsArbitraryLoads） |

## 产物对照

| Target | 应用名 | 包名 | 号位数 |
|---|---|---|---|
| Jianghu2 | 江湖行双开 | com.jianghuxing.erkai2 | 2 |
| Jianghu3 | 江湖行三开 | com.jianghuxing.sankai | 3 |
| Jianghu4 | 江湖行四开 | com.jianghuxing.sikai | 4 |
| Jianghu5 | 江湖行五开 | com.jianghuxing.wukai | 5 |
| Jianghu6 | 江湖行六开 | com.jianghuxing.liukai | 6 |

## 常见问题

- **Actions 构建报错**：打开报错日志，把编译错误复制出来，修正 `Sources/` 下对应文件后重新推送即可
- **Sideloadly 安装失败**：确认手机已解锁并在同一 WiFi/数据线连接；登录 Apple ID 时建议使用 App 专用密码（appleid.apple.com 生成）
- **手机上提示不受信任的开发者**：设置 → 通用 → VPN与设备管理 → 信任你的 Apple ID
- **7 天到期打不开**：连电脑用 Sideloadly 重新签一次即可（数据会重置）
