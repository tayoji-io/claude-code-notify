---
name: claude-code-notify
description: 为 Claude Code 配置任务完成和等待决策时的通知。使用飞书/Lark 机器人作为通知通道。当用户提到 "Claude Code 通知"、"hooks 通知"、"任务完成提醒"、"飞书机器人"、"settings.json 配置通知"、"Claude Code 等待决策提醒",或希望在 Claude Code 长时间任务结束/暂停时收到飞书消息时,务必使用此 skill。即使用户没有明确说 "skill",只要涉及 Claude Code 的 Stop / Notification hook 配置,也应触发。
---

# Claude Code 飞书通知配置 Skill

给 Claude Code 配置两个 hook,在关键时机向飞书机器人发消息:

- **Stop**:Claude Code 完成一轮响应(任务做完)
- **Notification**:Claude Code 需要用户决策(权限确认、等待输入)

适合多 worktree 并行、长时间任务后台跑、离开电脑的场景。

消息里包含:**任务描述**(取自本次会话的第一条 user 消息,自动截断到 80 字符)、**项目名**、**时间**、**事件类型**。

## 前置依赖

- `jq`:用于解析 Claude Code 传给 hook 的 JSON 和会话 transcript
  - macOS: `brew install jq`
  - Ubuntu/Debian: `sudo apt-get install jq`
- `curl`:系统一般自带
- `openssl`:仅启用签名校验时需要,系统一般自带

如果没装 jq,脚本仍会发通知,但任务名会显示为「(无法提取任务描述)」。

## 使用流程

按顺序走下面 4 步,不要跳。每一步完成后再进入下一步。

### Step 1:确认前置条件

问用户两件事(如果对话里已经有答案就跳过):

1. 是否已经在飞书群里创建了「自定义机器人」并拿到 webhook URL?
   - 没有 → 引导用户创建(见 `references/feishu-setup.md`)
   - 有 → 索取 webhook URL
2. 是否设置了机器人的「签名校验」或「关键词」?
   - 签名校验 → 需要额外传 secret,脚本里要做 HMAC 签名(见 `references/feishu-setup.md`)
   - 关键词 → 确认消息文本里会包含该关键词(默认脚本已含 "Claude Code")
   - 都没有 → 最简单,直接用

### Step 2:准备脚本

把 `scripts/notify-feishu.sh` 复制到用户本机的 `~/.claude/hooks/notify-feishu.sh`:

```bash
mkdir -p ~/.claude/hooks
cp scripts/notify-feishu.sh ~/.claude/hooks/notify-feishu.sh
chmod +x ~/.claude/hooks/notify-feishu.sh
```

不要把 webhook URL 硬编码进脚本。让用户把它放到 shell 配置里:

```bash
# ~/.zshrc 或 ~/.bashrc
export FEISHU_CLAUDE_WEBHOOK="https://open.feishu.cn/open-apis/bot/v2/hook/xxxxxxxx"
# 如果启用了签名校验才需要:
export FEISHU_CLAUDE_SECRET="xxxxxxxx"
```

提醒用户执行 `source ~/.zshrc` 让环境变量生效。

### Step 3:合并 settings.json

读取用户现有的 `~/.claude/settings.json`(可能不存在),把 `hooks` 字段合并进去——**不要整文件覆盖**,用户可能已经有其他 hook 配置。

参考模板:`references/settings-template.json`。

合并规则:

- 如果用户已有 `Stop` 或 `Notification` hook 配置,追加一条,不要替换
- 保持用户其他字段原样

### Step 4:测试

让用户在任一目录启动 `claude`,随便提个问题让它回答一句。回答结束时应该在飞书群里收到绿色卡片消息。

如果没收到,按下面顺序排查:

1. `echo $FEISHU_CLAUDE_WEBHOOK` 是否有值
2. 手动跑一次:`~/.claude/hooks/notify-feishu.sh done` 看飞书群里有没有
3. 查看 hook 执行日志:Claude Code 会把 hook 的 stderr 打到它自己的日志,用 `claude --debug` 启动可以看

## 关键细节

- **任务名从哪来**:Claude Code 触发 hook 时会通过 **stdin** 传 JSON,含 `transcript_path` 字段,指向本次会话的 JSONL 日志。脚本读取其第一条 `type: user` 消息作为任务名。这是当前拿到"任务标题"最可靠的办法——Claude Code 没有原生的任务名概念
- **并行 worktree**:脚本用 `basename $PWD` 自动带上项目名,多个项目一起跑也能分清
- **颜色区分**:Stop 用绿色卡片,Notification 用橙色卡片,扫一眼就知道是完成还是等输入
- **不干扰主流程**:hook 脚本用 `curl -s` 静默执行,且 `|| true` 保证 webhook 失败不会让 Claude Code 报错
- **频率**:Stop 会在每一轮对话结束时触发。如果用户嫌吵,可以改成只在任务明显长(比如带 `--dangerously-skip-permissions` 跑的长任务)时通知。这部分不在默认配置里,用户问到再说。

## 进阶(可选,用户主动问才提)

- **@自己**:飞书卡片里加 `<at user_id="xxx"></at>`,需要用户提供自己的 `open_id`
- **点击跳转**:卡片里加按钮跳到项目目录或对应的 worktree
- **接入其他通道**:如果用户后续想加 Telegram/企微,让 `notify-feishu.sh` 里的逻辑复用到新脚本即可

## 相关文件

- `scripts/notify-feishu.sh` - 核心通知脚本
- `references/feishu-setup.md` - 怎么创建飞书机器人和签名校验
- `references/settings-template.json` - settings.json 合并模板
