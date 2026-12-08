---
trigger: always_on
description: "轻量可预览 HTML 默认生成 HTML Artifact，确保 Antigravity 侧边栏直接渲染页面内容而非显示源码"
---

# HTML 侧边栏直接渲染规范

1. **轻量 HTML 默认生成 HTML Artifact**：
   - 当需要向用户展示可交互或可视觉预览的 HTML 页面（交互看板、图表、原型、速查卡、可视化报告等，且体积轻量无超大 base64 图片）时，除按需保存工作区文件外，**必须**使用原生 `write_file`（附带 `ArtifactMetadata`：`UserFacing: true`, `RequestFeedback: false`）在当前会话 Artifact 目录生成自包含 `.html` 文件，并把该 Artifact 链接提供给用户（简洁小组件 ≤450px 高时也可按 `generative_ui` 规范用 `<agent-embed>` 内嵌），确保右侧边栏直接渲染网页而非代码。
2. **主题变量与 CSP 约束**：
   - 遵循 `generative_ui` 规范：仅允许引用 `https://www.gstatic.com/antigravity/web/dev/tailwindcss.min.js`，不使用被 CSP 拦截的外部 CDN；
   - 使用宿主注入的语义变量（`--background`、`--card`、`--foreground`、`--muted-foreground`、`--border`、`--primary` 等），禁止在 `:root` 硬编码颜色回退或写死纯黑/纯白背景。
3. **大体积本地 HTML 边界**：
   - 超过约 `100 KB` 或内嵌大体积 base64 图片的本地导出页（例如 `长文工作流` 的 `paste.html`），不要强行通过模型输出写入 Artifact；应引导用户在系统默认浏览器打开，以保证加载速度与完整剪贴板写图权限。
