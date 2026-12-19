# qwas-api-offload-pro

[English](#english) | [中文](#中文)

## English

## Quick setup: copy, paste, done

After adding the plugin, start a new conversation and paste this prompt. Claude does the whole setup itself:

```text
Please set up the qwas-api-offload-pro plugin for me: run the api-offload skill's environment check, install the official ant CLI 2.21.0 if it is missing (verify its SHA-256), walk me through signing in to my Claude Console account, send one tiny Haiku test request to confirm it works, and then give me a short guide on how to use it. Never ask me for an API key.
```

> This is the **full version**, distributed through its own marketplace (not Anthropic's plugin directory). It
> installs the official `ant` CLI by itself (SHA-256 verified) and works in claude.ai chat and the mobile app too.
> A text-only edition for Anthropic's directory is at https://github.com/aqqsz889-spec/qwas-api-offload.

A Claude skill that hands heavy generation work to the **Claude API** (billed to your Claude Console / API
organization) through Anthropic's official [`ant` CLI](https://github.com/anthropics/anthropic-cli), and picks the
model by task difficulty:

| Level | Model |
|---|---|
| Easy (conversion, extraction, short summaries) | Haiku |
| Medium (standard explanations, ordinary code, notes) | Sonnet |
| Hard (multi-step derivations, complex analysis, subtle bugs) | Opus |
| Hardest (Opus still wrong, or explicitly requested; asks first) | Fable |

If a result is clearly inadequate it reruns once, one level up.

**Works on:** Claude Code desktop (Local) and CLI on Windows (Git Bash or WSL) / macOS / Linux, claude.ai chat
(web & desktop) and the mobile app (cloud sandbox), and Claude Code cloud sessions.

**Model team (v1.1)**
- Easy tasks (basic concepts, translation, extraction) run on Haiku alone. Medium and hard tasks use a small team:
  a strong model writes a terse plan (the only call that sees images), a cheap model writes the full text from it,
  a mid model reviews, and every number is recomputed in code. Fixes are applied once; nothing loops.
- Thinking depth is set per role (`-e low|medium|high`), the system prompt is cached, and cost is logged per role.
- Your words switch it: "save money", "quality first", "don't split", "use Opus", "cap API spend at $1 a day".
- Measured on one hard image problem: Opus alone $0.19; Opus → Haiku → Sonnet team $0.12, and the reviewer caught a
  physics error the writer had made.

**How it works**
- `scripts/apirun.sh` detects the platform, installs the matching official `ant` release (SHA-256 verified, no sudo),
  logs in with OAuth (browser on a local machine; link + one-time code in chat/mobile), sends the request
  (prompt from a file, images/PDFs/code attached), writes the reply to a file, and logs tokens and USD per role (optional daily cap `APIRUN_BUDGET_USD`).
- No API keys are ever pasted into chat.
- Results are written to files instead of the conversation, so only a small amount of the conversation's own quota is used.

**What this plugin runs, sends, and fetches (disclosure)**
- Runs only `skills/api-offload/scripts/apirun.sh` (readable bash), when the skill tells Claude to. No hooks, no MCP servers.
- Downloads the official `ant` release archive and its checksum file from `github.com/anthropics/anthropic-cli/releases`,
  verifies SHA-256, and installs it to `~/.local/bin` (no sudo). Version pinned by default, overridable with `APIRUN_ANT_VERSION`.
- Sends your prompt and any files you attach to `api.anthropic.com` (Claude Messages API) through `ant`, using your own login.
- Login uses Anthropic's OAuth at `platform.claude.com`; `ant` stores the credentials locally in `~/.config/anthropic/`.
  The plugin never asks for, reads, or sends API keys; `apirun.sh logout` revokes and deletes the login.
- `doctor` makes one unauthenticated request to `api.anthropic.com` to test connectivity.
- Writes results to job folders you choose and a local usage log at `~/.api-offload/usage.csv`. Nothing is sent anywhere else.

**Install**
- claude.ai / desktop app: **Customize > Plugins > Add > Add marketplace**, enter `aqqsz889-spec/qwas-api-offload-pro`, then install `qwas-api-offload-pro`.
- Claude Code: `/plugin marketplace add aqqsz889-spec/qwas-api-offload-pro` then `/plugin install qwas-api-offload-pro@qwas-api-offload-pro`,
  or copy `skills/api-offload/` into `~/.claude/skills/`.

**Use:** "Use the API: explain every problem in this folder" or just a large task. On first use it installs `ant`
and asks you to authorize.

**Notes**
- In claude.ai chat and the mobile app the sandbox is fresh for each new conversation, so install and login repeat there.
- The sandbox needs network access to `github.com` (install) and `api.anthropic.com`.
- Model IDs are current as of December 2026; the skill falls back to `ant models list` if one is retired.
- This is a community plugin, not an official Anthropic product, and it is not reviewed by Anthropic's plugin directory.

## 中文

## 一键部署：复制、粘贴、完成

添加插件后，新开一个对话，把下面这段话粘贴发送。Claude 会自己完成全部部署：

```text
请帮我部署 qwas-api-offload-pro 插件：运行 api-offload skill 的环境检查；如果没有 ant，就安装官方 ant 2.21.0 并核对 SHA-256；引导我登录 Claude Console 账户授权；用 Haiku 发一条很短的测试请求确认能用；最后给我一份简短的使用说明。全程不要让我在聊天里发 API Key。
```

> 这是**完整版**，通过作者自己的插件市场分发，不经过 Anthropic 官方插件目录。它会自动安装官方 `ant`（安装前核对 SHA-256），
> 在网页聊天和手机 App 里也能用。提交到官方目录的纯文字精简版在 https://github.com/aqqsz889-spec/qwas-api-offload 。

这个 Claude skill 会把耗 token 的生成工作，通过官方 `ant` 命令行工具交给 **Claude API** 完成，
费用记到你的 Claude Console（API）账户上，并且会先判断任务难度，再自动选模型：

| 难度 | 模型 |
|---|---|
| 简单（格式转换、提取信息、短总结） | Haiku |
| 中等（常规讲解、一般代码、整理笔记） | Sonnet |
| 困难（多步推导、复杂分析、隐蔽 bug） | Opus |
| 极难（Opus 仍出错，或明确要求最强；使用前先询问） | Fable |

结果明显不合格时，会自动升一档重跑一次。

**适用环境：** Windows（Git Bash 或 WSL）、macOS、Linux 上的 Claude Code 桌面端（Local）和终端；
claude.ai 网页版、桌面端聊天、手机 App（云端环境）；Claude Code 云端会话。

**模型团队（v1.1）**
- 简单任务（基础概念、翻译、提取）只用 Haiku。中等和困难任务交给一个小团队：强模型写精简方案（只有它看图片），便宜模型按方案扩写全文，中档模型审查，所有数字再用代码重算。发现问题只修一次，不会无限重试。
- 每个角色单独设置思考深度（`-e low|medium|high`），系统提示词走缓存，费用按角色记账。
- 可以直接说：“省钱”“质量优先”“不要拆分”“用 Opus”“每天 API 最多花 1 美元”。
- 实测一道带图的难题：Opus 单独完成 0.19 美元；Opus → Haiku → Sonnet 团队 0.12 美元，而且审查员抓出了执行官写错的一处物理概念。

**工作原理**
- `scripts/apirun.sh` 会自动识别系统，安装对应的官方 `ant`（先校验 SHA-256，不需要 sudo）。
- 登录走 OAuth：在本机会直接弹出浏览器授权；在聊天或手机上，会给你一个链接，你授权后把一次性代码发回来。
- 发送请求时，提示词从文件读取，可以附带图片、PDF、代码；回复写进文件，并记录 token 用量。
- 全程不需要在聊天里发 API Key。
- 结果写成文件、不贴回对话，所以对话本身只占用很少一点额度。

**本插件会运行、发送和下载什么（披露）**
- 只运行 `skills/api-offload/scripts/apirun.sh`（可直接阅读的 bash 脚本），而且只在 skill 让 Claude 运行时才运行。没有 hooks，也没有 MCP 服务器。
- 会从 `github.com/anthropics/anthropic-cli/releases` 下载官方 `ant` 压缩包和校验文件，核对 SHA-256 后装到 `~/.local/bin`（不需要 sudo）。默认固定版本，可以用 `APIRUN_ANT_VERSION` 改。
- 通过 `ant`、用你自己的登录，把提示词和你附上的文件发送到 `api.anthropic.com`（Claude Messages API）。
- 登录走 Anthropic 在 `platform.claude.com` 的 OAuth，登录信息由 `ant` 保存在本地的 `~/.config/anthropic/`。插件从不索要、读取或发送 API Key；运行 `apirun.sh logout` 会撤销并删除登录信息。
- `doctor` 会向 `api.anthropic.com` 发一个不带登录信息的请求，用来测试网络是否连通。
- 结果写到你指定的任务文件夹，用量记在本地的 `~/.api-offload/usage.csv`，不会发送到其他任何地方。

**安装**
- claude.ai 或桌面端：打开 **Customize > Plugins > Add > Add marketplace**，输入 `aqqsz889-spec/qwas-api-offload-pro`，再安装 `qwas-api-offload-pro`。
- Claude Code：运行 `/plugin marketplace add aqqsz889-spec/qwas-api-offload-pro`，再运行 `/plugin install qwas-api-offload-pro@qwas-api-offload-pro`；
  也可以直接把 `skills/api-offload/` 复制到 `~/.claude/skills/`。

**使用：** 说一句“用 API 跑：把这个文件夹里的题逐个讲解”，或者直接交给它一个大任务。
第一次使用时，它会先安装 `ant`，再请你授权登录。

**注意**
- 在网页聊天和手机 App 里，每个新对话都是全新的云端环境，所以要重新安装、重新登录一次。
- 云端环境需要能访问 `github.com`（安装时用）和 `api.anthropic.com`。
- 模型 ID 截至 2026 年 12 月有效；如果某个模型下线，skill 会用 `ant models list` 查找替代型号。
- 这是社区插件，不是 Anthropic 官方产品，也没有经过 Anthropic 官方插件目录的审核。
