# MiniHalo 阶段四开发说明（Moments 瞬间 + 友链 + 原生文章设置 + 批量操作 + 多站点切换）

> **基线版本**：`v0.5.0`（Commit `cc0513d`：已完成仪表盘、文章、混合编辑器、评论、附件、单页、分类标签、内建浏览器、设置页与 M3E 表现力升级）  
> **认证约定**：全程沿用 WebView 官方登录（Session Cookie + `X-XSRF-TOKEN`），严禁引入 PAT。  
> **UI 与复用规范**：全程保持 `package:material_ui/material_ui.dart` + `material_3_expressive` + `v0.5.0` 的 M3E 表达力风格（高饱和 `primary` 焦点锚点、表达几何形裁切、非对称/清晰层级、`SegmentedList` 外 `16dp` / 内 `4dp` / 间 `2dp`、独立卡片与网格 `12dp`、`BoxFit.cover` 缩略图）；所有网页预览走 `features/browser/` 内建浏览器。

---

## 一、阶段四目标与范围

本阶段包含 **5 个高价值模块**，完成后基本达到 **`v1.0.0` 候选版**功能完整度：

1. **Moments 瞬间管理**（动态探测 `plugin-moments`，未安装自动隐藏）
2. **友情链接管理**（动态探测 `plugin-links`，未安装自动隐藏）
3. **高频“文章设置”原生化**（直连原生 `AttachmentPickerSheet` 选封面，保留 Halo 原生弹窗兜底）
4. **评论 & 文章批量操作**（长按多选 + 批量通过/隐藏/删除、批量回收/恢复/发布 + 回收站一键清空）
5. **多站点管理与一键切换**（支持保存与切换多个 Halo 站点）

> 导航建议：底部 `M3ENavigationBar` 继续保持 **4 Tab（仪表盘 / 文章 / 评论 / 附件）**，将 **瞬间** 与 **友情链接** 作为仪表盘快捷入口（**仅当探测到对应插件已安装/接口可用时展示**），将 **多站点切换** 放在设置页与仪表盘欢迎卡点击切换入口。

---

## 二、模块 1：Moments 瞬间管理（`plugin-moments`）

### 1. 插件动态探测
- 探测方式（任一成功即视为可用，结果缓存到当前站点内存，刷新仪表盘时可重试）：
  - `GET /apis/console.api.moment.halo.run/v1alpha1/moments?page=1&size=1`
  - 若返回 `404` / `405` → 判定未安装，仪表盘不显示入口（静默隐藏，不弹报错）。
  - 若返回 `200`（或 `403` 提示权限不足）→ 显示入口。

### 2. API 契约（`halo-sigs/plugin-moments`）

| 功能 | 方法与路径 | 说明 / 关键参数 |
| :--- | :--- | :--- |
| Console 列表 | `GET /apis/console.api.moment.halo.run/v1alpha1/moments` | `page`、`size`、`keyword`、`tag`、`visible`、`approved`、`sort`（按版本实测） |
| 扩展 CRD 详情 | `GET /apis/moment.halo.run/v1alpha1/moments/{name}` | 更新前读取完整对象保留版本号 |
| 新建瞬间 | `POST /apis/console.api.moment.halo.run/v1alpha1/moments`（若无则用 `POST /apis/moment.halo.run/v1alpha1/moments`） | 见下方 JSON 结构 |
| 编辑瞬间 | `PUT /apis/console.api.moment.halo.run/v1alpha1/moments/{name}`（或 `PUT /apis/moment.halo.run/v1alpha1/moments/{name}`） | 先 GET 后改再 PUT |
| 删除瞬间 | `DELETE /apis/moment.halo.run/v1alpha1/moments/{name}` | 二次确认 |

核心 Payload 参考：
```json
{
  "apiVersion": "moment.halo.run/v1alpha1",
  "kind": "Moment",
  "metadata": { "generateName": "moment-" },
  "spec": {
    "content": {
      "raw": "<p>今天天气真好～</p>",
      "html": "<p>今天天气真好～</p>",
      "medium": [
        { "type": "PHOTO", "url": "https://example.com/upload/photo.jpg" }
      ]
    },
    "visible": "PUBLIC",
    "tags": ["日常"],
    "releaseTime": "2026-12-22T04:00:00.000Z"
  }
}
```
> 兼容提示：纯文本输入保存时，请对 `<p>` / `<br>` 做正确 HTML 转义与换行包装；`medium[].type` 常见值为 `PHOTO` / `VIDEO` / `AUDIO`；开发时以目标站点实际返回字段为准做容错解析。

