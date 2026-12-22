# MiniHalo 阶段三开发说明（附件联动编辑器 + 单页面 + 分类标签 + 防丢自动保存 + 设置页）

> **基线版本**：`v0.3.0+`（含 `[Unreleased]`：内建浏览器、附件多选批量操作、M3E 形变加载/波浪进度条/connected button group、`flutter_svg` 上下文操作条与“/”快捷命令按钮）  
> **认证约定**：全程沿用 WebView Session Cookie + `X-XSRF-TOKEN`（严禁重新引入 PAT）。  
> **UI 规范**：全程使用 `package:material_ui/material_ui.dart` 与 `material_3_expressive`；同构列表用 `SegmentedList`（外 `16dp` / 内 `4dp` / 间 `2dp`），异构模块/网格用统一圆角 `12dp` 卡片；所有站内链接预览统一走现有 `features/browser/` 内建浏览器。

---

## 一、阶段三目标与范围

本阶段聚焦于**打通写作闭环与高频站点内容管理**，共 5 个核心模块：

1. **原生附件库联动编辑器（Picker Mode + `L1 Tiptap` 直插 + Diaspora 多图直插）**
2. **单页面管理（SinglePages，复用现有 `EditorScreen`）**
3. **分类与标签管理（Categories & Tags CRUD）**
4. **编辑器本地草稿防丢 & 可选自动保存**
5. **独立设置页（外观、编辑器偏好、缓存清理、版本/关于、多站点预留）**

> 导航建议：**不要**把底部 `M3ENavigationBar` 挤到 5 个以上！保持现有 **4 Tab（仪表盘 / 文章 / 评论 / 附件）**，将 **单页面**、**分类与标签** 作为仪表盘快捷入口（或文章页右上角入口）进入二级页面，将 **设置页** 放在仪表盘右上角齿轮图标进入。

---

## 二、模块 1：原生附件库联动编辑器

### 目标体验
点击编辑器底部工具栏的**“图片”**按钮时，不再直接丢出一个空白 WebView 图片块，而是弹出原生 M3E 操作菜单：

1. **从附件库选择**（打开复用的 `AttachmentPickerSheet`，支持搜索、分组/策略筛选、**多选**）
2. **从相册上传并插入**（`image_picker` 多选 → 复用阶段二上传服务与波浪进度 → 成功后自动插入）
3. **拍照上传并插入**（`image_picker` 相机 → 同上）
4. **插入空白图片块 / 外链**（保留原 `insertImage` 兜底，兼容粘贴外链）

> **边界原则**：插件区块内部（如 `InfoCardView.vue` 的“从附件库选择”按钮）**不强行劫持** Halo 的 Vue `AttachmentSelectorModal`，继续沿用已完成居中与深色适配的原生网页弹窗，避免脆弱耦合。

### 关键实现点

1. **抽离 `AttachmentPickerSheet`**（放在 `lib/features/attachments/widgets/attachment_picker_sheet.dart`）
   - 复用现有 `AttachmentController`（独立实例，不污染附件 Tab 当前筛选状态）与 `AttachmentGridTile` / `AttachmentListItem` / `AttachmentUploadSheet`。
   - 支持参数：
     - `bool multiSelect`（默认 `true`）
     - `String? accepts`（默认 `'image/*'`，也支持 `'video/*'` / `'audio/*'` / `null` 全部）
     - `String title`（如 `'选择图片'` / `'选择封面'`）
   - 返回值：`Future<List<HaloAttachment>?>`（确认返回选中列表，取消返回 `null`）。
   - 同时保留该组件供后续“原生设置封面”或“分类封面选择”直接复用。

2. **多选图片时的智能插入选项**
   - 仅选 **1 张**：直接插入 `image` 节点。
   - 选中 **2 张及以上**：弹出简短选择框：
     - **逐张插入图片**
     - **插入为堆叠图片（`stackedGallery`）**（仅当 `capabilities.schemaNodes` 含 `stackedGallery` 时显示）
     - **插入为照片墙（`photoWall`）**（仅当 `capabilities.schemaNodes` 含 `photoWall` 时显示）
   - 这样既适配所有 Halo 站点，又为 `plugin-diaspora-blocks` 用户提供极佳的移动端连拍发文体验！

