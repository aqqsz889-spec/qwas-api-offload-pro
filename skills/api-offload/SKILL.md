---
name: api-offload
description: Offload heavy generation work to the Claude API (billed to your Console/API account instead of your subscription) via the official ant CLI, auto-picking Haiku/Sonnet/Opus/Fable by task difficulty. Works in Claude Code desktop/CLI, claude.ai chat and mobile. Use when the user says "use the API", "用API跑", "走API", or a task is large.
---

# api-offload

The conversation itself runs on whatever account the user is signed in with. This skill keeps that part small:
understand the request, judge difficulty, pick a model, check the result. The token-heavy generation goes through
`apirun.sh` → official `ant` CLI → Claude API, billed to the user's Claude Console (API) organization.

Always reply to the user in their language. All user-facing wording below is a guide, not a script.

## When to use / not use
- Use: the user says "use the API", "用 API 跑", "走 API", "don't use my quota"; or the job is large (batch over many files,
  long documents, a whole problem set, big-file summaries).
- Don't use: quick questions or back-and-forth discussion, or when the user says "not via API this time".

## First-time guide
The first time this skill is used in a conversation, or whenever the user asks how to use it or pastes the setup
prompt from the README, do the setup yourself and explain each step briefly in the user's language:

1. What it does: the heavy part of a task goes to the Claude API and is billed to the user's Claude Console
   organization. This conversation only plans and checks, so it uses little of their subscription quota. Every run
   reports the model used and the tokens it took.
2. Set up (Step 0 below): copy the script, run doctor, install ant if missing, and tell the user in one line what you
   found. In chat and the mobile app this repeats in every new conversation; on their own computer it happens once.
3. Sign in (see "Logging in" below): tell them what will happen before it happens. Locally a browser opens and they
   click Authorize. In chat or on a phone they get a link, authorize, and send back the one-time code, quickly,
   because the waiting login can expire. Never ask for an API key.
4. Self-test: run the selftest and show the result.
5. Teach usage, with examples they can copy:
   - "Use the API to explain this problem", with a photo or file attached.
   - "Use the API for every file in this folder": one sample runs first, the rest after they confirm.
   - "Use the API with Opus" to choose the model; otherwise the model is picked by difficulty and named before running.
   - "Don't use the API this time" keeps the work in the conversation.
   - "Sign out of the API" revokes the login.
6. Tell them what results look like: files (sent to them in chat, or saved in a job folder locally), a short summary,
   and token totals per model. The Hardest level always asks first.

Then ask whether to start their first task.

## Step 0 — Set up (once per machine; once per conversation in cloud sandboxes)
1. Copy the bundled script to a writable place and strip Windows line endings
   (the script is `scripts/apirun.sh` next to this SKILL.md):
   ```
   mkdir -p ~/.api-offload && sed 's/\r$//' "<skill dir>/scripts/apirun.sh" > ~/.api-offload/apirun.sh
   ```
   Below, `apirun` means `bash ~/.api-offload/apirun.sh`.
2. Run `apirun doctor`. It prints `PLATFORM`, `ANT`, `AUTH`, `NET`, `PYTHON`, `LOGIN_MODE`, and `SURFACE_HINT=cloud` in cloud sandboxes.
3. `ANT=missing` → `apirun install` (downloads the official release for this OS, verifies its SHA-256, installs to `~/.local/bin`, no sudo).
4. `NET=fail` → stop and explain: this environment can't reach `api.anthropic.com` (in claude.ai, network access is set in
   settings or by an org admin; on a PC, usually a proxy — for WSL, suggest `networkingMode=mirrored` in `%USERPROFILE%\.wslconfig`
   then `wsl --shutdown`).
5. `AUTH=none` → log in (next section). Then `apirun selftest` must print `SELFTEST OK` (one tiny Haiku call).

