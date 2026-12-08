# ClipStack — macOS Clipboard Manager & Clipboard History

[![macOS 13+](https://img.shields.io/badge/macOS-13%2B-111111?logo=apple)](https://github.com/clx828/ClipStack/releases/latest)
[![Swift](https://img.shields.io/badge/Swift-AppKit-orange?logo=swift)](https://github.com/clx828/ClipStack)

**ClipStack 是一款轻量原生 macOS 剪贴板管理器（clipboard manager）**，帮助你搜索和重用剪贴板历史记录。它常驻菜单栏，支持文本、链接、图片和文件引用，提供分类筛选、置顶、图片预览，以及类似 Windows Win+V 的快捷面板。应用使用 Swift 与 AppKit 构建，不捆绑 Electron、浏览器内核或第三方运行时。

**ClipStack is a lightweight native macOS clipboard history app** for finding and reusing copied text, links, images, and file references. Built with Swift and AppKit, it avoids bundled browser runtimes and keeps the download small.

## 屏幕截图 · Screenshot

![ClipStack for macOS showing searchable clipboard history, category filters, image previews, and pin controls](docs/images/clipstack-main.png)

## 轻量化与资源占用 · Lightweight footprint

- **安装包：约 688 KiB**（v1.3.5 DMG，704,837 bytes）；解压后的 **ClipStack.app：约 608 KiB**。不同版本体积可能略有变化。
- **原生低开销**：Swift + AppKit 菜单栏应用，不捆绑 Electron 或网页运行时。
- **闲置 CPU 采样：0.0%**：用户提供的“活动监视器”截图中，ClipStack 显示 0.0% CPU、3 个线程。这是单次空闲时刻的读数，不代表所有使用场景；CPU 会随剪贴板活动变化。

> 该截图未显示内存列，因此这里不宣称固定的 RAM 数值。要比较实际内存占用，请在“活动监视器 → 内存”中查看同一时段的数据。

## 功能特性 · Features

- **剪贴板历史与即时搜索**：复制内容后自动记录；按文本、图片、链接或文件分类筛选。图片文件只归入“图片”，不会重复出现在“文件”。
- **图片和文件支持**：图片及图片文件显示在“图片”分类；其他复制的文件引用显示在“文件”分类并保留原始 URL；PDF、Word、Excel、TXT、Markdown 等文件显示 macOS 原生类型图标。
- **置顶常用项目**：点击记录右侧图钉即可置顶；置顶项固定显示在列表顶部，不会被清空或容量淘汰。
- **快捷粘贴**：按 `⌥V` 打开面板，选择记录后写回剪贴板并尝试发送 `⌘V`。
- **本地持久化**：记录保存在 `~/Library/Application Support/ClipStack/`，重启后仍可使用。
- **轻量原生应用**：Swift + AppKit 实现，无第三方运行时依赖。

## 下载与安装 · Download & Install

下载最新 [ClipStack DMG 安装包](https://github.com/clx828/ClipStack/releases/latest)，打开磁盘映像，再将 **ClipStack.app** 拖到 **Applications** 文件夹。需要 **macOS 13 或更高版本**。

自动粘贴需要 macOS **辅助功能**授权。首次使用时按系统提示，在“系统设置 → 隐私与安全性 → 辅助功能”允许 ClipStack；未授权时内容仍会复制到系统剪贴板，可手动按 `⌘V`。

## 使用方法 · Usage

| 操作 | 快捷键 / 方法 |
| --- | --- |
| 打开或关闭剪贴板面板 | `⌥V` 或点击菜单栏图标 |
| 搜索剪贴板历史 | 打开面板后直接输入，或按 `⌘F` |
| 粘贴一条记录 | 点击记录，或用 `↑` / `↓` 选择后按 `⏎` |
| 置顶或取消置顶 | 点击记录右侧图钉，或右键记录选择置顶操作 |
| 删除记录 | 右键记录，或选中后按 `⌘⌫` |
| 清空未置顶历史 | 点击面板左下角“清空未置顶” |

## 从源码构建 · Build from Source

需要 macOS 13+ 与 Xcode Command Line Tools：

```bash
./build.sh
open build/ClipStack.app
```

项目没有 Xcode 工程或第三方包管理依赖；构建脚本使用 `swiftc` 编译 `Sources/*.swift`。

## 隐私说明 · Privacy

剪贴板数据仅保存在本机应用支持目录中，不会上传到云端。历史使用本地 JSON 与图片文件保存；虽然密码管理器标记为隐藏的内容不会被记录，但普通复制的敏感文本仍可能进入历史。不要在共享设备上保留不应保存的内容；可从面板清除未置顶记录。

## 项目结构

- `Sources/` — 剪贴板监听、存储、持久化与 AppKit 面板
- `Resources/` — 应用图标等资源
- `Scripts/` — 图标生成脚本
- `build.sh` — 本地构建脚本

**关键词 · Keywords:** macOS clipboard manager, clipboard history, clipboard app for Mac, pasteboard manager, menu bar clipboard, 剪贴板管理器, 剪贴板历史, macOS 剪贴板工具
