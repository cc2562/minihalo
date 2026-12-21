# MiniHalo 阶段二开发说明（原生评论管理 + 原生附件库）

> **基线版本**：`v0.2.0+2`（Commit `b9009ee`，阶段一仪表盘 / 文章列表 / 混合编辑器已真机验收通过）  
> **前置规范**：沿用阶段一的 M3E 设计规范（见 [phase1_dev_spec.md](file:///c:/dev/miniHalo/minihalo/docs/phase1_dev_spec.md)）与 WebView Session Cookie 认证机制（**不要**重新引入 PAT）。

---

## 一、阶段二目标与范围

在现有 `HomeShell` 的 `M3ENavigationBar` 中扩展为 **4 个主入口**：

```text
仪表盘  |  文章  |  评论（新增）  |  附件（新增）
```

重点交付两大**纯原生 Flutter** 功能模块：

1. **原生评论管理（`CommentListScreen` + 回复/审核/删除详情面板）**
2. **原生附件库（`AttachmentScreen` + 分组管理 + 多渠道上传 + 详情预览）**

同时打通与现有页面的联动：
- 仪表盘点击“评论数”跳转评论 Tab；点击“待审核评论数”跳转评论 Tab 并自动切换到**待审核**筛选；点击“近期评论”直接打开对应评论详情/回复面板。
- 若存在 `test/` 中实现了 `HaloApi` 接口的假实现（Fake/Mock），记得同步补齐新增接口方法。

---

## 二、技术栈与新增依赖

沿用现有 `material_ui: ^1.13.0`、`material_3_expressive: ^1.2.5`、`dio: ^5.11.1`、`in_app_webview_flutter: ^1.1.0`、`url_launcher: ^6.3.2`、`flutter_svg: ^2.6.0`。

本阶段建议新增（均已核实兼容 Flutter `3.50.2` / Dart `3.14.2`）：

| 依赖 | 建议版本 | 用途 |
| :--- | :--- | :--- |
| `image_picker` | `^1.2.4` | 附件库拍照、相册单选/多选上传图片与视频 |
| `file_picker` | `^13.6.3` | 附件库选择任意文件（文档、音频、压缩包等） |
| `share_plus`（可选） | `^13.3.1` | 附件详情页快捷分享链接或下载信息 |

> Android 提醒：如后续使用 `image_picker` 调起系统相机，按插件文档确认 Android 13+ 行为即可；系统相册与文件选择器无需额外申请全盘存储权限。

---

## 三、M3E 设计与复用约定

1. **严格复用现有组件与工具**
   - `SegmentedList` / `SegmentedListItem`（[segmented_list.dart](file:///c:/dev/miniHalo/minihalo/lib/widgets/segmented_list.dart)）：外角 **`16dp`**、内角 **`4dp`**、项间 **`2dp`**、按压形变。
   - `HaloImage`（[halo_image.dart](file:///c:/dev/miniHalo/minihalo/lib/widgets/halo_image.dart)）：带 Cookie 加载头像、缩略图与大图占位。
   - `AppLoadingView` / `AppErrorView` / `AppEmptyView`（[state_views.dart](file:///c:/dev/miniHalo/minihalo/lib/widgets/state_views.dart)）。
   - `showAppSnack` / `showAppConfirmDialog`（[app_feedback.dart](file:///c:/dev/miniHalo/minihalo/lib/widgets/app_feedback.dart)）。
2. **容器选型（严格遵守 M3E 官方规范）**
   - **评论列表**（同构可扫读集合）→ **M3E Segmented List**。
   - **附件库网格视图**（图片/媒体视觉内容）→ **统一圆角 `12dp` 网格卡片**（带清晰比例裁剪与文件类型角标）。
   - **附件库列表视图**（文件信息扫读）→ **M3E Segmented List**。
   - **存储策略 / 分组 / 审核状态筛选** → 横向胶囊 Chip + Filter BottomSheet。
3. **明暗主题与无障碍**
   - 全程适配浅色 / 深色 / 跟随系统，所有图标按钮配中文 `tooltip`。

---

## 四、推荐目录增量结构

```text
lib/
  app/
    home_shell.dart                     # 扩展为 4 个 Tab：仪表盘 / 文章 / 评论 / 附件
  models/
    halo_comment.dart                   # 完整评论 & 回复模型、查询参数、分页结果
    halo_attachment.dart                # 附件、分组、存储策略、查询参数、分页结果
  services/
    halo_api.dart                       # 扩展评论与附件抽象方法
    halo_api_service.dart               # 实现对应 Dio 请求（复用 Cookie + X-XSRF-TOKEN）
  controllers/
    comment_list_controller.dart
    attachment_controller.dart
  features/
    comments/
      comment_list_screen.dart
      widgets/
        comment_list_item.dart          # M3E Segmented List 项
        comment_detail_sheet.dart       # 评论详情 + 回复列表 + 快捷回复 + 审核/隐藏/删除
        comment_reply_sheet.dart        # 独立回复输入弹窗（支持多行）
    attachments/
      attachment_screen.dart
      widgets/
        attachment_grid_tile.dart       # 统一圆角 12dp 媒体网格项
        attachment_list_item.dart       # M3E Segmented List 文件项
        attachment_detail_sheet.dart    # 大图预览、元数据、复制链接/Markdown/HTML、移动分组、删除
        attachment_upload_sheet.dart    # 选择策略与分组 + 相册/拍照/文件/URL 上传 + 进度条
        attachment_group_sheet.dart     # 新建/重命名/删除附件分组
```

---

## 五、Halo 2.28.1 RESTful API 契约

> 所有请求均复用现有 `HaloApiService` 的 `Cookie` + 写操作 `X-XSRF-TOKEN` 拦截器；发生 `401` 继续触发全局 `onUnauthorized`。  
> **实现前注意**：如某个字段名或筛选参数在 `world.ccrice.com`（Halo `2.28.1`）实际响应中略有差异，以真实返回 JSON 为准做好容错解析（沿用 [json_parse.dart](file:///c:/dev/miniHalo/minihalo/lib/utils/json_parse.dart)）。

### A. 评论管理 API

| 功能 | 方法与路径 | 说明 / 关键参数 |
| :--- | :--- | :--- |
| 评论列表 | `GET /apis/api.console.halo.run/v1alpha1/comments` | `page`、`size`、`keyword`、`sort`（如 `spec.creationTime,desc`）、`approved`（`true`/`false`）、`hidden`（`true`/`false`）、`fieldSelector` / `labelSelector`（按版本实测） |
| 单条评论详情 | `GET /apis/content.halo.run/v1alpha1/comments/{name}` | 用于审核/隐藏前读取最新完整资源对象（保留 `metadata.version` 防并发冲突） |
| **审核通过 / 取消通过 / 隐藏 / 显示** | `PUT /apis/content.halo.run/v1alpha1/comments/{name}` | 更新完整 `Comment` 对象中的 `spec.approved` 与 `spec.hidden` |
| 删除评论 | `DELETE /apis/content.halo.run/v1alpha1/comments/{name}` | 删除评论及其关联回复（须二次确认） |
| 回复评论 | `POST /apis/api.console.halo.run/v1alpha1/comments/{name}/reply` | Body：`{ "raw": "...", "content": "...", "allowNotification": true, "quoteReply": "..." }`（纯文本需做 HTML 转义或按 Halo `raw`/`content` 规范填入） |
| 获取某条评论的回复列表 | `GET /apis/api.console.halo.run/v1alpha1/comments/{name}/reply` 或 `GET /apis/content.halo.run/v1alpha1/replies` | 带 `fieldSelector=spec.commentName={name}`、`page`、`size`（实现时先实测确认 2.28.1 哪条返回 `ListedReply`） |
| 审核 / 隐藏回复 | `PUT /apis/content.halo.run/v1alpha1/replies/{name}` | 同评论，先 GET 最新对象再改 `spec.approved` / `spec.hidden` |
| 删除回复 | `DELETE /apis/content.halo.run/v1alpha1/replies/{name}` | 二次确认 |
| 评论统计（已有） | `GET /apis/api.console.halo.run/v1alpha1/comments`（或统计字段） | 复用阶段一 `fetchCommentStatusCounts()` |

### B. 附件库 API

| 功能 | 方法与路径 | 说明 / 关键参数 |
| :--- | :--- | :--- |
| 附件列表 | `GET /apis/api.console.halo.run/v1alpha1/attachments` | `page`、`size`、`keyword`、`policy`（策略 `name`）、`group`（分组 `name`，未分组传 `ungrouped` 或按 2.28 实测）、`accepts`（如 `image/*`、`video/*`）、`sort`（`metadata.creationTimestamp,desc`） |
| 存储策略列表 | `GET /apis/storage.halo.run/v1alpha1/policies` | 获取 `metadata.name` → `spec.displayName` |
| 附件分组列表 | `GET /apis/storage.halo.run/v1alpha1/groups` | 获取 `metadata.name` → `spec.displayName`（按 `metadata.annotations` 或创建时间排序） |
| 新建分组 | `POST /apis/storage.halo.run/v1alpha1/groups` | `{ "apiVersion": "storage.halo.run/v1alpha1", "kind": "Group", "metadata": { "generateName": "attachment-group-" }, "spec": { "displayName": "..." } }` |
| 重命名分组 | `PUT /apis/storage.halo.run/v1alpha1/groups/{name}` | 先 GET 最新对象，修改 `spec.displayName` 后 PUT |
| 删除分组 | `DELETE /apis/storage.halo.run/v1alpha1/groups/{name}` | 二次确认（提示组内附件通常移至未分组） |
| **本地文件上传** | `POST /apis/api.console.halo.run/v1alpha1/attachments/upload` | `multipart/form-data`：`file`（`MultipartFile`）、`policyName`、`groupName`（可选）；使用 Dio `onSendProgress` 展示真实上传进度 |
| **URL 远程转存** | `POST /apis/api.console.halo.run/v1alpha1/attachments/-/upload-from-url` | `{ "url": "...", "filename": "...", "policyName": "...", "groupName": "..." }` |
| **修改附件信息 / 移动分组** | `PUT /apis/storage.halo.run/v1alpha1/attachments/{name}` | 先 GET 最新对象，修改 `spec.displayName` 或 `spec.groupName` 后 PUT |
| 删除附件 | `DELETE /apis/storage.halo.run/v1alpha1/attachments/{name}` | 二次确认（提示可能会影响已引用该链接的文章） |

---

## 六、功能规格详情

### 模块 1：原生评论管理（`features/comments/`）

1. **筛选与搜索**
   - 顶部搜索框（关键词防抖 `350ms` + 一键清空）。
   - 横向状态胶囊：**全部** / **待审核**（带数量徽章，来自 `fetchCommentStatusCounts`）/ **已通过** / **已隐藏**。
2. **评论列表项（`CommentListItem`，M3E Segmented List）**
   - 头像（`HaloImage` + 首字兜底）、昵称、评论时间（相对时间或 `MM-dd HH:mm`）、状态标签（待审核 / 已通过 / 已隐藏）。
   - 评论正文摘要（纯文本最多 3 行省略，若含引用或图片则显示简短提示）。
   - 来源对象标题（如 `《某篇文章》` 或页面名）、回复数徽章（`replyCount`）。
   - 底部快捷操作条（简洁克制，避免每行堆满按钮）：
     - 若待审核：**通过**（主色轻量按钮）
     - **回复**（打开 `CommentReplySheet`）
     - **更多**（显示/隐藏、查看详情、打开原文章链接、删除）
   - 支持**批量多选审核/删除**？阶段二可设为可选增强（长按进入多选模式），优先保证单条流程丝滑稳定。
3. **评论详情与回复面板（`CommentDetailSheet`）**
   - 完整展示原评论内容、作者信息、邮箱/网址（如有，支持复制）、所属文章标题（点击可跳转预览链接）。
   - 按时间顺序展示该评论下的**所有回复**（支持对每条回复单独**审核 / 隐藏 / 删除 / 引用回复**）。
   - 底部固定快捷回复输入框（键盘避让，发送后立即刷新回复列表与计数）。
   - 发送回复失败时保留草稿文本不清空。
4. **与仪表盘联动**
   - 操作审核/删除/回复后回调刷新 `DashboardController` 的评论统计与近期评论。
   - 仪表盘点击“待审核评论数”可直接切到评论 Tab 并选中 `待审核` 筛选。

---

### 模块 2：原生附件库（`features/attachments/`）

1. **顶部工具栏与多维筛选**
   - 关键词搜索（文件名/显示名防抖 `350ms`）。
   - **视图切换按钮**：网格视图（默认） ↔ 列表视图（M3E Segmented List）。
   - **筛选按钮（Filter Sheet）**：
     - **存储策略**（全部 / 各策略，如本地存储、S3/OSS 等）
     - **附件分组**（全部 / 未分组 / 各自定义分组，底部带**“管理分组”**入口打开 `AttachmentGroupSheet`）
     - **文件类型**（全部 / 图片 / 视频 / 音频 / 文档 / 其他）
     - **排序**（上传时间最新/最早、文件大小、名称）
   - 横向快捷分组胶囊（全部 / 未分组 / 常用分组），方便单手秒切。
2. **网格项（`AttachmentGridTile`，统一圆角 `12dp`）& 列表项（`AttachmentListItem`，M3E Segmented List）**
   - 图片类型（`mediaType` 以 `image/` 开头）：用 `HaloImage` 渲染缩略图（尽量使用 `status.thumbnails` 中小尺寸图节省流量，无则回退 `status.permalink`）。
   - 非图片类型：按 MIME 展示清晰的 M3E 图标容器 + 扩展名角标（视频 / 音频 / PDF / 压缩包 / 文件）。
   - 列表视图同时展示显示名、文件大小（KB/MB）、所属分组、存储策略、上传时间。
   - 滚动到底部自动分页加载更多；支持下拉刷新。
3. **多渠道上传（右下角 M3E FAB `上传` → `AttachmentUploadSheet`）**
   - 上传前可选择目标**存储策略**（默认第一个/站点默认）与**附件分组**（默认当前筛选分组，若为“全部”则默认“未分组”）。
   - 4 种来源：
     - **从相册选择**（`image_picker`，支持多选图片）
     - **拍照上传**（`image_picker` 相机）
     - **选择文件**（`file_picker`，支持多选任意文件）
     - **从 URL 转存**（输入远程文件直链 + 可选文件名）
   - **上传队列与进度**：逐文件或并发（建议并发 2–3）上传，显示每个文件的真实进度条、成功/失败状态，失败项支持单独重试；全部完成后自动刷新列表并提示成功数量。
4. **附件详情与操作（`AttachmentDetailSheet`）**
   - 图片支持**点击全屏缩放预览**（`InteractiveViewer`）；视频/音频/文档展示图标与“在浏览器打开”按钮。
   - 展示完整元数据：显示名（可重命名）、MIME 类型、文件大小、尺寸（如有）、存储策略、所属分组（可快速切换移动分组）、上传时间、永久链接 `permalink`。
   - **一键复制快捷按钮组**：
     - 复制直链（`permalink`）
     - 复制 Markdown（图片 `![name](url)`，其他 `[name](url)`）
     - 复制 HTML（`<img src="url" alt="name">` / `<a href="url">name</a>`）
   - **删除附件**：强确认对话框提示“删除后，已引用该链接的文章图片/文件可能失效”。
5. **分组管理（`AttachmentGroupSheet`）**
   - M3E 分段列表展示所有分组。
   - 支持**新建分组**、**重命名**、**删除**（带二次确认）。
6. **可选加分项（若精力充裕）**
   - **批量多选**：长按附件进入多选模式，支持批量复制链接、批量移动分组、批量删除。
   - **编辑器快捷直传对接**：在后续 `0.3.x` 中可把本阶段封装好的 `AttachmentUploadSheet` 暴露为编辑器“原生选图/上传后直接插入”入口。

---

## 七、注意事项与避坑清单

1. **审核/修改 CRD 资源必须“先 GET 后 PUT”**：Halo 2.x 的 `content.halo.run/v1alpha1/comments/{name}`、`replies/{name}`、`storage.halo.run/v1alpha1/attachments/{name}` 与 `groups/{name}` 使用乐观锁版本号 `metadata.version`，若直接构造精简 JSON PUT 会丢失字段或报 409/400；务必拉取最新完整对象后仅改目标字段再 PUT。
2. **避免 `HaloApi` 破坏现有测试**：向 `abstract class HaloApi` 添加新方法后，记得同步更新 `test/` 目录下的 Fake/Mock 类。
3. **相对路径与缩略图拼接**：Halo 部分本地附件的 `permalink` 或 `thumbnails` 可能是 `/upload/...` 相对路径，务必统一用站点 `siteUrl` 解析为完整 URL（可复用现有 `HaloImage` / URL 规范化逻辑）。
4. **隐私与权限容错**：不同角色账号可能只有文章权限而无评论/附件部分管理权限；遇 `403` 时展示清晰中文提示（不要崩溃或无限重试），避免影响其它 Tab 正常使用。
5. **Cookie 与上传**：`POST .../attachments/upload` 是写操作，必须确认 `Dio` 拦截器同时带上了 `Cookie` 和 `X-XSRF-TOKEN`，且不要手动覆盖 `multipart/form-data` 的 `boundary`（让 Dio 自动生成 `Content-Type`）。
6. **统一导入规范**：全项目保持 `package:material_ui/material_ui.dart`；构建若遇 Windows `t-rex.css errno = 183`，清理 `build\app\intermediates\flutter\debug\flutter_assets` 即可。

---

## 八、建议实施顺序与验收标准

### 实施顺序
1. 新增模型（`halo_comment.dart`、`halo_attachment.dart`）并扩展 `HaloApi` / `HaloApiService`。
2. 扩展 `HomeShell` 为 4 个 Tab（仪表盘 / 文章 / 评论 / 附件）并接入仪表盘评论跳转联动。
3. 实现 **评论管理模块**（列表 → 筛选 → 详情与回复 → 审核/隐藏/删除）并联调 `world.ccrice.com`。
4. 接入 `image_picker` / `file_picker`，实现 **附件库模块**（网格/列表 → 筛选 → 详情/复制/移动/删除 → 分组管理 → 多渠道上传与进度队列）并联调 `world.ccrice.com`。
5. 补充必要的模型/控制器单元测试，更新 `CHANGELOG.md`（建议发布为 `v0.3.0+3`）。

### 验收标准
- [ ] `C:\Users\23710\AppData\Local\flutter\bin\cache\dart-sdk\bin\dart.exe analyze` **0 错误 0 警告**。
- [ ] `C:\Users\23710\AppData\Local\flutter\bin\flutter.bat test` 全部通过。
- [ ] `C:\Users\23710\AppData\Local\flutter\bin\flutter.bat build apk --debug` 构建成功。
- [ ] 底部 4-Tab 导航（仪表盘 / 文章 / 评论 / 附件）切换流畅，未访问的 Tab 懒加载且状态保持。
- [ ] **评论管理**：可筛选全部/待审核/已通过/已隐藏、搜索、展开详情与回复列表、发送回复、审核通过/隐藏/删除，且仪表盘待审核计数联动更新。
- [ ] **附件库**：可切换网格/列表、按存储策略/分组/类型筛选、新建/重命名/删除分组、从相册/拍照/文件/URL 上传并显示真实进度、预览缩放图片、一键复制直链/Markdown/HTML、移动分组与删除附件。
- [ ] 浅色与深色模式下所有新增页面与 BottomSheet 视觉协调、遵循 M3E 规范（列表用分段双圆角，网格用统一圆角卡片）。
