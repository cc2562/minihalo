# MiniHalo 原型验证报告（认证流程 + 混合编辑器架构）

- **测试日期**：2026-12-21
- **目标系统**：Halo `2.28.1`（测试站点：`https://world.ccrice.com`）
- **客户端环境**：Flutter `3.50.2` / Dart `3.14.2` / `in_app_webview_flutter: ^1.1.0` / Android 真机
- **已验证第三方插件**：
  - `plugin-diaspora-blocks`（Diaspora 编辑器区块：`dpCallout`、`infoCard`、`photoWall`、`stackedGallery`）
  - 文章组件插件（`xhhaoContentWidgetBlock`、`xhhaoContentWidgetInline`）
  - 其他扩展节点：`hyperlinkCard`、`hyperlinkInlineCard`、`linguiComponent`、`columns` 等

---

## 一、核心结论

本次原型验证**已成功确定 MiniHalo 正式版的编辑器技术路线与认证策略**：

1. **编辑器主路线确定为：托管真实 Halo Console 编辑页 + CSS 去壳 + `L1 Tiptap` 原生 JS Bridge（零服务端改动）。**
   - 最大惊喜：**Halo 2.28.1 生产环境直接在 `.ProseMirror.editor` 上暴露了完整的 Tiptap `Editor` 实例**，无需依赖 Vue 内部私有属性或降级 DOM 模拟。
   - Flutter 原生底部工具栏通过 JS Bridge 直连 Tiptap 执行命令，**实测指令往返耗时仅 9–18ms**，手感接近纯原生。
   - 完整兼容内置区块与全部第三方插件区块（含 Vue NodeView 内联编辑与 Halo `AttachmentSelectorModal` 附件库弹窗）。
2. **认证主路线确定为：WebView 官方登录（Session Cookie + `XSRF-TOKEN`）作为唯一主流程**；**PAT（个人令牌）模式已标记弃用**（不再作为客户端登录方案推进）。

---

## 二、技术架构回顾

```mermaid
flowchart LR
    Toolbar["Flutter 原生底部工具栏<br/>(撤销/标题/引用/列表/区块抽屉)"]
    WebView["in_app_webview_flutter<br/>托管 /console/posts/editor"]
    Bridge["halo_editor_bridge.js<br/>(L1 Tiptap / L2 EditorView / L3 DOM)"]
    Halo["Halo 2.28.1 + 插件运行时<br/>(ESM + Vue NodeView + 附件库)"]
    API["HaloApiService (Dio)<br/>Cookie + X-XSRF-TOKEN"]

    Toolbar <--> Bridge
    Bridge <--> WebView
    WebView <--> Halo
    API <--> Halo
```

### 三层渐进式 Bridge 设计

| 层级 | 实现方式 | 真机实测结果（Halo 2.28.1） |
| :--- | :--- | :--- |
| **L1 Tiptap** | 读取 `.ProseMirror.editor` / Vue 组件链 | **命中**（`pmEl.editor` 直接可用） |
| **L2 ProseMirror** | `pmEl.pmViewDesc.view` 或 `editor.view` | **命中**（通过 `editor.view` 获取） |
| **L3 DOM Proxy** | 代理触发隐藏的 Console 工具栏/保存按钮 | **命中**（扫描到 26 个操作按钮） |

---

## 三、真机实测结果

### 1. 探测到的编辑器能力（来自诊断 JSON）

- **命中层**：`L1 Tiptap`（`hasTiptap: true`，`hasProseMirrorView: true`）
- **Cookie 状态**：`names=[language, XSRF-TOKEN, SESSION, remember-me, device_id]`（`xsrf=true, session=true`）
- **总节点数**：`38` 个（其中非基础/扩展节点 `20` 个，Marks `10` 个）
- **探测到的扩展节点清单**：
  - 核心扩展：`audio`、`video`、`gallery`、`iframe`、`details`（含 `detailsSummary`/`detailsContent`）、`figure`（含 `figureCaption`）、`columns`（含 `column`）
  - **Diaspora 编辑器区块**：`dpCallout`（提示框）、`infoCard`（信息卡片）、`photoWall`（照片墙）、`stackedGallery`（堆叠图片）
  - **文章组件插件**：`xhhaoContentWidgetBlock`、`xhhaoContentWidgetInline`
  - **其他插件扩展**：`hyperlinkCard`、`hyperlinkInlineCard`、`linguiComponent`
- **Marks 清单**：`link`、`textStyle`、`bold`、`code`、`highlight`、`italic`、`strike`、`subscript`、`superscript`、`underline`

### 2. 指令往返耗时样本

| 指令 | 执行层 | 耗时 | 结果 |
| :--- | :--- | :---: | :---: |
| `bulletList` | `tiptap` | 11ms | OK |
| `orderedList` | `tiptap` | 9ms | OK |
| `undo` | `tiptap` | 9–16ms | OK |
| `redo` | `tiptap` | 10ms | OK |
| `triggerDomItem`（插件区块） | `tiptap` | 18–22ms | OK |
| `insertNode`（ProseMirror 节点） | `proseMirror` | 18ms | OK |
| `triggerSave`（Console 原生保存） | `domProxy` | 2ms | OK |
| `openSettings`（文章设置弹窗） | `domProxy` | — | OK |

