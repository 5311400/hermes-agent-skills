---
name: js-rendered-page-reader
description: "用 Playwright 读取 JS 渲染的网页内容（豆包、DeepSeek 分享等 SPA 页面），跨平台支持 Linux/macOS/WSL/Android"
version: 1.1.0
author: hermes
license: MIT
platforms: [linux, macos, windows, android]
metadata:
  hermes:
    tags: [playwright, webpage, scraper, js-rendered, browser]
    related_skills: []
---

# JS 渲染页面读取器

自动渲染 JavaScript SPA 页面并提取纯文本内容。支持豆包分享、DeepSeek 分享等任何需要 JS 渲染才能显示的页面。

## 工作原理

使用 Playwright（Chromium 无头浏览器）加载页面，等待全部 JS 渲染完成后，提取 `document.body.innerText`。

| 组件 | 说明 |
|------|------|
| Playwright | Node.js 浏览器自动化库 |
| Chromium | 开源浏览器内核 |
| xvfb (Android) | 虚拟显示器（仅 Android proot 环境需要） |

## 支持的平台

| 平台 | 支持 | 说明 |
|------|------|------|
| Linux (x86_64) | ✅ | 原生 Playwright + Chromium |
| macOS (arm64/x64) | ✅ | 原生 Playwright + Chromium |
| WSL | ✅ | 同 Linux |
| Android Termux | ✅ | 通过 proot 容器 + xvfb-run |

## 快速开始

### 前置要求

- **Node.js >= 18**
  - Linux/Mac: 从 https://nodejs.org 安装
  - Android (Termux): `pkg install nodejs`
  - 通过包管理器: `apt install nodejs` / `brew install node`

- **Git**（如需克隆仓库）

### 使用 fetch-rendered.sh（推荐）

```bash
# 克隆仓库
git clone https://github.com/5311400/hermes-agent-skills.git
cd hermes-agent-skills

# 首次使用会自动安装 Playwright + Chromium
./fetch-rendered.sh "https://www.doubao.com/thread/xxxx"
./fetch-rendered.sh "https://chat.deepseek.com/share/xxxx"
```

首次运行会自动：
1. 在工作目录创建 `.playwright-workspace/`
2. 安装 Playwright（npm install）
3. 下载 Chromium 无头浏览器（约 200MB）
4. 渲染页面并输出文本

后续运行直接读取缓存，秒开。

### 直接使用 Node.js

```bash
# 安装 playwright
npm install playwright
npx playwright install chromium-headless-shell

# 运行抓取脚本
node -e "
const { chromium } = require('playwright');
(async () => {
  const browser = await chromium.launch({ headless: true, args: ['--no-sandbox'] });
  const page = await browser.newPage();
  await page.goto(process.argv[1], { waitUntil: 'networkidle', timeout: 45000 });
  await page.waitForTimeout(3000);
  console.log(await page.evaluate(() => document.body.innerText));
  await browser.close();
})().catch(e => { console.error(e.message); process.exit(1); });
" "https://example.com"
```

## 环境适配说明

### Android (Termux + proot)

Android 上 Chromium 无法在 Termux 原生环境运行，需要跳转到 proot 容器：

1. **安装 proot-distro**:
   ```bash
   pkg install proot-distro
   proot-distro install ubuntu-noble-aarch64-pd-v4.18.0
   ```

2. **安装容器依赖**:
   ```bash
   proot-distro login ubuntu-noble -- bash
   apt update && apt install -y nodejs xvfb
   ```

3. **Playwright + Chromium 会自动安装**。首次运行 `fetch-rendered.sh` 时，脚本会自动检测 Android 环境并走容器路径。

### Linux (桌面)

```bash
# Debian/Ubuntu
sudo apt install nodejs npm chromium-browser
npm install playwright
npx playwright install chromium-headless-shell
```

### macOS

```bash
brew install node
npm install playwright
npx playwright install chromium-headless-shell
```

### WSL (Windows)

```bash
# 同 Linux 步骤，需先安装 WSL 发行版
sudo apt update && sudo apt install nodejs npm
npm install playwright
npx playwright install chromium-headless-shell
```

## 注意事项

- Chromium 首次下载约 150-200MB，需要网络连接
- Android 上需要先装好 proot-distro 容器和 xvfb
- 超时默认 45s + 3s 懒加载等待，网慢可以改
- 国内网络环境下 Playwright 下载可能慢，可用 npm 镜像

## 常见问题

**Q: 下载 Chromium 太慢 / 失败？**
A: 设置镜像：
```bash
# 使用淘宝 NPM 镜像
npm config set registry https://registry.npmmirror.com
# Playwright 下载镜像
PLAYWRIGHT_DOWNLOAD_HOST=https://npmmirror.com/mirrors/playwright npx playwright install chromium-headless-shell
```

**Q: Android 上提示 "xvfb: not found"?**
A: 需要进 proot 容器安装：`apt install xvfb`

**Q: 页面内容是空白？**
A: 可能是页面需要登录（如微信文章、知乎等）。`fetch-rendered.sh` 仅读取公开页面。
