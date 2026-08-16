# DeepSeek Harness Desktop

把 [DeepSeek Harness](https://github.com/deepseek-ai/deepseek-harness)（`dsh`）封装成 macOS 原生桌面应用。一个原生 Swift + WebKit 窗口，自动拉起本地 `dsh` 服务、退出时自动清理，双击即用。

![macOS](https://img.shields.io/badge/platform-macOS_13+-000000?logo=apple&logoColor=white)

> 说明：`dsh` 是 DeepSeek 官方的 agent harness（Everything is a Plugin）。本应用只是它的桌面外壳，核心服务来自上游 `@deepseek-ai/dsh`。桌面体验 = 原生窗口内的 Web UI（默认 `http://127.0.0.1:3080`）。

## 界面预览

![DeepSeek Harness 主界面](docs/dsh-ui.png)

> 截图环境已安装 dsh-web-ui 插件全家桶（任务看板 / Git 图谱 / 皮肤中心 / 梁神模式 / 鲸鱼娘宠物 / SSH / 实时吞吐等），详见下文。

## 功能

- 🖥️ **原生 macOS 应用**：Swift + WKWebView，有 Dock 图标、菜单栏（⌘Q / ⌘R / 编辑菜单）
- ⚡ **自动管理服务**：启动时若 `dsh` 未运行则自动拉起；已在运行则直接复用；退出时清理子进程
- 🔍 **自动寻找 `dsh`**：从 `PATH` 搜索，兼容 **Intel 与 Apple Silicon**，可用 `DSH_BIN` 环境变量指定路径
- 🗃️ **服务日志**：`~/Library/Logs/deepseek-harness/dsh.log`

## 系统要求

| 依赖 | 说明 |
|---|---|
| macOS | 13.0+（Intel 或 Apple Silicon） |
| Node.js | ≥ 20（运行 `dsh` 需要，构建不需要） |
| Xcode 命令行工具 | 本地构建需要（`swiftc`）；直接下载 Release 则不需要 |
| DeepSeek API Key | 首次使用时在应用内填写 |

## 安装

### 方式 A：一键安装脚本（推荐）

本地构建，无 Gatekeeper 拦截：

```bash
git clone https://github.com/gutddts/deepseek-harness-desktop.git
cd deepseek-harness-desktop
./scripts/install.sh
```

脚本会自动检查/安装 Node.js 与 `dsh`，构建并安装到 `~/Applications`，最后自动打开。

### 方式 B：下载 Release 预构建包

从 [Releases](https://github.com/gutddts/deepseek-harness-desktop/releases) 下载 `DeepSeek-Harness-macOS-*.dmg`。

> ⚠️ 未做 Apple 公证的 App，首次打开需绕过 Gatekeeper：
> 右键（或按住 Control 点击）App 图标 → 选择「打开」→ 在弹窗中再点「打开」。
> 或运行一次：`sudo xattr -dr com.apple.quarantine "/Applications/DeepSeek Harness.app"`

## 首次配置

1. 打开应用，进入 **Settings → Models**
2. 填入你的 **DeepSeek API Key**（或添加自定义 OpenAI 兼容端点）
3. 在 **Choose workspace** 中选择要操作的工作目录
4. 开始对话，让 agent 读写代码、运行命令

## 手动运行（不用应用也行）

```bash
npm install -g @deepseek-ai/dsh   # 安装 dsh
dsh web                            # 启动，浏览器打开 http://127.0.0.1:3080
```

## 从源码构建

```bash
./scripts/build.sh --arch universal --out ./build
open ./build/"DeepSeek Harness.app"
```

## 卸载

```bash
rm -rf ~/Applications/"DeepSeek Harness.app" ~/Library/Logs/deepseek-harness
npm uninstall -g @deepseek-ai/dsh   # 可选，若不再需要 dsh
```

## 常见问题

**Q：打开后提示"未找到 dsh"**
按提示安装：`npm install -g @deepseek-ai/dsh`，重开应用即可。若 `dsh` 装在非标准路径，用 `DSH_BIN=/path/to/dsh` 环境变量启动应用。

**Q：首次打开提示"无法打开，因为无法验证开发者"**
见上方安装方式 B 的 Gatekeeper 说明（右键→打开，或 `xattr` 命令）。

**Q：端口 3080 被占用？**
先关掉占用 3080 的进程再启动应用。`lsof -iTCP:3080 -sTCP:LISTEN` 可查看占用者。

**Q：Intel Mac 能用吗？**
能。Release 包和本地构建均为 universal（arm64 + x86_64）双架构。

## 项目结构

```
app/
  src/main.swift      # 原生外壳：WKWebView + dsh 服务生命周期管理
  Info.plist
  icon/               # 图标生成脚本（AppKit 离屏绘制）
scripts/
  install.sh          # 一键安装
  build.sh            # 通用构建（--arch/--out）
.github/workflows/    # tag 触发：构建 universal .app → DMG → Release
```

## 致谢 / 依赖

- [deepseek-ai/deepseek-harness](https://github.com/deepseek-ai/deepseek-harness)（MIT）—— 上游 agent harness

## License

[MIT](LICENSE)