### 3. 功能与交互验收

| 验证项 | 状态 | 备注 |
| :--- | :---: | :--- |
| WebView 登录 + Cookie/`XSRF-TOKEN` 同步 | 通过 | 自动校验 `users/-` 并拉取文章列表 |
| 新建测试草稿 & 一键回写 Halo API | 通过 | 支持测试草稿隔离与草稿持久化 |
| Flutter 原生工具栏与光标高亮反选 | 通过 | H1–H4、引用、粗斜删代码、列表、撤销重做均正常 |
| Diaspora 插件区块显示、编辑与插入 | 通过 | 照片墙、提示框、信息卡片、堆叠图片均可用 |
| 文章组件插件区块探测与插入 | 通过 | 识别出 `xhhaoContentWidgetBlock` / `Menu` |
| 附件库弹窗（`AttachmentSelectorModal`） | 通过 | 修正外层 `.modal-wrapper` 宽度约束后居中且可滚动 |
| 原生“文章设置”按钮（`openSettings`） | 通过 | 可直接呼出 Halo 内置文章设置弹窗（含全部元数据与插件设置） |
| 移动端去壳（隐藏侧边栏/顶栏/底部导航栏） | 通过 | 已隐藏移动底部栏，且底部留白已消除 |
| PAT（个人令牌）模式 | **已弃用** | 与托管 Console WebView 会话机制不契合，且真机校验失败；原型已标记弃用，后续不再维护 |

---

## 四、原型期间踩坑与已解决事项

1. **Windows 构建 `errno = 183`（`t-rex.css` 已存在）**
   - 原因：`build\app\intermediates\flutter\debug\flutter_assets` 中残留旧资源，触发 Windows 下 `PathExistsException`。
   - 解决：清理该目录（或执行 `flutter clean`）后重新构建通过。
2. **依赖选型兼容 Flutter 3.50 / Dart 3.14**
   - 采用社区续维护包 `in_app_webview_flutter: ^1.1.0` 替代停更的旧包，Android Debug APK 一次编译成功。
3. **`schemaNodes` / `customNodes` 初版显示为 0**
   - 原因：Halo 2.28.1 下 `pmEl.pmViewDesc` 为空，而 `pmEl.editor.state.schema` 可直接读取。
   - 解决：Bridge 改为优先/回退读取 `editor.state.schema` 与 `editor.view`，完整枚举 38 个节点。
4. **区块面板出现 `editor.extensions.commands_menu.*` 原始 i18n Key**
   - 原因：Halo 核心斜杠命令返回翻译 Key。
   - 解决：增加中文映射字典、过滤不可独立插入的子节点，并将 Halo 内置工具箱项与 L3 调试按钮分层折叠展示。
5. **“选择附件”弹窗向左偏移与底部文案裁切**
   - 原因：去壳 CSS 误给 `.modal-wrapper` / `[role="dialog"]` 外层设了 `max-width: 96vw`。
   - 解决：保留外层全宽居中，仅约束内层 `.modal-content` 宽度并开启 `.modal-body` 滚动。
6. **Console 移动端底部导航栏残留与底部细小留白**
   - 原因：Halo 移动端使用 `fixed bottom-0` 底部导航栏并给布局容器预留底部间距。
   - 解决：JS 按几何位置自动隐藏固定底部导航（排除弹窗内部），CSS 归零外壳 `padding-bottom` / `margin-bottom` / `.pb-12~16` 并收紧 `.ProseMirror` 底部内边距，真机复测无缝贴合。
7. **原生“文章设置”按钮呼出 Halo 内置设置面板**
   - 方案：去壳阶段对 Console 顶栏采用视觉隐藏但保留 DOM 挂载，通过 `openSettings` 指令定位“文章设置 / 设置 / Setting”或齿轮图标按钮并代理点击，真机实测可正常呼出。

---

## 五、正式版演进建议（Next Steps）

1. **移除或归档 PAT 相关代码**：正式版仅保留 WebView 登录（Session Cookie + `XSRF-TOKEN`）作为认证方案，并在正式工程中清理原型期遗留的 PAT 分支。
2. **补强编辑器正式版体验**：
   - 标题输入区原生化或与编辑器顶部联动（减少 WebView 内输入框滚动跳转）。
   - 为 `plugin-diaspora-blocks` 等高频插件提取真实图标 SVG（或映射原生图标）与更精致的分类分组。
   - 增加**本地草稿缓存 / 离线防丢**与保存冲突检测（对比 `headSnapshot`）。
   - 支持从 Halo **动态读取 i18n 文案**或维护可扩展的中文字典，避免未来新装插件出现原始 Key。
   - 适配**深色模式**（同步 Flutter 主题与 WebView `html.dark`）。
   - 补充图片上传 / 相机直传原生入口；保留/打磨“文章设置”弹窗快捷入口，视需要再将高频元数据（标签、分类、封面、摘要、发布/定时发布）原生化。
3. **多版本兼容策略**：
   - 当前 Halo 2.28.1 稳定命中 **L1 Tiptap**，同时保留 **L2 ProseMirror** 与 **L3 DOM Proxy** 作为对旧版本/未来版本改版的自动降级防线，正式版仍建议保留轻量诊断面板入口（可藏在“关于/开发者选项”中）。
