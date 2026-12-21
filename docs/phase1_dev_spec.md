# MiniHalo 阶段一开发说明（交给开发/AI 执行）

> **前置必读**：本阶段建立在已通过真机验收的原型之上，请先阅读 [prototype_report.md](file:///c:/dev/miniHalo/minihalo/docs/prototype_report.md)。  
> **核心铁律**：不要推翻已验证的混合编辑器架构（托管 Halo Console `/console/posts/editor` + CSS 去壳 + `L1 Tiptap` JS Bridge），也不要重新引入已弃用的 PAT 登录模式。

---

## 一、阶段一目标与范围

优先完成以下 **3 个核心页面**（以及底层的认证清理、导航外壳与 API 封装）：

1. **仪表盘页面（Dashboard）**
2. **文章列表页面（Post List）**
3. **文章编辑页面（完整功能）**

暂不纳入本阶段：评论完整管理、附件库独立页面、主题/插件管理、多站点切换（仅预留数据结构即可）。

---

## 二、技术栈与依赖约定

### 1. 环境信息
- **目标 Halo 版本**：`2.28.1`（测试站点：`https://world.ccrice.com`）
- **Flutter SDK**：`3.50.2` / Dart `3.14.2`（本地路径：`C:\Users\23710\AppData\Local\flutter\bin\flutter.bat`）
- **主要测试平台**：Android 真机
- **UI 基础库**：项目模板已使用 `package:material_ui/material_ui.dart`（**不要**随意混用冲突的导入）

### 2. 核心依赖（`pubspec.yaml`）

| 依赖 | 建议版本 | 用途 |
| :--- | :--- | :--- |
| `material_ui` | `^1.1.0`（已有） | 基础 Material 组件库 |
| `material_3_expressive` | `^1.2.5` | **M3E 第三方组件包**（含 `M3ETheme`、`M3EButton`、`M3ECard`、弹簧动效与形态变换，依赖 `material_ui` + `motor` + `dynamic_color` + `material_new_shapes`，要求 `sdk: ^3.13.0` / `flutter: >=3.47.0`，与本工程完全匹配） |
| `in_app_webview_flutter` | `^1.1.0`（已有） | 登录与混合编辑器 WebView（不要换回停更的 `flutter_inappwebview`） |
| `dio` | `^5.11.1`（已有） | RESTful API 客户端 |
| `flutter_secure_storage` | `^11.2.0`（已有） | 安全存储站点配置与会话元信息 |
| `url_launcher`（可选） | 最新兼容版 | 外部打开文章预览链接 / 站点主页 |

> **给执行开发的 AI 的重要提示**：接入 `material_3_expressive: ^1.2.5` 后，在编写组件代码前，**务必先查看 Pub Cache 中该包的导出源码或 `example/`**（位于 `AppData\Local\Pub\Cache\hosted\...\material_3_expressive-1.2.5\lib\`），以实际 API 签名为准，切勿凭印象臆造参数名。  
> 若某个特定组件在 `material_3_expressive` 中缺失，可按需搭配同系 `material_ui` 生态包（如 `m3e_core: ^1.1.6`、`m3e_buttons: ^1.0.4`、`m3e_card_list: ^1.0.0`——后两者专门提供外大内小圆角的 M3E 分段列表），但避免混入旧版基于 `material.dart` 的 `m3e_collection`。

---

## 三、M3E（Material 3 Expressive）设计规范

1. **主题与配色**
   - 顶层包裹 `M3ETheme`（与 `ThemeData` 同步）。
   - 优先支持 **Android 动态配色（Dynamic Color）**，不可用时回退品牌种子色 `#4A86E8`。
   - 同时支持 **浅色 / 深色 / 跟随系统** 三种模式（至少默认跟随系统，并提供手动切换入口）。
2. **Expressive 容器与列表规范（严格遵循 M3E 官方规范，禁止滥用“大圆角分组卡片”）**
   - **Cards（卡片，用于仪表盘等异构模块）**：
     - 适用于结构不同、彼此独立的模块（站点/用户欢迎卡、统计指标块、快捷操作卡）。
     - 使用**统一圆角**（标准 M3 `12dp` 或 M3E 卡片令牌），配合 Filled / Outlined / Elevated 语义层级与标准间距（如 `12dp`）。
     - **不要**把一整组列表再外包一层大圆角卡片。
   - **Segmented Lists（分段式列表，用于文章列表、最近文章、近期评论等）**：
     - 适用于结构一致、便于扫读的同构集合（可直接使用 `material_3_expressive` / `m3e_core` / `m3e_card_list` 提供的分段圆角列表）。
     - 严格遵循 M3E **双圆角光学系统（Outer vs Inner Radius）**：
       - **外角**（分组首项顶部、尾项底部、或单项独立展示时）：**`16dp`**
       - **内角**（相邻列表项彼此接触的边角）：**`4dp`**
       - **项间间隙**：极小间隙（如 `2dp`），替代传统厚重全宽分割线
       - **交互反馈**：按压/选中态支持**形状形变（shape morphing）**，如选中行切换为四角 `16dp` 突出显示。
   - **按钮与状态反馈**：操作、筛选、加载指示器使用 M3E 弹簧动效胶囊/切换按钮组与 morphing 加载指示风格。
3. **主导航外壳**
   - 底部导航栏（Navigation Bar）包含阶段一核心入口：**仪表盘** / **文章**（预留未来“评论 / 我的”可扩展结构）。
   - 进入文章编辑页时为全屏二级页面（隐藏主导航栏，仅保留编辑顶栏与贴合软键盘的原生工具栏）。
4. **WebView 主题联动**
   - 当 Flutter 处于深色模式时，同步给编辑器 WebView `<html>` 添加/移除 `dark` 类并切换去壳 CSS 的背景/文字色，避免“深色壳配刺眼白画布”。

---

## 四、推荐目录结构（从现有原型平滑演进）

保留并整理现有有效代码，**移除或隔离已弃用的 PAT 分支**：

```text
lib/
  main.dart
  app/
    theme.dart                     # M3ETheme + ThemeData + 深浅色配色
    home_shell.dart                # 底部导航外壳（仪表盘 / 文章）
  models/
    halo_session.dart              # 站点地址、用户信息、角色（移除 PAT 字段或仅留文档注释）
    halo_stats.dart                # 仪表盘统计数据模型
    halo_post.dart                 # 文章摘要、正文快照、筛选条件、分页结果
    halo_taxonomy.dart             # 分类、标签模型
    halo_comment_summary.dart      # 仪表盘近期评论摘要
    editor_bridge_models.dart      # 沿用原型
  services/
    auth_storage_service.dart      # 站点 URL、用户缓存、主题偏好
    halo_api_service.dart          # Dio + CookieManager + X-XSRF-TOKEN + 401 统一拦截
  controllers/
    dashboard_controller.dart
    post_list_controller.dart
    editor_bridge_controller.dart  # 沿用并扩展
  features/
    auth/
      auth_screen.dart             # 仅保留 WebView 登录主流程
    dashboard/
      dashboard_screen.dart
    posts/
      post_list_screen.dart
      widgets/
        post_list_item.dart        # M3E Segmented List 条目（外角 16dp / 内角 4dp）
        post_filter_sheet.dart
    editor/
      editor_screen.dart           # 从 editor_prototype_screen.dart 升级
      widgets/
        editor_toolbar.dart        # 升级为 M3E 风格完整工具栏
        blocks_sheet.dart          # 从 editor_toolbar.dart 拆出，优化分组与中文名
        diagnostic_sheet.dart      # 收纳至“更多菜单 -> 开发者诊断”
assets/
  css/halo_editor_mobile.css       # 在原型基础上补深色模式与更多插件小屏适配
  js/halo_editor_bridge.js         # 在原型基础上扩展更多 L1 Tiptap 命令与事件
```

---

## 五、认证与网络层要求

1. **认证方式**：仅保留 **WebView 官方登录（Session Cookie + `XSRF-TOKEN`）**，删除或停用 UI 上的 PAT 登录 Tab。
2. **Cookie 与 CSRF 自动注入**（沿用现有 [halo_api_service.dart](file:///c:/dev/miniHalo/minihalo/lib/services/halo_api_service.dart)）：
   - 请求前从 `CookieManager.instance().getCookies(url: WebUri(siteUrl))` 读取 Cookie 拼入 `Cookie` 头。
   - `POST` / `PUT` / `PATCH` / `DELETE` 自动读取 `XSRF-TOKEN` 写入 `X-XSRF-TOKEN` 头。
3. **401 会话过期处理**：
   - 在 `HaloApiService` 中提供全局 `onUnauthorized` 回调。
   - 发生 `401` 时清空登录态或提示“登录已过期，请重新登录”，跳转回 `AuthScreen` 并保留上次站点地址。
4. **错误处理与空状态**：
   - 所有 API 异常统一解析为可读中文提示（保留 HTTP 状态码便于排查）。
   - 网络图片加载封面/头像时，如遇同源私有附件可按需携带 Cookie 头并处理加载失败占位。

---

## 六、Halo 2.28.1 RESTful API 契约汇总

> 所有接口前缀均为 `{siteUrl}`，需携带 Session Cookie（写操作额外携带 `X-XSRF-TOKEN`）。

### 1. 用户与仪表盘

| 功能 | 方法与路径 | 说明 |
| :--- | :--- | :--- |
| 当前用户 | `GET /apis/api.console.halo.run/v1alpha1/users/-` | 返回 `user.metadata.name`、`user.spec.displayName`、`avatar`、`roles` |
| 站点统计 | `GET /apis/api.console.halo.run/v1alpha1/stats` | 返回文章数、草稿/评论/访问量/分类/标签等统计（**注意按实际返回 JSON 容错解析**，不同字段缺失时显示 `0` 或 `-`） |
| 近期评论（可选） | `GET /apis/api.console.halo.run/v1alpha1/comments?page=1&size=5` | 用于仪表盘“最新评论/待审核”卡片；若当前角色无权限则优雅隐藏该区块 |

### 2. 文章列表与生命周期

| 功能 | 方法与路径 | 常用参数 / 请求体 |
| :--- | :--- | :--- |
| 文章列表 | `GET /apis/api.console.halo.run/v1alpha1/posts` | `page`、`size`、`keyword`、`sort`（如 `metadata.creationTimestamp,desc` 或 `spec.publishTime,desc`）、`publishPhase`（`DRAFT` / `PENDING_APPROVAL` / `PUBLISHED` / `FAILED`）、`categoryWithChildren`、`labelSelector`（如回收站 `content.halo.run/deleted=true`，正常列表 `content.halo.run/deleted=false`） |
| 分类列表 | `GET /apis/content.halo.run/v1alpha1/categories` | 用于筛选与卡片显示名称映射（`metadata.name` → `spec.displayName`） |
| 标签列表 | `GET /apis/content.halo.run/v1alpha1/tags` | 同上 |
| 读取正文快照 | `GET /apis/api.console.halo.run/v1alpha1/posts/{name}/head-content` | 返回 `raw`、`content`、`rawType`、`snapshotName` |
| 新建草稿 | `POST /apis/api.console.halo.run/v1alpha1/posts` | 参见现有 `HaloApiService.createTestDraftPost()` 请求体（正式版创建空白或指定标题草稿） |
| 保存草稿正文 | `PUT /apis/api.console.halo.run/v1alpha1/posts/{name}/content` | `{ raw, content, rawType, snapshotName }`（注意先取最新 `head-content` 的 `snapshotName`） |
| 发布/更新发布 | `PUT /apis/api.console.halo.run/v1alpha1/posts/{name}/publish` | 可选查询参数 `?headSnapshot={snapshotName}` |
| 取消发布 | `PUT /apis/api.console.halo.run/v1alpha1/posts/{name}/unpublish` | 将已发布文章撤回草稿状态 |
| 移入回收站 | `PUT /apis/api.console.halo.run/v1alpha1/posts/{name}/recycle` | 软删除 |
| 彻底删除 | `DELETE /apis/content.halo.run/v1alpha1/posts/{name}` | 仅回收站文章二次确认后调用 |

> 开发时如遇 `publishPhase` / `labelSelector` 或 `stats` 字段命名与 Halo 2.28.1 实际响应存在细微差异，请直接用真实站点返回的 JSON 结构为准，做好向后兼容与容错解析。

---

## 七、三大核心页面功能规格

### 页面 1：仪表盘页面（`DashboardScreen`）

- **顶部站点/用户欢迎卡**（M3E 标准 Card，统一圆角）：
  - 展示用户头像、昵称、站点域名、`halo` 连接状态与右上角“切换主题 / 退出登录”入口。
- **核心数据网格（2×2 或 2×3 独立统计 Cards）**：
  - 总访问量、文章总数、评论数、待审核评论数（如有）、分类/标签/单页（视 `stats` 返回字段展示）。
  - 点击“文章数”直接切换至文章列表 Tab；点击“待审核/评论”若未做评论页则提示“后续阶段开放”。
- **快捷操作条**：
  - **写新文章**（直接调用新建草稿 API 并进入编辑器，或支持先弹窗输入标题）。
  - **继续编辑**（若本地记录有 `lastPostName`，展示快捷卡片一键续写）。
  - **访问站点前台**（`url_launcher` 打开 `siteUrl`）。
- **最近文章（Top 5，使用 M3E Segmented List）**：
  - 展示最近修改/发布的 5 篇文章（外角 `16dp` / 内角 `4dp`，项间 `2dp`），点击直接进入编辑页；标题右侧带“查看全部”跳转文章 Tab。
- **近期评论摘要（可选增强，使用 M3E Segmented List）**：
  - 展示最新评论内容、作者、时间、状态（若无权限或接口报错则静默隐藏，不影响主页面）。
- **交互要求**：下拉刷新、首次加载骨架/M3E 加载指示器、请求失败可重试。

---

### 页面 2：文章列表页面（`PostListScreen`）

- **顶部搜索栏 + 筛选栏**：
  - 关键词搜索（输入防抖 `350ms` + 一键清空）。
  - 状态横向胶囊筛选：**全部** / **已发布** / **草稿** / **有未发布修改** / **回收站**。
  - 筛选按钮（打开 M3E BottomSheet）：按**分类**、**标签**、**排序方式**（发布时间 / 创建时间 / 浏览量等）组合筛选，展示已启用筛选数量徽章与“重置”。
- **文章列表项（`PostListItem`，采用 M3E Segmented List 而非独立大卡片）**：
  - 整体按列表分组渲染，遵循 M3E 双圆角规范（首项顶角与尾项底角 `16dp`、相邻内角 `4dp`、项间间隙 `2dp`），按压/选中态支持圆角形变（morphing）。
  - 有封面图时在右侧或左侧展示紧凑圆角缩略图（加载失败自动降级无图布局）。
  - 标题、摘要（若空则不占位）、状态徽章（已发布 / 草稿 / 有草稿改动 / 回收站 / 置顶）、分类/标签小 Chip。
  - 底部元信息：更新时间、浏览量、评论数（若列表接口返回 `stats`）。
  - 点击列表项 → 进入编辑页（从编辑页返回时自动静默刷新该列表）。
  - 右侧/长按操作菜单（BottomSheet 或 PopupMenu）：
    - 编辑
    - 发布 / 更新发布（带确认）
    - 取消发布（已发布文章，带确认）
    - 预览前台文章（`permalink`，无则隐藏） / 复制链接
    - 移入回收站（正常列表，带确认）
    - 恢复 / 彻底删除（回收站模式，彻底删除须强确认提示不可恢复）
- **分页与状态**：
  - 滚动到底部自动加载下一页（显示加载中 / “已加载全部”）。
  - 空列表、搜索无结果、加载失败（含重试按钮）均有清晰 M3E 视图。
  - 右下角 M3E Extended FAB：**新建文章**。

---

### 页面 3：文章编辑页面（`EditorScreen`，完整功能）

**在已验证的原型 [editor_prototype_screen.dart](file:///c:/dev/miniHalo/minihalo/lib/screens/editor_prototype_screen.dart) 基础上升级为正式版完整编辑页。**

#### A. 顶部应用栏（AppBar）
- **返回按钮**：若 `isDirty == true`，使用 `PopScope` 拦截并弹出三选一确认框：**保存草稿并离开** / **放弃修改** / **继续编辑**。
- **标题区**：文章标题（最多 1 行省略）+ 状态副标题（`已保存` / `未保存` / `正在加载…` / `保存中…`）。
- **核心操作按钮**：
  - **文章设置**（`Icons.tune_rounded`）：沿用已验证的 `openSettings` Bridge 指令，呼出 Halo 内置文章设置弹窗。
  - **保存草稿**（主操作按钮/图标）：调用 `getSnapshotHtml()` → `PUT /posts/{name}/content`，成功后更新快照名并 `markClean()`，弹出简短 SnackBar。
  - **更多菜单（`PopupMenu`）**：
    - **发布 / 更新发布**（先保存当前草稿再调用 `PUT /posts/{name}/publish` 并提示结果，带二次确认）
    - **预览文章**（如有 `permalink`）
    - **切换去壳 / 原样网页**（保留调试对比开关）
    - **重新探测编辑器**（调用 `probe()`）
    - **开发者诊断面板**（复用 [diagnostic_sheet.dart](file:///c:/dev/miniHalo/minihalo/lib/widgets/diagnostic_sheet.dart)，收进菜单不干扰普通用户）

#### B. WebView 编辑器核心
- 继续加载 `{siteUrl}/console/posts/editor?name={postName}`。
- 沿用 [halo_editor_bridge.js](file:///c:/dev/miniHalo/minihalo/assets/js/halo_editor_bridge.js) 的 `L1 Tiptap`（`pmEl.editor`）+ `L2 editor.view` + `L3 DOM Proxy` 三层机制。
- **JS Bridge 扩展需求**：
  - 补充常用 L1 Tiptap 命令：`highlight`（高亮）、`subscript` / `superscript`（上下标）、`setLink` / `unsetLink`（超链接，配原生 Flutter 输入弹窗）、`setTextAlign`（左/中/右对齐，若站点已加载）、`clearNodes` / `unsetAllMarks`（清除格式）。
  - `activeState` 同步补齐 `highlight`、`link`（含当前 `href` 以便弹窗回显编辑）、`subscript`、`superscript`、`align`。
  - 增加 **`openSettings` 后的滚动与弹窗兼容验证**。
  - 保持 **插件区块友好中文名映射**（覆盖 `dpCallout`、`infoCard`、`photoWall`、`stackedGallery`、`xhhaoContentWidgetBlock`、`xhhaoContentWidgetInline`、`hyperlinkCard`、`hyperlinkInlineCard`、`linguiComponent`、`audio`、`video`、`gallery`、`iframe`、`details`、`figure`、`columns` 等；**未来若有未知插件，至少显示其 `getToolboxItems().title` 或去除前缀后的可读名**）。
- **深色模式联动**：当 `Theme.of(context).brightness == Brightness.dark` 时向 WebView 注入 `document.documentElement.classList.add('dark')` 与对应去壳 CSS 变量。
- **加载失败/掉线处理**：主框架加载失败或跳转回 `/login` 时，给出清晰的原生错误覆盖层（“重新加载” / “重新登录”）。

#### C. 底部原生 M3E 工具栏（紧贴软键盘上方）
- 整体采用 M3E 容器样式与弹簧点击反馈（保留 `HapticFeedback.selectionClick`），所有按钮与光标选区状态实时双向高亮：
  - **历史**：撤销、重做
  - **段落/块**：正文 / H1–H6 选择 BottomSheet、引用、代码块、分隔线
  - **行内格式**：加粗、斜体、下划线、删除线、高亮、行内代码、上标/下标、**链接**（打开原生 BottomSheet 编辑文本/URL 或取消链接）、清除格式
  - **列表**：无序列表、有序列表、任务列表
  - **插入区块（M3E Highlight 按钮）**：打开 `BlocksSheet`，按 **“第三方插件区块”** 与 **“内置扩展区块”** 清晰分组；L3 DOM 代理按钮保持折叠隐藏在底部调试项中。
  - **固定右侧**：收起键盘按钮。

---

## 八、原型踩坑清单（必看，避免返工）

1. **不要只读 `pmEl.pmViewDesc.view`**：Halo 2.28.1 生产环境下 `pmViewDesc` 可能为空，而 **`pmEl.editor`** 直接暴露完整的 Tiptap `Editor` 实例（`schema` 在 `editor.state.schema`，`view` 在 `editor.view`）。
2. **绝不能给 `.modal-wrapper` / `[role="dialog"]` 外层设 `max-width: 96vw`**：会导致 Halo 的 `VModal`（包括附件库弹窗、文章设置弹窗）向左偏移！只约束内层 `.modal-content` 为 `calc(100vw - 16px)` 且居中，`.modal-body` 开启滚动。
3. **Console 移动端底部导航栏与留白**：Halo 2.28.1 在窄屏会渲染固定底部的移动导航栏并给外壳加 `pb-12/14/16`；必须保持现有的几何隐藏逻辑（**排除弹窗内部**）与外壳 `padding-bottom: 0 !important;` 归零规则，确保编辑器与原生工具栏无缝贴合。
4. **原始 i18n Key 处理**：Halo 核心斜杠命令 `getCommandMenuItems()` 返回如 `editor.extensions.commands_menu.audio` 的 Key，必须走中文映射，并过滤不可独立插入的子节点（`detailsSummary`、`detailsContent`、`figureCaption`、`column` 等）。
5. **Windows 资源拷贝 `errno = 183`**：`in_app_webview_flutter` 增量构建若再次报 `t-rex.css` 已存在，清理 `build\app\intermediates\flutter\debug\flutter_assets` 或执行 `flutter clean` 即可。
6. **避免混用 `flutter/material.dart` 与 `material_ui.dart`**：全项目统一沿用 `package:material_ui/material_ui.dart`。

---

## 九、建议执行顺序与验收标准

### 建议开发顺序
1. 整理目录结构、引入 `material_3_expressive: ^1.2.5`（先检查 pub cache 导出 API）、搭建 `M3ETheme`（含深浅色）与底部导航外壳 `HomeShell`。
2. 清理 PAT 相关代码，完善 `HaloApiService`（401 回调、`stats`、分类/标签、筛选分页、`publish`/`unpublish`/`recycle`/`delete`）。
3. 实现 **仪表盘页面** → 联调真实站点数据。
4. 实现 **文章列表页面**（含搜索、筛选 BottomSheet、分页、生命周期菜单）→ 联调真实站点数据。
5. 升级 **文章编辑页面**（完善 M3E 工具栏、新增行内格式与链接弹窗、返回未保存拦截、发布流程、深色模式联动、收纳诊断面板）。
6. 运行静态分析与 Android 构建校验。

### 验收标准
- [ ] `C:\Users\23710\AppData\Local\flutter\bin\cache\dart-sdk\bin\dart.exe analyze` **0 错误 0 警告**。
- [ ] `C:\Users\23710\AppData\Local\flutter\bin\flutter.bat build apk --debug` 构建成功。
- [ ] 启动后未登录进入干净的 WebView 登录页（无 PAT 入口），登录后直达 **M3E 仪表盘**。
- [ ] 仪表盘能正确显示真实统计数字、最近文章，并支持一键新建文章 / 续写。
- [ ] 文章列表支持关键词搜索、状态胶囊筛选、分类/标签筛选、分页加载、发布/撤回/移入回收站。
- [ ] 文章编辑页保留原型全部已验证能力（`L1 Tiptap`、Diaspora 区块、文章组件插件、附件库居中、文章设置弹窗、底部无空白、一键保存草稿），并新增完整格式工具、链接编辑、返回防丢拦截与发布流程。
- [ ] 浅色与深色模式下，原生 M3E UI 与 WebView 编辑区视觉协调。
