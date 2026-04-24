# 飞书自定义机器人创建指南

## 创建步骤

1. 在飞书里打开要接收通知的群(建议单独建一个「Claude Code 通知」群,不打扰别人)
2. 群设置 → 群机器人 → 添加机器人 → 自定义机器人
3. 起个名字(比如 "Claude Code"),上传头像(可选)
4. 复制 **Webhook 地址**,形如:
   ```
   https://open.feishu.cn/open-apis/bot/v2/hook/xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
   ```

## 安全设置(三选一)

飞书要求至少开启一种安全校验:

### 方案 A:关键词(推荐,最省事)

添加关键词 `Claude Code`,所有消息文本必须包含这个词才会投递。本 skill 的默认卡片标题里已经带了 "Claude Code",直接用即可。

### 方案 B:IP 白名单

适合在固定服务器/跳板机上用。把你的出口 IP 加进去即可,脚本无需改动。

### 方案 C:签名校验

安全性最高,但需要脚本计算 HMAC-SHA256 签名。如果选这个:

1. 复制机器人页面显示的 **Secret**
2. 在 shell 配置里加:
   ```bash
   export FEISHU_CLAUDE_SECRET="你的secret"
   ```
3. 脚本会自动检测这个环境变量并启用签名

## 测试

拿到 webhook 后,手动测一下:

```bash
curl -X POST "你的webhook" \
  -H 'Content-Type: application/json' \
  -d '{"msg_type":"text","content":{"text":"Claude Code 测试消息"}}'
```

飞书群里收到消息说明配置 OK。如果报错:

- `"code":19021` → 关键词不匹配,消息文本里要包含设定的关键词
- `"code":19024` → 签名校验失败,检查 secret 和时间戳
- `"code":9499` → webhook 地址不对

## 设置环境变量

编辑 `~/.zshrc`(或 `~/.bashrc`):

```bash
export FEISHU_CLAUDE_WEBHOOK="https://open.feishu.cn/open-apis/bot/v2/hook/xxx"
# 仅签名校验方案需要:
# export FEISHU_CLAUDE_SECRET="xxx"
```

执行 `source ~/.zshrc` 让配置生效。

验证:

```bash
echo $FEISHU_CLAUDE_WEBHOOK
```

能打出值就成功了。