### 3. UI 与交互
- **瞬间列表页（`MomentListScreen`）**：
  - 关键词搜索、可见性筛选（全部 / 公开 / 私有）与标签筛选胶囊。
  - **卡片式时间流（Card）**：展示作者头像（M3E 表达形裁切）、发布时间、可见性徽章、正文（支持富文本纯化预览/链接高亮）、九宫格/横滑缩略图（`BoxFit.cover` + 点击 `InteractiveViewer` 大图缩放）、标签 Chip、点赞/评论数（如有）、操作菜单（编辑 / 切换公开私有 / 删除）。
  - 右下角高对比 `primary` M3E 扩展 FAB：**发瞬间**。
- **发布/编辑瞬间面板（`MomentComposerSheet`）**：
  - 舒适的多行输入框（自动撑高，保留草稿防误关）。
  - **媒体附加**：直接复用 `AttachmentPickerSheet`（从附件库多选 / 相册选图 / 拍照直传），支持预览、移除与排序。
  - **标签**：选择已有标签或输入新标签回车添加。
  - **可见性切换**：公开（`PUBLIC`）/ 私有（`PRIVATE`）。

---

## 三、模块 2：友情链接管理（`plugin-links`）

### 1. 插件动态探测
- 请求 `GET /apis/core.halo.run/v1alpha1/links?page=1&size=1`（或 `GET /apis/api.link.halo.run/v1alpha1/links/-/count`）；`404` 时静默隐藏仪表盘入口。

### 2. API 契约（`halo-sigs/plugin-links`）

| 功能 | 方法与路径 | 说明 |
| :--- | :--- | :--- |
| 链接列表 | `GET /apis/core.halo.run/v1alpha1/links` | `page`、`size`、`sort`（若支持 `keyword`/`group` 可透传，否则前端配合分组过滤） |
| 链接详情 | `GET /apis/core.halo.run/v1alpha1/links/{name}` | 先 GET 后 PUT 保留版本号 |
| 新增链接 | `POST /apis/core.halo.run/v1alpha1/links` | `apiVersion: core.halo.run/v1alpha1`, `kind: Link` |
| 更新链接 | `PUT /apis/core.halo.run/v1alpha1/links/{name}` | 先 GET 最新完整对象再改字段 |
| 删除链接 | `DELETE /apis/core.halo.run/v1alpha1/links/{name}` | 二次确认 |
| 链接分组列表 | `GET /apis/core.halo.run/v1alpha1/linkgroups`（或 `GET /apis/api.link.halo.run/v1alpha1/linkgroups`） | `metadata.name` → `spec.displayName` |
| 新建/更新/删除分组 | `POST` / `PUT` / `DELETE /apis/core.halo.run/v1alpha1/linkgroups` | 同 CRD 先 GET 后 PUT |

`Link` 核心字段参考（以目标站点实际响应为准）：
```json
{
  "apiVersion": "core.halo.run/v1alpha1",
  "kind": "Link",
  "metadata": { "generateName": "link-" },
  "spec": {
    "displayName": "站点名称",
    "url": "https://example.com",
    "logo": "https://example.com/favicon.ico",
    "description": "一句话简介",
    "priority": 0,
    "groupName": "default"
  }
}
```

### 3. UI 与交互
- **友链管理页（`LinksScreen`）**：
  - 顶部搜索框 + 横向分组筛选（M3E connected button group + 右侧“管理分组”图标按钮）。
  - **列表**：使用 `SegmentedList`（外 `16dp` / 内 `4dp` / 间 `2dp`），左侧显示 Logo（`HaloImage` + M3E 几何形首字占位），标题、简介、域名、分组徽章；点击可在内建浏览器打开对方站点，右侧操作菜单支持**编辑 / 复制链接 / 移动分组 / 删除**。
  - 右下角高对比 `primary` M3E FAB：**添加友链**。
- **新增/编辑友链弹窗（`LinkFormSheet`）**：
  - 名称、URL（校验 `http://`/`https://`）、Logo 地址（支持**直接复用 `AttachmentPickerSheet` 选图**）、简介、所属分组、排序权重 `priority`。
- **友链分组管理弹窗（`LinkGroupSheet`）**：新建、重命名、排序与删除分组。

---

## 四、模块 3：高频“文章设置”原生化（保留 Halo 弹窗兜底）

### 交互入口
编辑器 AppBar 点击“文章设置”按钮时，先弹出流畅的 **原生 M3E `PostSettingsSheet`**：
- 顶部提供一行醒目但克制的快捷按钮：**“打开 Halo 完整设置（含插件扩展项）”** → 依然调用已验证的 `openSettings` Bridge 指令呼出网页原版弹窗，确保任何第三方插件注册的文章元信息都不会丢失！