3. **扩展 `halo_editor_bridge.js` 与 `EditorBridgeController`**
   - 新增 `insertMedia` 指令，接收 `{ items: [{ url, alt, mediaType, caption }], mode: 'single' | 'stackedGallery' | 'photoWall' }`：
     - `mode === 'stackedGallery'`：`ed.chain().focus().setStackedGallery(items.map(i => ({ src: i.url, alt: i.alt }))).run()`（回退 `insertContent({ type: 'stackedGallery', attrs: { images: [...] } })`）。
     - `mode === 'photoWall'`：`ed.chain().focus().setPhotoWall(items.map(i => ({ src: i.url, caption: i.caption || i.alt }))).run()`（回退 `insertContent({ type: 'photoWall', attrs: { images: [...] } })`）。
     - 默认逐项插入：
       - `image/*` → `{ type: 'image', attrs: { src, alt } }`
       - `video/*` → `{ type: 'video', attrs: { src } }`
       - `audio/*` → `{ type: 'audio', attrs: { src } }`
       - 其他文件 → `{ type: 'text', text: alt || url, marks: [{ type: 'link', attrs: { href: url } }] }`
     - 完成后触发 `markDirtyFromUserInput()` 并上报 `stateChanged`。
   - Flutter 侧注意把相对路径 `/upload/...` 统一解析为完整站点 URL（或保留 Halo 同源路径，推荐解析为规范化 URL 确保 `alt`/`src` 一致）。

---

## 三、模块 2：单页面管理（SinglePages）

### 复用策略
**不要复制一套新的 `EditorScreen`！** 将现有编辑器抽成支持“编辑目标类型”的通用配置（`EditorTargetType.post` / `EditorTargetType.singlePage`）：

| 维度 | 文章（Post） | 单页面（SinglePage） |
| :--- | :--- | :--- |
| 编辑器 WebView URL | `/console/posts/editor?name={name}` | `/console/single-pages/editor?name={name}` |
| 站内预览 URL | `/preview/posts/{name}` | `/preview/singlepages/{name}` |
| 读取快照 | `GET .../posts/{name}/head-content` | `GET .../singlepages/{name}/head-content` |
| 保存草稿 | `PUT .../posts/{name}/content` | `PUT .../singlepages/{name}/content` |
| 发布/撤回 | `PUT .../posts/{name}/publish` / `unpublish` | `PUT .../singlepages/{name}/publish` / `unpublish` |
| 回收/彻底删除 | `PUT .../posts/{name}/recycle` / `DELETE /apis/content.halo.run/v1alpha1/posts/{name}` | `PUT .../singlepages/{name}/recycle` / `DELETE /apis/content.halo.run/v1alpha1/singlepages/{name}` |

### Halo 2.28.1 单页面 API

| 功能 | 方法与路径 | 说明 |
| :--- | :--- | :--- |
| 列表 | `GET /apis/api.console.halo.run/v1alpha1/singlepages` | 支持 `page`、`size`、`keyword`、`sort`、`publishPhase`、`labelSelector` |
| 新建空白草稿 | `POST /apis/api.console.halo.run/v1alpha1/singlepages` | `spec` 含 `title`/`slug`/`deleted: false`/`publish: false`/`allowComment: true`/`visible: 'PUBLIC'` 等，结构与文章一致 |
| 详情/快照 | `GET /apis/api.console.halo.run/v1alpha1/singlepages/{name}/head-content` | 返还 `raw`/`content`/`rawType`/`snapshotName` |
| 更新正文 | `PUT /apis/api.console.halo.run/v1alpha1/singlepages/{name}/content` | 同文章 |
| 发布 / 取消发布 | `PUT /apis/api.console.halo.run/v1alpha1/singlepages/{name}/publish` / `unpublish` | 同文章 |
| 回收 / 恢复 / 彻底删除 | 同文章规则（开发时以 Halo 2.28.1 实际响应为准做兼容） | 彻底删除须强确认 |

### UI 要求
- 入口：仪表盘快捷操作卡新增**“单页面”**（若 `stats` 含单页数也可展示并点击直达），以及文章 Tab 顶栏更多菜单可切换。
- 页面沿用 `PostListScreen` 的交互风格：搜索框、M3E connected 状态筛选（全部 / 已发布 / 草稿 / 有未发布修改 / 回收站）、`SegmentedList`、内建浏览器预览、右/长按操作菜单、右下角 M3E small extended FAB“新建页面”。

---

## 四、模块 3：分类与标签管理（Categories & Tags）

### 入口与页面
- 入口：仪表盘快捷入口 **“分类与标签”**，以及文章筛选面板（`PostFilterSheet`）中附带 **“管理”** 快捷入口。
- 单页内使用顶部 M3E connected button group（或 TabBar）切换：**分类** | **标签**。

### Halo 2.28.1 CRUD API（Extension API）

> **更新/修改必须遵循“先 GET 最新完整对象 → 仅修改目标字段 → PUT”**，保留 `metadata.version`（或 `resourceVersion`）防止并发冲突。

