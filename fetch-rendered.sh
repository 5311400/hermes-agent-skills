#!/usr/bin/env bash
# =============================================================
# fetch-rendered.sh — 跨平台 JS 渲染页面读取器
# 自动安装依赖，支持 Linux / macOS / WSL / Android (Termux)
# 用法: ./fetch-rendered.sh <URL>
# =============================================================
set -euo pipefail

# ---- 配置 ----
SELF_DIR="$(cd "$(dirname "$0")" && pwd)"
WORKSPACE="${SELF_DIR}/.playwright-workspace"
FETCH_SCRIPT="${WORKSPACE}/fetch.mjs"
URL="${1:-}"

if [ -z "$URL" ]; then
  echo "用法: $0 <URL>" >&2
  echo "示例: $0 https://www.doubao.com/thread/xxx" >&2
  exit 1
fi

# ---- 检测环境 ----
IS_ANDROID=false
if [ -d "/data/data/com.termux" ]; then
  IS_ANDROID=true
fi

# ---- 1. 检测 Node.js ----
if ! command -v node &>/dev/null; then
  echo "❌ 需要 Node.js (>=18)" >&2
  echo "   Linux/Mac: https://nodejs.org" >&2
  echo "   Android:   pkg install nodejs" >&2
  exit 1
fi

NODE_VER=$(node -v | sed 's/v//' | cut -d. -f1)
if [ "$NODE_VER" -lt 18 ]; then
  echo "❌ Node.js 版本过低: $(node -v) (需要 >= 18)" >&2
  exit 1
fi

# ---- 2. 初始化工作区 ----
mkdir -p "$WORKSPACE"

# ---- 3. 检查/安装 Playwright ----
if [ ! -d "${WORKSPACE}/node_modules/playwright" ]; then
  echo "📦 正在安装 Playwright (首次运行自动安装)..."
  cd "$WORKSPACE"
  npm init -y >/dev/null 2>&1
  npm install playwright >/dev/null 2>&1
  echo "   ✓ Playwright 安装完成"
fi

# ---- 4. 检查/安装 Chromium ----
CHROMIUM_DIR="${WORKSPACE}/node_modules/.cache/ms-playwright"
if [ ! -d "$CHROMIUM_DIR" ] || [ -z "$(ls -A "$CHROMIUM_DIR" 2>/dev/null)" ]; then
  echo "🌐 正在下载 Chromium 浏览器..."
  cd "$WORKSPACE"
  npx playwright install chromium-headless-shell 2>&1 | tail -1 || true
  if [ ! -d "$CHROMIUM_DIR" ] || [ -z "$(ls -A "$CHROMIUM_DIR" 2>/dev/null)" ]; then
    echo "⚠️  Chromium 自动下载失败，尝试安装系统依赖..."
    if command -v apt-get &>/dev/null && [ "$IS_ANDROID" = false ]; then
      sudo apt-get install -y chromium-browser 2>/dev/null || true
    fi
  fi
fi

# ---- 5. 生成 fetch 脚本 ----
cat > "$FETCH_SCRIPT" << 'JSEOF'
import { chromium } from 'playwright';

async function main() {
  const url = process.argv[2];
  if (!url) {
    console.error('Usage: node fetch.mjs <url>');
    process.exit(1);
  }

  console.error(`🔍 正在读取: ${url}`);

  const browser = await chromium.launch({
    headless: true,
    args: [
      '--no-sandbox',
      '--disable-setuid-sandbox',
      '--disable-gpu',
      '--disable-dev-shm-usage'
    ]
  });

  const context = await browser.newContext({
    userAgent: 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36'
  });
  const page = await context.newPage();

  await page.goto(url, {
    waitUntil: 'networkidle',
    timeout: 45000
  });

  // 等待懒加载内容
  await page.waitForTimeout(3000);

  const text = await page.evaluate(() => document.body.innerText);
  console.log(text);
  await browser.close();
}

main().catch(e => {
  console.error('❌ Error: ' + e.message);
  process.exit(1);
});
JSEOF

# ---- 6. Android 特殊处理 ----
# 在 Termux+proot 环境下，Playwright 需要容器和 xvfb
if [ "$IS_ANDROID" = true ] && command -v proot-distro &>/dev/null; then
  CONTAINER_NAME="ubuntu-noble-aarch64-pd-v4.18.0"
  CONTAINER_ROOT="/data/data/com.termux/files/usr/var/lib/proot-distro/containers/${CONTAINER_NAME}/rootfs"

  if [ -d "$CONTAINER_ROOT" ]; then
    echo "📱 检测到 Android 环境，使用 proot 容器..."
    
    # 同步工作区到容器
    mkdir -p "${CONTAINER_ROOT}/root/.playwright-workspace"
    cp -r "$WORKSPACE"/* "${CONTAINER_ROOT}/root/.playwright-workspace/" 2>/dev/null || true
    
    # 检查容器内 Node.js 和 Playwright
    CONTAINER_CHECK=$(proot-distro login "$CONTAINER_NAME" -- bash -c \
      "node -v 2>/dev/null && [ -d /root/.playwright-workspace/node_modules/playwright ] && echo 'READY' || echo 'NOT_READY'")
    
    if echo "$CONTAINER_CHECK" | grep -q "READY"; then
      exec proot-distro login "$CONTAINER_NAME" -- bash -c \
        "cd /root && NODE_PATH=/root/.playwright-workspace/node_modules \
         xvfb-run -a node /root/.playwright-workspace/fetch.mjs '${URL}'" 2>&1
    else
      echo "⚠️  容器环境不完整，正在安装依赖到容器..."
      proot-distro login "$CONTAINER_NAME" -- bash -c "
        apt-get update -qq && apt-get install -y -qq nodejs xvfb 2>/dev/null
        cd /root/.playwright-workspace && npm init -y >/dev/null 2>&1 && npm install playwright >/dev/null 2>&1
        npx playwright install chromium-headless-shell 2>&1 | tail -1
      "
      exec proot-distro login "$CONTAINER_NAME" -- bash -c \
        "cd /root && NODE_PATH=/root/.playwright-workspace/node_modules \
         xvfb-run -a node /root/.playwright-workspace/fetch.mjs '${URL}'" 2>&1
    fi
  fi
fi

# ---- 7. 桌面模式 ----
echo "💻 桌面模式: 直接运行 Playwright"
cd "$WORKSPACE"
exec node fetch.mjs "$URL"