### 原生面板支持的高频字段
1. **封面图**：缩略预览（`BoxFit.cover`），点击直接复用 **`AttachmentPickerSheet(multiSelect: false, accepts: 'image/*')`**，支持清空封面与粘贴外链。
2. **文章标题 & 别名（`slug`）**：表单校验，保存标题后同步刷新 AppBar 与编辑器标题。
3. **分类（多选）& 标签（多选）**：复用现有 `TaxonomyController` 数据（并带快捷“管理分类/标签”入口）。
4. **摘要（`excerpt`）**：开关 **“自动生成摘要”**；关闭后展示多行自定义摘要输入框。
5. **发布与互动开关**：
   - 置顶（`pinned`）
   - 允许评论（`allowComment`）
   - 可见性（`PUBLIC` 公开 / `INTERNAL` 内部 / `PRIVATE` 私密）
6. **发布时间 / 定时发布（`publishTime`）**：
   - 选择日期与时间（转换为严格 ISO-8601 UTC 字符串，如 `2026-12-31T12:00:00.000Z`，**绝不能传空字符串 `""`**，留空则省略字段或保持原值）。
   - 若为未发布草稿且设置了未来时间，显示清晰“定时发布”提示徽章。
7. **保存逻辑**：
   - `GET /apis/content.halo.run/v1alpha1/posts/{name}` 获取最新完整 `Post` 资源（保留 `metadata.version`、插件 `annotations` 与全部未编辑字段）。
   - 合并修改项后 `PUT /apis/content.halo.run/v1alpha1/posts/{name}`。
   - **重要提示**：若编辑器 WebView 当前已加载该文章，更新标题/设置后可提醒“设置已保存”或按需同步 WebView 标题输入框，避免之后用户在 WebView 内点保存时旧值覆盖新值！

*(注：单页面若也复用此设置面板，可隐藏分类/标签/置顶等文章专属字段。)*

---

## 五、模块 4：评论 & 文章批量操作

参考已实现的附件库多选模式交互，保持全 App 操作手感一致：

### 1. 评论批量操作（`CommentListScreen`）
- **进入方式**：长按任意评论项（或顶栏多选图标按钮）。
- **多选顶栏/底部浮动操作栏**：显示 `已选 N 项`、全选/反选、退出多选，以及：
  - **批量通过**（`approved = true`）
  - **批量隐藏**（`hidden = true`）
  - **批量删除**（二次确认，提示不可恢复）
- **执行策略**：并发控制 `2–3` 条（复用“先 GET 后 PUT”与 `DELETE`），顶部显示 M3E 波浪进度，结束后汇总报告（如“成功 8 条，失败 1 条”），刷新列表与仪表盘待审核计数。

### 2. 文章批量操作（`PostListScreen`）
- **进入方式**：长按任意文章项（或顶栏多选按钮）。
- **正常/筛选模式批量操作**：
  - **批量发布**
  - **批量取消发布**
  - **批量移入回收站**（二次确认）
- **回收站模式批量操作**：
  - **批量恢复**
  - **批量彻底删除**（强确认）
  - 回收站顶栏提供 **“清空回收站”** 按钮（加载当前回收站列表后强确认执行，展示进度与结果汇总）。

---

## 六、模块 5：多站点管理与一键切换

### 关键技术事实（必读，避免踩坑）
- `in_app_webview_flutter` 的 `CookieManager` 由系统 WebView 统一管理，**按域名自动隔离 Cookie**：
  - 在 **不同域名** 之间切换（例如 `https://blog.a.com` ↔ `https://blog.b.com`），双方 `SESSION` 与 `XSRF-TOKEN` 天然互不干扰，切换时无需清空对方登录态！
  - **同域名多账号**在系统 WebView 中共享同一个 Cookie Jar，暂不支持同时保持两个登录态——在 UI 上做清晰提示即可（同 URL 添加时直接提示“该站点已存在，将覆盖登录状态”）。

### 数据模型与存储（`lib/models/halo_site_account.dart`）
- `SavedHaloSite`：
  - `id`（基于规范化 `siteUrl` 生成唯一键）
  - `siteUrl`
  - `username`、`displayName`、`avatar`、`roles`
  - `lastUsedAt`
  - `lastPostName`（**每个站点独立记录**“继续编辑”的文章名！）
- 在 `AuthStorageService` 中维护 `savedSites: List<SavedHaloSite>` 与 `activeSiteId`，兼容升级自 `v0.5.0` 的单站点存储字段（启动时自动迁移为 1 条记录，用户无感升级）。

### UI 与切换流程
- **入口**：
  1. 设置页顶部的“站点管理”分组：**当前站点 + 添加新站点 + 站点切换列表**（M3E `SegmentedList`）。
  2. 仪表盘欢迎卡支持点击切换图标 / 站点域名快速呼出 **`SiteSwitcherSheet`**。