| 操作 | 分类（`Category`） | 标签（`Tag`） |
| :--- | :--- | :--- |
| 列表 | `GET /apis/content.halo.run/v1alpha1/categories` | `GET /apis/content.halo.run/v1alpha1/tags` |
| 详情 | `GET /apis/content.halo.run/v1alpha1/categories/{name}` | `GET /apis/content.halo.run/v1alpha1/tags/{name}` |
| 新建 | `POST /apis/content.halo.run/v1alpha1/categories` | `POST /apis/content.halo.run/v1alpha1/tags` |
| 更新 | `PUT /apis/content.halo.run/v1alpha1/categories/{name}` | `PUT /apis/content.halo.run/v1alpha1/tags/{name}` |
| 删除 | `DELETE /apis/content.halo.run/v1alpha1/categories/{name}` | `DELETE /apis/content.halo.run/v1alpha1/tags/{name}` |

创建 Payload 参考：
```json
// Category
{
  "apiVersion": "content.halo.run/v1alpha1",
  "kind": "Category",
  "metadata": { "generateName": "category-" },
  "spec": {
    "displayName": "随笔",
    "slug": "essay",
    "description": "",
    "cover": "",
    "priority": 0,
    "hideFromList": false,
    "preventParentPostCascadeQuery": false
  }
}

// Tag
{
  "apiVersion": "content.halo.run/v1alpha1",
  "kind": "Tag",
  "metadata": { "generateName": "tag-" },
  "spec": {
    "displayName": "Flutter",
    "slug": "flutter",
    "color": "#4A86E8",
    "cover": ""
  }
}
```

### UI 功能
- **分类列表**（`SegmentedList`）：展示名称、别名 `slug`、文章数（`status.postCount` 如有）、描述/父子缩进（若有 `parent`）、缩略封面。
  - 新建/编辑 BottomSheet：显示名、别名（留空可提示或按英文/简单规则生成）、父级分类（可选，防止选自己为父级）、描述、**封面选择（直接复用 `AttachmentPickerSheet`！）**、排序权重 `priority`。
- **标签列表**（`SegmentedList`）：展示颜色圆点、名称、别名、文章数（`status.postCount` 如有）。
  - 新建/编辑 BottomSheet：显示名、别名、预设颜色圆盘 + 自定义十六进制色值、**封面选择（复用 `AttachmentPickerSheet`）**。
- 删除前二次确认（提醒“不会删除文章，仅移除关联关系”）；操作成功后通知 `PostListController` 刷新分类/标签映射。

---

## 五、模块 4：编辑器本地草稿防丢 & 自动保存

### 1. 自动保存草稿（默认开启或可配置）
- 在设置页提供开关：**“自动保存草稿”**（默认开启）与防抖间隔（如停顿 `8s` / `15s` / `30s`，默认 `15s`）。
- 仅在 `bridge.isReady && isDirty && !isBusy` 且非后台挂起状态时触发静默保存（复用现有 `EditorController.saveDraft()` 的串行锁与 `changeRevision` 校验）。
- 顶栏副标题温和提示 `自动保存中…` / `已自动保存 23:45`（不弹打扰式 SnackBar；若失败才轻提示“自动保存失败，已保留本地备份”）。

### 2. 本地草稿副本缓存（断网 / 杀进程防丢）
- 建议存储：`shared_preferences` 或应用文档目录下的轻量 JSON 文件（`path_provider`，按 `{siteUrlHash}_{targetType}_{name}.json` 存储）：
  ```json
  {
    "siteUrl": "https://world.ccrice.com",
    "targetType": "post",
    "name": "post-xxx",
    "title": "文章标题",
    "html": "<p>...</p>",
    "baseSnapshot": "snapshot-xxx",
    "savedAt": "2026-12-21T23:45:00Z"
  }
  ```
- **写入时机**：编辑发生变更后防抖 `2s` 写入本地，以及 App 进入 `AppLifecycleState.paused` / `inactive` 时立即刷写一次；**云端保存成功后清理本地备份**（或标记 `synced: true`）。
- **恢复提示**：打开某篇文章/单页时，若发现本地有未同步副本：
  - 弹出提示条或对话框：“发现本地未保存备份（HH:mm），是否恢复？”
  - 选择**恢复**：通过 JS Bridge `setContent`（`editor.commands.setContent(html, false)`，标为 `isDirty = true`）恢复正文，并提示检查后保存。
  - 选择**丢弃**：删除本地副本，继续编辑服务端版本。
- **切忌**：不要静默用本地旧副本覆盖服务端更新！务必让用户确认或比对时间戳/`baseSnapshot`。

---

## 六、模块 5：独立设置页（`SettingsScreen`）

将原本散落在仪表盘顶栏的偏好与工具收拢到一个干净的 M3E 设置页（由仪表盘右上角齿轮进入，使用 `SegmentedList` 分组）：

