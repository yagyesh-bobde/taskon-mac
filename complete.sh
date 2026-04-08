#!/bin/bash
export PATH="$HOME/.local/bin:$PATH"
TASK="$1"
claude -p "Search for the #personal-todos channel in HeyKavana workspace using slack_search_channels, then send a message saying: ✅ Completed: $TASK" --allowedTools "mcp__claude_ai_Slack__slack_search_channels,mcp__claude_ai_Slack__slack_send_message"
