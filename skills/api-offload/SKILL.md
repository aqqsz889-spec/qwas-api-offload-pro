---
name: api-offload
description: Offload heavy generation work to the Claude API (billed to your Console/API account instead of your subscription) via the official ant CLI, auto-picking Haiku/Sonnet/Opus/Fable by task difficulty. Works in Claude Code desktop/CLI, claude.ai chat and mobile. Use when the user says "use the API", "用API跑", "走API", or a task is large.
---

# api-offload

The conversation itself runs on whatever account the user is signed in with. This skill keeps that part small:
understand the request, judge difficulty, staff a small team of models (planner → executor → reviewer), check the result. The token-heavy generation goes through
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
   - "Save money" / "Quality first" switches how the team is staffed; "Don't split" runs one model only.
   - "Cap API spend at $1 a day" sets a daily budget.
   - "How much have I spent?" reports today's and per-job cost.
   - "Sign out of the API" revokes the login.
6. Tell them what results look like: files (sent to them in chat, or saved in a job folder locally), a short summary,
   and tokens and cost per role. Simple tasks use one cheap model; harder ones use a team: a strong model plans,
   a cheap model writes, a mid model reviews, and numbers are recomputed in code. The Hardest level always asks first.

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

## Step 1 — Triage: pick a team for each task
Before offloading, rate each task (each file, for batches). Rate by depth of reasoning, not length.
If a wrong answer is costly (exam answers, numbers, code that will ship), go one level up. Unsure → Medium.

| Level | Typical tasks | Team (planner → executor → reviewer) |
|---|---|---|
| Tiny | a one-line fact, a definition the user only needs named, yes/no | no API: answer directly in the conversation |
| Easy | basic concept explanations, formula meaning, translation, format conversion, extraction, OCR clean-up, short summaries, tagging | solo `claude-haiku-5-5`, no split |
| Medium | standard problem walkthroughs, note organizing, ordinary code / HDL modules, document summaries, normal writing | `claude-sonnet-5-5` → `claude-haiku-5-5` → `claude-haiku-5-5` |
| Hard | multi-step derivations, complex circuit/device/physics analysis, hard problems, system design, subtle bugs | `claude-opus-5-5` → `claude-haiku-5-5` → `claude-sonnet-5-5` |
| Hardest | Hard team failed, or the user asks for the strongest model (always ask first) | `claude-fable-5-2` → `claude-sonnet-5-5` → `claude-opus-5-5` |

Split rule: only split when the expected output is long (roughly over 1,000 tokens). Short Medium/Hard outputs run solo
on the planner's model, with the reviewer still checking. Easy never splits.

User overrides (they win over the table; remember them for the rest of the conversation):
- names a model ("use Opus") → that model runs solo for the whole task;
- "save money" / "省钱" → drop every role one tier (never below Haiku), Batch API for non-urgent batches;
- "quality first" / "质量优先" → executor = planner's model, reviewer one tier above the executor;
- "don't split" / "不要拆分" → solo on the planner's model;
- "no review" / "不用核查" → skip the reviewer call, keep the machine check;
- a spending cap ("每天最多 1 美元") → set `APIRUN_BUDGET_USD` for every call (the script then refuses with exit 9 once reached).

Before running, say in one line: level, team and expected cost order — e.g.
"Hard: Opus plans → Haiku writes → Sonnet reviews, about $0.08." For batches give counts per level and a total estimate.

## Step 2 — Run the team
Job folder: local → `api_jobs/<job>/` in the project; cloud → a job folder in the working directory.
Every call: `apirun run -i <prompt> -o <out> -m <model> -t <max> -e <effort> -s <system> -j <job> -r <role> [-f file]...`
(`-r` = solo | planner | executor | reviewer; it only labels the usage log).