1. **账号与站点**
   - 当前头像、昵称、角色、站点地址（点击可在内建浏览器打开）。
   - **退出登录**（沿用现有清理逻辑，含确认框）。
   - *多站点切换（预留占位或“即将支持”说明，暂不强行实现全套切换逻辑）*。
2. **外观**
   - 主题模式：**跟随系统 / 浅色 / 深色**（立即生效并持久化）。
3. **编辑器偏好**
   - 自动保存草稿开关 & 保存间隔选择。
   - 默认启用移动端去壳模式（默认开，排查兼容性时可关）。
   - 本地未同步草稿备份数量与**一键清理已同步/过期备份**。
4. **存储与调试**
   - 清理 WebView 页面缓存（**注意：不要清掉 `CookieManager` 登录态！** 仅清资源缓存 `InAppWebViewController.clearAllCache()` 或提供单独“仅清缓存/重置登录”区分）。
   - 开发者诊断开关（默认关闭；或始终保留编辑器内菜单入口）。
5. **关于**
   - App 版本号（如 `0.4.0`）、目标兼容 Halo 版本提示、更新日志/项目说明入口（可选）。

---

## 七、推荐目录增量

```text
lib/
  models/
    editor_target.dart                   # EditorTargetType (post / singlePage) + URL 映射
    halo_local_draft.dart                # 本地草稿备份模型
    halo_taxonomy.dart                   # 扩展 description/cover/color/priority/postCount
  services/
    local_draft_service.dart             # 本地草稿副本读写与清理
    settings_storage_service.dart        # 主题、自动保存开关/间隔、默认去壳等偏好
  controllers/
    single_page_list_controller.dart
    taxonomy_controller.dart
    editor_controller.dart               # 适配 EditorTarget + 自动保存 + 本地备份恢复
  features/
    attachments/widgets/
      attachment_picker_sheet.dart       # 可复用附件选择器（single/multi + accepts）
    single_pages/
      single_page_list_screen.dart
    taxonomy/
      taxonomy_screen.dart
      widgets/
        category_form_sheet.dart
        tag_form_sheet.dart
    editor/widgets/
      media_insert_sheet.dart            # “图片”按钮弹出的原生多渠道菜单
    settings/
      settings_screen.dart
```

---

## 八、避坑清单与验收标准

### 避坑提示
1. **单页面与文章共享 `EditorScreen`**：避免复制出两份 `editor_screen.dart` 导致后续改 Bridge/CSS 要双倍维护。
2. **`AttachmentPickerSheet` 独立控制器**：不要与底部“附件”Tab 共用同一个 `AttachmentController`，以免在编辑器选图时改变附件 Tab 的分组筛选状态。
3. **CRD 更新先 GET 后 PUT**：分类、标签、单页面的更新都要先拉取最新完整 JSON 并保留版本号字段。
4. **清除缓存勿误删 Cookie**：设置页“清理缓存”绝不能调用 `CookieManager.deleteAllCookies()`，否则会把用户踢回登录页。
5. **`HaloApi` 接口变更**：新增单页面与分类/标签 CRUD 方法后，务必同步补齐 `test/` 中的 Fake/Mock 实现。
6. **Windows 增量构建 `errno = 183`**：如遇 `t-rex.css` 已存在，清理 `build\app\intermediates\flutter\debug\flutter_assets` 后重建。

### 验收标准
- [ ] `C:\Users\23710\AppData\Local\flutter\bin\cache\dart-sdk\bin\dart.exe analyze` **0 错误 0 警告**。
- [ ] `C:\Users\23710\AppData\Local\flutter\bin\flutter.bat test` 全部通过（补充 `insertMedia`、`EditorTarget`、本地草稿序列化与分类/标签模型测试）。
- [ ] `C:\Users\23710\AppData\Local\flutter\bin\flutter.bat build apk --debug` 构建成功。
- [ ] 编辑器点击“图片”可原生打开 `AttachmentPickerSheet` 多选插图、拍照/相册直传插图，多图可选择逐张插入或插入为 `photoWall`/`stackedGallery`（站点已装 Diaspora 插件时）。
- [ ] 单页面支持完整列表、搜索、状态筛选、新建、复用 `EditorScreen` 编辑、内建预览、发布/撤回/回收/删除。
- [ ] 分类与标签支持完整增删改（含封面直选原生附件库），变更后文章筛选同步更新。
- [ ] 编辑器自动保存开关与本地草稿备份恢复可正常触发；设置页清缓存不会退出登录。
- [ ] 更新 `pubspec.yaml` 版本至 `0.4.0+4` 并同步 `CHANGELOG.md`。
