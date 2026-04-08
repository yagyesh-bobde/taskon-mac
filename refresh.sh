#!/bin/bash
export PATH="$HOME/.local/bin:$PATH"
claude -p "$(cat ~/.claude/taskbar/refresh-prompt.txt)" --allowedTools "mcp__claude_ai_Slack__slack_search_channels,mcp__claude_ai_Slack__slack_read_channel,mcp__claude_ai_Slack__slack_search_public,Read,Write,Bash"