Effort is the biggest cost lever: current models think before answering, and thinking tokens are billed as output.
`-e low` = almost no thinking. Use: planner `-e medium` (`-e high` for Hardest), executor `-e low`, reviewer `-e medium`,
Easy solo `-e low`. `-t` must cover thinking + answer: planner 6000, reviewer 2000, executor 8000–12000. The system file is sent with prompt
caching, so keep it identical across calls in a job and put all fixed instructions there.

1. **Planner** (`-r planner`, `-t 6000`, `-e medium`). The only call that sees images/PDFs (attach with `-f`). Ask for a terse
   plan: short one-line bullets, no full sentences, at most about 1,200 Chinese characters / 800 English words. Without
   this limit the planner writes a full explanation and the split saves nothing. Shape:
   - TASK: only the given values and the core claim of each part of the figure, one line each;
   - CHECK RESULT (when the task is checking something): one line per item, correct / problem + reason;
   - KEY POINTS: topic, method, why this method;
   - STEPS: numbered; each = law/formula + condition → substitution with units → result with units;
   - FINAL: every final answer, exact values;
   - PITFALLS: 2–4 likely mistakes;
   - CHECKS: limits/units/special values a reviewer should test.
   No prose, no formatting polish — that is the executor's job.
2. **Machine check of the plan** (free, by you): recompute every number in STEPS/FINAL with Python/SymPy (ngspice for
   circuits, a compiler/simulator for code or Verilog when available). A wrong number here → send the planner the
   discrepancy once; if still wrong, solve that step yourself and correct the plan.
3. **Executor** (`-r executor`, `-e low`, `-t` 8000–12000). Input: the checked plan (text only,
   never the images) + the user's formatting standard in the system file. Rule in the prompt: "Copy every number,
   formula and conclusion from the plan exactly; expand explanations, add structure; do not introduce new results."
4. **Reviewer** (`-r reviewer`, `-e medium`, `-t 2000`). Input: plan + draft. Ask for a numbered issue list only (wrong/changed numbers,
   missing steps, unit errors, contradictions, format violations), or exactly `PASS`. No rewriting.
5. Solo runs (Easy, short tasks): one call `-r solo`, then the machine check of any numbers, then a Haiku reviewer only if the
   answer contains derivations or numbers.

Figures: the API returns text only. Diagrams, circuit redraws and explanation images are made by you locally after the
text is final; give the executor the figure plan so the text refers to them correctly.

Batches: run ONE item end to end and show it first. For a set of similar items, have the planner write one shared method
template, then one short plan per item (or none for routine items). Non-urgent large batches: offer the Batch API at half
price (results take longer).

## Step 3 — When a check fails (each step at most once, then stop)
1. Reviewer issues → executor rewrites with the issue list attached ("change only what the list names"); then you verify
   each listed fix yourself by searching the new text, instead of paying for a second review.
2. Still failing → executor one tier up.
3. Still failing, or the issues are in the plan itself → planner one tier up redoes the plan.
4. Still failing → stop, show the user what is wrong and what was spent. Never loop.
Exit 5 (truncated) → raise `-t` and rerun that call only. If a planner truncates, first make its prompt terser. Remember escalations: start similar tasks one tier higher.

## Step 4 — Deliver
- Don't paste whole results into the conversation — that spends the subscription quota this skill is meant to save.
- Local: say where the result files are, with a one- or two-line summary and any problems found.
- Cloud chat / mobile: send the result files with the file-sending tool (combine a batch into one file when easier on a
  phone), plus the short summary.
- Finish with `apirun usage <job>` and report: team used, calls, tokens and USD per role, and what a single top-model
  run would have cost for comparison when useful. `apirun cost` shows today's total.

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
| 9 | daily budget reached | tell the user today's spend; continue only if they raise the cap |
| 1 | other | show the raw error; don't guess |
Rate limits / overload are retried automatically (3 times).

## Principles
- Don't put passwords, keys or other secrets into prompts.
- Never overwrite the user's own files; results live in job folders.
- `APIRUN_ANT_FLAGS` passes extra ant flags (e.g. `--profile work`); `APIRUN_ANT_VERSION` pins the ant version.
