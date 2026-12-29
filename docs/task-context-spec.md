# CleanStudy Portable Task Context Spec (V1.5)

本规范定义了 CleanStudy 跨 AI、跨平台（iOS Swift 与未来 Android Kotlin）共享的最小任务上下文结构与文本协议，避免两端各自维护不兼容的状态模型。

## 1. 核心数据模型（JSON）

### `StudyRecord`（任务会话）
- `id`: UUID string
- `createdAt` / `updatedAt`: ISO-8601 timestamp
- `source`: `shortcutScreenshot | shareExtension | photoLibrary | clipboard | manualText | sample`
- `title`: string
- `segments`: `[{ id, original, translated }]` —— **原始事实基准**
- `taskGoal`: string —— 用户当前希望解决的任务目标
- `confirmedSummary`: string —— 用户已确认的结论与进度摘要
- `qaMessages`: `QAMessage[]`

### `QAMessage`（交流与回填条目）
- `id`: UUID string
- `role`: `user | assistant`
- `content`: string
- `createdAt`: ISO-8601 timestamp
- `trustLevel`: `originalFact | aiGenerated | userConfirmed | unverifiedNote`
  - 用户输入默认为 `originalFact`
  - 外部或接口 AI 回答默认为 `aiGenerated`（不得直接混入已确认事实）
  - 仅在用户显式确认后升格为 `userConfirmed`
- `sourceLabel`: optional string（例如 `"千问"`、`"豆包"`、`"接口: qwen2.5:7b"`）

## 2. 便携上下文包（`ContextPacket` 文本协议）

无论导出给外部 AI App（零费用复制/系统分享），还是发送给 OpenAI 兼容 HTTP 接口，均按固定分段顺序组装：
1. `【原始事实（不可篡改基准）】`：双语对照全文
2. `【当前任务目标】`：`taskGoal`（非空时输出）
3. `【用户已确认的结论与进度】`：`confirmedSummary`（非空时输出）
4. `【历史交流记录】`：最近 6 条消息，每条显式标注 `[sourceLabel | 用户已确认 / AI生成·待核实]`
5. `【本次问题】`：当前用户提问