- **切换站点的干净重置（关键！）**：
  - 切换 `activeSiteId` 后，通过 `Key(session.siteUrl)`（或统一控制器重置）**销毁并重建 `HomeShell` 及所有站点级控制器**（仪表盘、文章、评论、附件、单页、分类标签、Moments/Links 探测缓存），杜绝上一个站点的旧数据残留！
  - 切到目标站点后自动调 `fetchCurrentUser()` 校验该域名 Cookie 是否仍有效；若已过期（`401`），仅提示并引导重新登录**当前站点**，不影响其他已保存站点。
  - “移除站点”支持仅从列表移除或同时清理该域名的 WebView Cookie（`CookieManager.deleteCookies(url: WebUri(siteUrl))`）。

---

## 七、推荐目录增量

```text
lib/
  models/
    halo_site_account.dart               # 多站点模型与旧版单站点迁移
    halo_moment.dart                     # Moment / Medium / 可见性模型
    halo_link.dart                       # Link / LinkGroup 模型
    halo_post_settings.dart              # 原生文章设置表单模型
  controllers/
    moment_list_controller.dart
    link_list_controller.dart
    site_manager_controller.dart
  features/
    moments/
      moment_list_screen.dart
      widgets/
        moment_card.dart
        moment_composer_sheet.dart
    links/
      links_screen.dart
      widgets/
        link_form_sheet.dart
        link_group_sheet.dart
    editor/widgets/
      post_settings_sheet.dart           # 高频原生文章设置（含跳回 Halo 弹窗入口）
    sites/
      site_switcher_sheet.dart           # 站点切换与添加面板
```

---

## 八、避坑清单与验收标准

### 避坑提示
1. **插件未安装必须静默降级**：`plugin-moments` 与 `plugin-links` 探测遇到 `404` 绝不弹错误 Toast，仅隐藏入口；切换站点后重新探测。
2. **所有 CRD 更新必须“先 GET 后 PUT”**：`Moment`、`Link`、`LinkGroup`、`Post` 更新时务必保留 `metadata.version`（或 `resourceVersion`）以及插件写入的 `annotations` 与未知字段。
3. **`publishTime` 格式严格校验**：仅提交有效 ISO-8601 UTC 字符串，绝不传空字符串 `""`。
4. **原生文章设置与 WebView 同步**：在 `PostSettingsSheet` 修改标题后，尽量同步更新编辑器 AppBar 标题和 WebView 标题框，避免后续保存被旧 DOM 值覆盖。
5. **切换站点务必重置状态**：通过站点级 `Key` 重建 `HomeShell`，不要让不同站点的列表/探测缓存串台。
6. **移除单个站点时按 URL 删 Cookie**：不要调 `deleteAllCookies()` 把其它已登录站点一并踢下线！
7. **Windows 构建 `errno = 183`**：若遇 `t-rex.css` 已存在，清理 `build\app\intermediates\flutter\debug\flutter_assets` 后重建。

### 验收标准
- [ ] `C:\Users\23710\AppData\Local\flutter\bin\cache\dart-sdk\bin\dart.exe analyze` **0 错误 0 警告**。
- [ ] `C:\Users\23710\AppData\Local\flutter\bin\flutter.bat test` 全部通过（补充 `Moment`、`Link`、`SavedHaloSite` 迁移、批量操作控制器与 `PostSettings` 序列化测试）。
- [ ] `C:\Users\23710\AppData\Local\flutter\bin\flutter.bat build apk --debug` 构建成功。
- [ ] **Moments**：装有 `plugin-moments` 的站点可见入口，支持发图文瞬间（直连原生附件库）、编辑、切换可见性、筛选与删除；未装站点自动隐藏。
- [ ] **友链**：装有 `plugin-links` 的站点可见入口，支持友链与分组完整增删改、内建浏览器打开友链与 Logo 选图；未装站点自动隐藏。
- [ ] **原生文章设置**：封面选图、分类/标签、别名、摘要、置顶、允许评论、可见性、定时发布均能正确回写 Halo，且仍可一键打开 Halo 完整设置弹窗。
- [ ] **批量操作**：评论与文章均支持长按多选、进度提示与结果汇总；回收站支持一键清空。
- [ ] **多站点**：`v0.5.0` 单站点升级无感迁移；可添加/切换不同域名站点且数据完全隔离、互不踢出登录。
- [ ] 更新 `pubspec.yaml` 至 **`0.6.0+6`**（或若完成包名/图标/签名打磨可直接筹备 `v1.0.0`）并同步 `CHANGELOG.md`。
