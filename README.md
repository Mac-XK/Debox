<p align="center">
  <img src="docs/screenshots/icon.png" width="128" alt="Debox">
</p>

<h1 align="center">Debox</h1>

<p align="center">
  Cydia / Sileo 源客户端 for iOS —— 导入源、浏览插件、下载 .deb、管理缓存、分享
</p>

<p align="center">
  <a href="https://t.me/gyddpu">📢 Telegram 频道</a>
</p>

## ✨ 功能

- **源管理**：导入 Cydia / Sileo 源，自动识别源名称与图标（`CydiaIcon.png`）；支持左滑删除、刷新全部、从剪贴板导入、导出源列表；点 `+` 时若剪贴板是源地址会自动预填
- **插件列表**：图标、名称、简介、版本、分类、**Rootless / Rootful** 标记；支持搜索、刷新、已下载标记
- **全局搜索**：跨所有源搜索；按源、分类 chips、架构（全部 / Rootless / Rootful）筛选
- **插件详情**：作者、维护者、架构、大小、依赖、描述；支持**历史版本**切换
- **下载**：保存到 `Documents/Debox/Downloads`（「文件」App 中可见），下载时校验 Size 与 SHA256；支持分享、删除、清空
- **索引解析**：`Packages` / `.gz` / `.bz2` / `.xz`，Deb822 字段解析，全量保留历史版本
- **适配**：iOS 16.0+，iPhone / iPad，深色模式，自定义 App 图标

## 📸 截图

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/sources.png" width="240" alt="源"></td>
    <td align="center"><img src="docs/screenshots/search.png" width="240" alt="搜索"></td>
    <td align="center"><img src="docs/screenshots/detail.png" width="240" alt="历史版本"></td>
    <td align="center"><img src="docs/screenshots/downloads.png" width="240" alt="下载"></td>
  </tr>
  <tr>
    <td align="center">源</td>
    <td align="center">搜索 &amp; 筛选</td>
    <td align="center">历史版本</td>
    <td align="center">已下载</td>
  </tr>
</table>

## 📦 下载安装

前往 [Releases](https://github.com/Mac-XK/Debox/releases) 下载未签名的 IPA，使用 **TrollStore** 安装（最低 iOS 16.0）。

1. 将 IPA 传到手机（AirDrop / 文件 / 网盘等）
2. 在「文件」中点击 IPA → 分享到 **TrollStore**，或在 TrollStore 中点击 `+` 选择该 IPA

## 🔨 构建

需要 Xcode 27+，部署目标 iOS 16.0：

```sh
open Debox.xcodeproj
```

选择 `Debox` scheme 运行到模拟器或真机即可。

- 工程已通过 `OTHER_LDFLAGS` 链接 `-lbz2` `-llzma`，用于解压索引
- 使用自定义 `Info.plist`：开启 ATS 允许 HTTP 源、开启文件共享（「文件」App 可见 Documents）

## 📡 支持的源格式

| 布局 | 路径 |
| --- | --- |
| Flat Cydia 源 | `<repo>/Packages[.gz\|.bz2\|.xz]` |
| APT dists | `<repo>/dists/stable/<comp>/binary-<arch>/Packages…` |
| 版本化 dists | `<repo>/dists/ios/<version>/Release`（如 Bingner） |

## 🔗 相关链接

- Telegram 频道：<https://t.me/gyddpu>
