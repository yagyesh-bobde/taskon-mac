# TaskOn

A macOS menu bar task app that pulls your todos from Slack via Claude Code.

It lives quietly in your menu bar, shows the current task you're working on next to a hammer icon, and lets you check things off without leaving the keyboard. Tasks come from Slack channels, get parsed by [Claude Code](https://claude.com/claude-code), and sync back when you complete them.

## Screenshots

| Today | Others |
|---|---|
| ![Today tab](screenshots/today.png) | ![Others tab](screenshots/others.png) |

The menu bar title shows the task you're currently working on (the green play button toggles "working" state). Click the icon — or hit `⌘⇧T` from anywhere — to open the popover.

## How it works

```
┌──────────────┐   refresh.sh    ┌──────────────┐    writes    ┌──────────────────────┐
│  Slack       │ ──────────────▶ │  Claude Code │ ───────────▶ │ ~/.claude/taskbar/   │
│  channels    │                 │  (CLI agent) │              │   tasks.json         │
└──────────────┘                 └──────────────┘              └──────────┬───────────┘
                                                                          │ reads
                                                                          ▼
                                                                ┌────────────────────┐
                                                                │  TaskBar (Swift)   │
                                                                │  menu bar app      │
                                                                └────────────────────┘
```

- **Refresh**: `refresh.sh` invokes `claude` with `refresh-prompt.txt`, which tells the agent to read configured Slack channels, extract today's tasks / weekly tasks / leftover items, and write `~/.claude/taskbar/tasks.json`.
- **Add task**: `add-task.sh` posts a `📌 New task: …` message to your todos channel.
- **Complete task**: `complete.sh` posts `✅ Completed: …`. The next refresh picks it up and marks the task as done.

State that's local-only (`working: true`, the active timer) is preserved across refreshes.

## Requirements

- macOS 12+
- Swift toolchain (Xcode CLT: `xcode-select --install`)
- [Claude Code CLI](https://claude.com/claude-code) installed and on your `PATH`
- A Slack MCP server connected in Claude Code (the prompt uses `mcp__claude_ai_Slack__*` tools)

## Install

```bash
git clone https://github.com/yagyesh-bobde/taskon-mac.git ~/Developer/taskon-mac
cd ~/Developer/taskon-mac

# 1. Build the menu bar app
swiftc TaskBar.swift -o TaskBar -framework Cocoa -framework Carbon

# 2. Drop the scripts and prompt where TaskBar.swift expects them
mkdir -p ~/.claude/taskbar
cp refresh.sh complete.sh add-task.sh refresh-prompt.txt ~/.claude/taskbar/
chmod +x ~/.claude/taskbar/*.sh

# 3. Initialize an empty task list
echo '{"today":[],"weekly":[],"others":[],"lastUpdated":""}' > ~/.claude/taskbar/tasks.json
```

### Configure the Slack channels

Edit `~/.claude/taskbar/refresh-prompt.txt` and replace:

- `personal-todos` → your "today's tasks" channel
- `tech` → your weekly-planning channel (or remove that step)
- `HeyKavana` → your Slack workspace
- `Kunal Joshi` / `Yagyesh bobde` → the people whose messages get parsed

Same for `complete.sh` and `add-task.sh` (channel + workspace names).

### Run it

```bash
./TaskBar
```

You should see a hammer in the menu bar. `⌘⇧T` opens the popover from anywhere. Hit **Refresh** in the footer to pull the first set of tasks from Slack.

### (Optional) Auto-start at login

Create `~/Library/LaunchAgents/com.taskbar.agent.plist` with the contents below — replace `/PATH/TO/taskon-mac/TaskBar` with the absolute path to your built binary:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.taskbar.agent</string>
    <key>ProgramArguments</key>
    <array>
        <string>/PATH/TO/taskon-mac/TaskBar</string>
    </array>
    <key>RunAtLoad</key><true/>
    <key>KeepAlive</key><true/>
    <key>StandardOutPath</key><string>/tmp/taskbar.log</string>
    <key>StandardErrorPath</key><string>/tmp/taskbar.err</string>
</dict>
</plist>
```

Then:

```bash
launchctl load ~/Library/LaunchAgents/com.taskbar.agent.plist
```

To uninstall: `launchctl unload ~/Library/LaunchAgents/com.taskbar.agent.plist && rm ~/Library/LaunchAgents/com.taskbar.agent.plist`.

## Layout

```
TaskBar.swift          menu bar app (Cocoa + Carbon hotkey)
refresh-prompt.txt     prompt that drives the Claude refresh
refresh.sh             pulls tasks from Slack → tasks.json
add-task.sh            posts a new task to Slack
complete.sh            posts a completion message to Slack
```

## License

MIT — see [LICENSE](LICENSE).
