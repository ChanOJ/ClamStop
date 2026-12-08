# AI agents and model runners on macOS (research of 2026-12-08)

Which AI tools Sleep Steward should know, and how: (A) a hook the tool runs on task events, like
the agents already supported (`AgentHookTarget.all`), or (B) a watched app (`KnownApps` with `ai`,
`Sources/SleepSteward/WatchedAppsView.swift`). Read from official docs, installer scripts, source
and the Homebrew cask API; no real payload was seen. Check again before implementing a hook.

## Hooks worth adding (A)

| Tool | Command / app | Hook file and events |
|---|---|---|
| Factory Droid | `droid` (`~/.local/bin`) | `~/.factory/settings.json` `hooks`, Claude Code format (SessionStart, UserPromptSubmit, Stop, SessionEnd); JSON on stdin |
| Qwen Code | `qwen` (npm, brew) | `~/.qwen/settings.json` `hooks` (Gemini CLI lineage): UserPromptSubmit, Stop, SessionStart, SessionEnd |
| Auggie (Augment) | `auggie` (npm) | `~/.augment/settings.json` `hooks`: SessionStart, SessionEnd, Stop, PromptSubmit; shared with Augment's IDE extensions |
| Devin CLI | `devin` (cask `devin-cli`) | `~/.config/devin/config.json` `hooks`; also reads `~/.claude/settings.json` by default |
| Junie CLI | probably `junie` (not checked) | `~/.junie/config.json` `hooks`; Stop does not fire on chat tasks |
| Kimi Code CLI | `kimi` | `~/.kimi-code/config.toml` `[[hooks]]`: TurnStarted, Stop, SessionStart, SessionEnd, SessionHeartbeat |
| goose | `Goose.app`, `goose` | plugin `~/.agents/plugins/<name>/hooks/hooks.json`; unknown whether the desktop app runs it |

Droid, Qwen Code and Auggie are close to the Claude Code format: the cheapest first.

Continue CLI (`cn`) and Devin CLI run the hooks of `~/.claude/settings.json`: Sleep Steward's Claude
Code hook fires from them with no Claude Code process above it (to check: process anchor,
`ProcessTable.agentKind`, and `hookReply`).

## Watched apps (B), added in 2.0.0

Commands (in `/opt/homebrew/bin`, `/usr/local/bin`, `~/.local/bin`, or their own folder):
`opencode` (`~/.opencode/bin`), `amp` (`~/.amp/bin`), `cline`, `crush`, `droid`, `qwen`, `auggie`,
`devin`, `mlx_lm.server`, `osaurus`. Apps: OpenCode, Amp, Goose, Devin (formerly Windsurf), Osaurus,
Msty Studio (`MstyStudio.app`, 1.x `Msty.app`), AnythingLLM. Already there: Aider, Ollama, LM
Studio, Jan, llama.cpp.

OpenCode and Amp have JavaScript plugins only (no shell hook); Cline moved to SDK plugins; Crush
has only `PreToolUse`. A coding agent waits on the network most of the time: watched by its CPU
use, it often looks idle. Model runners work on the GPU (`watched-apps-gpu.md`).

## Left out

Warp, Zed, Trae, Qoder (general apps: their CPU use is not agent work); Roo Code and Kilo Code
(extensions inside an editor); Open WebUI (a front end: the work runs in Ollama or llama.cpp);
GPT4All (no release since early 2025); Cherry Studio (mostly a cloud client). npm global commands
land where the person's Node puts them (nvm, fnm): not searched.
