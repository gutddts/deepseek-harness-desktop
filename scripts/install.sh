#!/bin/bash
#
# install.sh — One-command installer for the DeepSeek Harness desktop app (macOS).
#
# What it does:
#   1. Checks the platform is macOS.
#   2. Ensures Xcode Command Line Tools (swiftc) are present.
#   3. Ensures Node.js is present (installs via Homebrew if available).
#   4. Ensures the `dsh` service is installed (npm install -g @deepseek-ai/dsh).
#   5. Builds the app locally (no Gatekeeper warning, because it is built on your Mac).
#   6. Installs it to ~/Applications and opens it.
#
# Usage:  ./scripts/install.sh
#
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
APP_NAME="DeepSeek Harness.app"
DEST="$HOME/Applications/$APP_NAME"

say()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!>\033[0m %s\n' "$*"; }

# --- 1. Platform check -------------------------------------------------------
if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "本应用目前仅支持 macOS。你当前系统: $(uname -s)" >&2
  exit 1
fi

# --- 2. Xcode Command Line Tools (swiftc) -----------------------------------
if ! command -v swiftc >/dev/null 2>&1; then
  say "需要 Xcode 命令行工具（用于本地构建）"
  xcode-select --install 2>/dev/null || true
  echo "已弹出安装提示。请在弹出的窗口中点击「安装」，完成后重新运行本脚本。"
  exit 1
fi

# --- 3. Node.js --------------------------------------------------------------
if ! command -v node >/dev/null 2>&1; then
  say "未检测到 Node.js，正在尝试安装…"
  if command -v brew >/dev/null 2>&1; then
    brew install node
  else
    echo "未检测到 Homebrew。请先安装 Node.js："
    echo "  方式一：安装 Homebrew 后运行 brew install node"
    echo "  方式二：从 https://nodejs.org 下载 LTS 版安装"
    echo "装好后重新运行本脚本。"
    exit 1
  fi
fi

# --- 4. dsh service ----------------------------------------------------------
if ! command -v dsh >/dev/null 2>&1; then
  say "未检测到 dsh（DeepSeek Harness 服务），正在安装 @deepseek-ai/dsh …"
  npm install -g @deepseek-ai/dsh
  # dsh depends on native modules (node-pty, koffi, …) whose install scripts
  # newer npm blocks by default. Retry once allowing those scripts if needed.
  if ! command -v dsh >/dev/null 2>&1 || ! dsh --version >/dev/null 2>&1; then
    warn "首次安装未完全生效，重试并允许必要的安装脚本…"
    npm install -g --allow-scripts=@deepseek-ai/dsh-subprocess-local,koffi,node-pty,@google/genai,protobufjs @deepseek-ai/dsh
  fi
else
  say "检测到 dsh 已安装"
fi

# --- 5. Build ----------------------------------------------------------------
say "本地构建应用（约 1 分钟）"
ARCH="universal"
if [[ "$(uname -m)" == "arm64" ]]; then
  # Building both slices is nice, but on a user's Mac building only their own
  # arch is faster. Keep universal by default; override with ARCH env var.
  :
fi
"$SCRIPT_DIR/build.sh" --arch "${ARCH:-universal}" --out "$ROOT_DIR/build"

# --- 6. Install & launch -----------------------------------------------------
say "安装到 $DEST"
mkdir -p "$HOME/Applications"
rm -rf "$DEST"
ditto "$ROOT_DIR/build/$APP_NAME" "$DEST"

say "安装完成，正在启动…"
open "$DEST"

echo
echo "✅ DeepSeek Harness 已安装到 ~/Applications"
echo "   首次使用：在应用内 Settings → Models 填入你的 DeepSeek API Key，"
echo "   并在 Choose workspace 选择工作目录。"