### Platform notes
- Windows: needs a bash (Git for Windows' Git Bash, which Claude Code uses when installed). If only PowerShell exists,
  run everything through WSL instead: `wsl -- bash ~/.api-offload/apirun.sh ...` (copy the script inside WSL first).
- If a command reports `Permission denied` or `$'\r'`, redo step 1.

## Logging in (OAuth to the Claude Console — never ask for an API key)
Pick by `LOGIN_MODE` from doctor:

**browser** (local Windows/macOS/Linux desktop): run `apirun login` with a long timeout (up to 10 min). A browser opens on the
user's machine; tell them to sign in to the Claude Console, choose the organization to bill, and click Authorize.
The command finishes by itself and prints `LOGIN OK`.

**code** (claude.ai chat, mobile app, cloud sessions, WSL, headless Linux):
1. `apirun login-start` → prints `AUTHORIZE_URL=...`. Send the user that URL as a clickable link and ask them to:
   open it (works on a phone too) → sign in to the Claude Console → choose the organization → Authorize →
   copy the code shown on the page → send it back here. Say the code is single-use and expires in about 15 minutes.
2. When the code arrives: `apirun login-finish <CODE>` → `LOGIN OK`.
3. Exit 7 (`ERR_LOGIN_EXPIRED`, the waiting login process was stopped) or exit 2 (wrong/expired code) →
   run `login-start` again and give the new URL. Don't reuse old codes.

Rules:
- Never ask the user to paste an API key, password or token in chat. If they paste an API key anyway, don't use it:
  tell them it is now in the chat history and they should revoke it in the Console, then use the OAuth flow.
- If `ANTHROPIC_API_KEY` is already set in the environment by the user's own configuration, ant uses it; that's fine.
- In cloud sandboxes, when the user is done, offer `apirun logout` (revokes the token). Credentials never leave the sandbox,
  and a new conversation starts clean, so Step 0 and login repeat there.

## Step 1 — Judge difficulty, choose the model yourself
Before offloading, rate each task (each file, for batches). Use the user's model if they named one.

| Level | Typical tasks | Model | `-t` |
|---|---|---|---|
| Easy | format conversion, translation, extraction, OCR clean-up, short summaries, tagging/classifying many items | `claude-haiku-5-5` | 2048 |
| Medium | standard problem walkthroughs, note organizing, ordinary code / HDL modules, normal long-form writing, document summaries | `claude-sonnet-5-5` | 8192 |
| Hard | multi-step derivations and proofs, complex circuit/device/physics analysis, hard problems, system design, subtle bugs, anything that must be exactly right | `claude-opus-5-5` | 16000 |
| Hardest | an Opus attempt still clearly wrong, or the user explicitly asks for the strongest model | `claude-fable-5-2` | 16000 |

How to judge:
- Rate by depth of reasoning, not length. Long-but-mechanical = Easy; short-but-multi-step = Hard.
- If a wrong answer is costly (exam answers, numbers, code that will ship), go one level up.
- Unsure → Medium. Hardest is the most expensive: ask the user before using it.
- Model IDs are current as of Dec 2026. If one is rejected as unknown, run `~/.local/bin/ant models list` and use the
  closest current model of that tier.

Before running, tell the user in one line: the level(s), model(s), and how much work — e.g.
"20 problems: 12 Medium → Sonnet, 8 Hard → Opus."

## Step 2 — Prepare input and call
1. Make a job folder:
   - Local (Claude Code desktop/CLI): `api_jobs/<job-name>/` inside the current project.
   - Cloud sandbox: a job folder in the working directory; final results go to the outputs folder for sending.
2. Write the task into `prompt.md`: what to do, output format, output language (default: the user's language).
   Put a role or standards into `system.md` if useful.
3. Attach source files with `-f` (repeatable): images (png/jpg/webp/gif), PDF, or text/code (anything else is sent as text).
   For photos of problems or notes, attach the image itself; don't transcribe it first.
   In chat, files the user uploaded are on disk — attach them directly.
4. Call:
   ```
   apirun run -i prompt.md -o result.md -m <model> -t <max_tokens> [-s system.md] [-f file]... -j <job-name>
   ```
5. Batches: one `result_<name>.md` per input. Run ONE first and show the user; continue after they confirm.

## Step 3 — Check, escalate if needed
- Exit 5 = output truncated (result still written): double `-t` and rerun that item.
- Spot-check: re-verify computable numbers; compile or run code when possible.
- Clearly inadequate (wrong derivation, off-topic, broken code): rerun that item ONE level up and tell the user why.
  Escalate at most once; if still bad, stop and explain.
- Remember escalations within the session: start similar items one level higher.

## Step 4 — Deliver
- Don't paste whole results into the conversation — that spends the subscription quota this skill is meant to save.
- Local: say where the result files are, with a one- or two-line summary and any problems found.
- Cloud chat / mobile: send the result files to the user with the file-sending tool (combine a batch into one file when
  that's easier to read on a phone), plus the short summary.
- Finish with `apirun usage` and report calls and tokens per model.

## Exit codes (don't loop on retries)
| Code | Meaning | Do |
|---|---|---|
| 2 | not logged in / expired | log in again (see above) |
| 3 | credit balance too low | user tops up at platform.claude.com → Billing. Never silently finish on the subscription instead |
| 4 | network | explain (Step 0.4); retry at most once |
| 5 | truncated | raise `-t`, rerun |
| 6 | bad arguments | check paths, quotes, file types |
| 7 | login session expired | `login-start` again |
| 8 | ant missing | `apirun install` |
| 1 | other | show the raw error; don't guess |
Rate limits / overload are retried automatically (3 times).

## Principles
- Don't put passwords, keys or other secrets into prompts.
- Never overwrite the user's own files; results live in job folders.
- `APIRUN_ANT_FLAGS` passes extra ant flags (e.g. `--profile work`); `APIRUN_ANT_VERSION` pins the ant version.
