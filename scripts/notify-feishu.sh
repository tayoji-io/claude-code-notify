#!/bin/bash
# Claude Code 飞书通知脚本 (带任务名)
# 用法: notify-feishu.sh <event>
#   event: done | waiting
#
# 输入: Claude Code 通过 stdin 传入 JSON,形如
#   {"session_id":"...","transcript_path":"/path/to/session.jsonl","cwd":"...","hook_event_name":"Stop"}
#
# 环境变量:
#   FEISHU_CLAUDE_WEBHOOK  - 必填
#   FEISHU_CLAUDE_SECRET   - 选填

set -u

EVENT="${1:-done}"
PROJECT=$(basename "$PWD")
TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')

[ -z "${FEISHU_CLAUDE_WEBHOOK:-}" ] && exit 0

# 读 Claude Code 通过 stdin 传入的 hook 事件 JSON
HOOK_INPUT=$(cat 2>/dev/null || echo "{}")

# 从 transcript 提取首条 user 消息作为任务名
extract_task_name() {
  command -v jq >/dev/null 2>&1 || { echo ""; return; }

  local transcript
  transcript=$(echo "$HOOK_INPUT" | jq -r '.transcript_path // empty' 2>/dev/null)

  if [ -z "$transcript" ] || [ ! -f "$transcript" ]; then
    echo ""
    return
  fi

  # transcript 是 JSONL,找第一条 user 消息的文本
  jq -rs '
    map(select(.type == "user"))
    | first
    | .message.content
    | if type == "string" then .
      elif type == "array" then
        map(select(.type == "text") | .text) | join(" ")
      else "" end
    // ""
  ' "$transcript" 2>/dev/null | head -c 80 | tr '\n' ' '
}

TASK_NAME=$(extract_task_name)
[ -z "$TASK_NAME" ] && TASK_NAME="(无法提取任务描述)"

# 事件模板
case "$EVENT" in
  done)
    TITLE="✅ Claude Code · 任务完成"
    TEMPLATE="green"
    HINT="可以回来查看结果了"
    ;;
  waiting)
    TITLE="🤔 Claude Code · 等待决策"
    TEMPLATE="orange"
    HINT="需要你确认或输入"
    ;;
  *)
    TITLE="ℹ️ Claude Code"
    TEMPLATE="blue"
    HINT="$EVENT"
    ;;
esac

# JSON 转义(用 jq 最稳)
json_escape() {
  printf '%s' "$1" | jq -Rs . 2>/dev/null || printf '"%s"' "$1"
}

TASK_JSON=$(json_escape "$TASK_NAME")
PROJECT_JSON=$(json_escape "$PROJECT")
TS_JSON=$(json_escape "$TIMESTAMP")
TITLE_JSON=$(json_escape "$TITLE")
HINT_JSON=$(json_escape "$HINT")

build_payload() {
  cat <<EOF
{
  "msg_type": "interactive",
  "card": {
    "header": {
      "title": {"tag": "plain_text", "content": $TITLE_JSON},
      "template": "$TEMPLATE"
    },
    "elements": [
      {
        "tag": "div",
        "text": {"tag": "lark_md", "content": "**任务**\n$(echo $TASK_JSON | sed 's/^"//;s/"$//')"}
      },
      {
        "tag": "div",
        "fields": [
          {"is_short": true, "text": {"tag": "lark_md", "content": "**项目**\n\`$(echo $PROJECT_JSON | sed 's/^"//;s/"$//')\`"}},
          {"is_short": true, "text": {"tag": "lark_md", "content": "**时间**\n$(echo $TS_JSON | sed 's/^"//;s/"$//')"}}
        ]
      },
      {
        "tag": "note",
        "elements": [{"tag": "plain_text", "content": $HINT_JSON}]
      }
    ]
  }
}
EOF
}

# 签名校验(可选)
if [ -n "${FEISHU_CLAUDE_SECRET:-}" ]; then
  TS=$(date +%s)
  SIGN=$(printf "" | openssl dgst -sha256 -hmac "$(printf "%s\n%s" "$TS" "$FEISHU_CLAUDE_SECRET")" -binary | base64)
  INNER=$(build_payload)
  # 用 jq 注入 timestamp/sign,避免 base64 里的 '/' '+' 破坏 sed
  PAYLOAD=$(printf '%s' "$INNER" | jq -c --arg ts "$TS" --arg sign "$SIGN" '. + {timestamp: $ts, sign: $sign}')
else
  PAYLOAD=$(build_payload)
fi

curl -s -X POST "$FEISHU_CLAUDE_WEBHOOK" \
  -H 'Content-Type: application/json' \
  -d "$PAYLOAD" > /dev/null 2>&1 || true

exit 0
