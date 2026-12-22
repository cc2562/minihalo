/* MiniHalo 3-Layer Progressive JS Bridge for Halo 2.28.x Console Editor
 *
 * Layer 1 (tiptap):       Direct Tiptap Editor instance (if exposed via DOM/Vue)
 * Layer 2 (proseMirror):  Direct ProseMirror EditorView via .ProseMirror.pmViewDesc.view
 *                         (always present in production builds; exposes full schema.nodes & marks,
 *                          including all third-party plugin nodes like dpCallout/infoCard/photoWall/stackedGallery)
 * Layer 3 (domProxy):     Proxies Halo Console's own hidden toolbar/toolbox/slash menu buttons
 *                         so complex Vue modal actions also work seamlessly.
 */
(function () {
  if (window.__MINIHALO_BRIDGE_INITIALIZED__) {
    return;
  }
  window.__MINIHALO_BRIDGE_INITIALIZED__ = true;

  var CORE_NODES = new Set([
    'doc',
    'paragraph',
    'text',
    'hardBreak',
    'heading',
    'blockquote',
    'bulletList',
    'orderedList',
    'listItem',
    'taskList',
    'taskItem',
    'codeBlock',
    'horizontalRule',
    'image',
    'table',
    'tableRow',
    'tableHeader',
    'tableCell',
    'history',
  ]);

  var HIDDEN_SUB_NODES = new Set([
    'detailsSummary',
    'detailsContent',
    'figureCaption',
    'column',
    'tableRow',
    'tableHeader',
    'tableCell',
    'listItem',
    'taskItem',
  ]);

  var BUILTIN_EXTENSION_NODES = new Set([
    'audio',
    'video',
    'gallery',
    'iframe',
    'details',
    'figure',
    'columns',
  ]);
  var state = {
    stripped: true,
    dark: false,
    tiptapEditor: null,
    pmView: null,
    pmEl: null,
    layer: 'none',
    domButtons: new Map(),
    bubbleButtons: new Map(),
    bubbleScanTimer: null,
    lastBubbleSig: '',
    toolboxItems: [],
    lastCommandName: '',
    lastCommandLayer: '',
    lastCommandLatencyMs: null,
    isDirty: false,
    changeRevision: 0,
    stateTimer: null,
    probeNotes: [],
    observer: null,
    attachedPmEl: null,
    attachedTitleEl: null,
    lastSelectionText: '',
  };

  function postToFlutter(type, data) {
    try {
      if (
        window.flutter_inappwebview &&
        typeof window.flutter_inappwebview.callHandler === 'function'
      ) {
        window.flutter_inappwebview.callHandler('haloBridge', {
          type: type,
          data: data || {},
        });
      }
    } catch (e) {
      // Ignore bridge call errors during early page boot
    }
  }

  function log(level, message) {
    postToFlutter('log', { level: level, message: String(message) });
  }

  function applyDarkMode(enabled) {
    state.dark = !!enabled;
    var html = document.documentElement;
    if (!html) return;
    var theme = state.dark ? 'dark' : 'light';

    // Halo 2.28 drives its design tokens (including --ui-color-surface used by
    // .editor-main and ProseMirror content) from html[data-theme]. The .dark
    // class is kept only for older Halo releases and legacy plugin styles.
    html.dataset.theme = theme;
    html.classList.toggle('minihalo-dark', state.dark);
    html.classList.toggle('dark', state.dark);
    if (html.style) html.style.colorScheme = theme;

    if (window.visualViewport && state.stripped) {
      markDynamicConsoleChrome();
    }
  }

  function markDirtyFromUserInput() {
    state.isDirty = true;
    state.changeRevision += 1;
    scheduleStatePush();
  }

  function applyStrippedMode(enabled) {
    state.stripped = !!enabled;
    var html = document.documentElement;
    if (!html) return;
    if (state.stripped) {
      html.classList.add('minihalo-stripped');
      markDynamicConsoleChrome();
    } else {
      html.classList.remove('minihalo-stripped');
      unmarkDynamicConsoleChrome();
    }
  }

  function unmarkDynamicConsoleChrome() {
    document
      .querySelectorAll(
        '.minihalo-hidden-chrome, .minihalo-hidden-toolbar, .minihalo-hidden-footer, .minihalo-hidden-bottom-nav, .minihalo-docked-bubble'
      )
      .forEach(function (el) {
        el.classList.remove(
          'minihalo-hidden-chrome',
          'minihalo-hidden-toolbar',
          'minihalo-hidden-footer',
          'minihalo-hidden-bottom-nav',
          'minihalo-docked-bubble'
        );
      });
    state.bubbleButtons.clear();
    if (state.lastBubbleSig !== '::') {
      state.lastBubbleSig = '::';
      postToFlutter('bubbleMenu', { context: '', actions: [] });
    }
  }

  function isInsideOverlay(el) {
    return !!(
      el &&
      el.closest(
        '[role="dialog"], .modal-wrapper, .modal-content, .v-popper__popper, [data-floating-ui-portal]'
      )
    );
  }

  function hideConsoleMobileBottomNav(pmEl) {
    try {
      var vw = window.innerWidth || document.documentElement.clientWidth || 360;
      var vh = window.innerHeight || document.documentElement.clientHeight || 640;
      var all = document.querySelectorAll('nav, footer, div');
      for (var i = 0; i < all.length; i++) {
        var el = all[i];
        if (!el || el === document.body || el === document.documentElement) continue;
        if (el.contains(pmEl) || pmEl.contains(el) || isInsideOverlay(el)) continue;

        var cs = window.getComputedStyle(el);
        if (cs.position !== 'fixed' && cs.position !== 'sticky') continue;

        var rect = el.getBoundingClientRect();
        if (rect.height < 28 || rect.height > 96) continue;
        if (rect.width < vw * 0.7) continue;
        if (rect.bottom < vh - 12 || rect.top < vh * 0.65) continue;

        var interactiveCount = el.querySelectorAll('a, button').length;
        if (interactiveCount >= 3) {
          el.classList.add('minihalo-hidden-bottom-nav');
        }
      }
    } catch (e) {}
  }

  function markDynamicConsoleChrome() {
    if (!state.stripped) return;
    try {
      var pmEl = document.querySelector('.ProseMirror');
      if (!pmEl) return;

      // Hide Halo Console mobile bottom tab bar (fixed bottom navigation outside editor/modals)
      hideConsoleMobileBottomNav(pmEl);

      // Mark Halo Console's left sidebar (<aside>) if outside editor area
      document.querySelectorAll('aside').forEach(function (aside) {
        if (!aside.contains(pmEl) && !isInsideOverlay(aside) && aside.offsetWidth > 0 && aside.offsetWidth <= 320) {
          aside.classList.add('minihalo-hidden-chrome');
        }
      });

      // Mark Halo's editor top toolbar (contains editor-header / toolbar buttons right above ProseMirror)
      var editorRoot =
        pmEl.closest('.halo-rich-text-editor') ||
        pmEl.closest('[class*="editor"]') ||
        pmEl.parentElement?.parentElement;

      if (editorRoot) {
        var candidates = editorRoot.querySelectorAll(
          '.editor-toolbar, [class*="editor-toolbar"], [class*="editor-header"]'
        );
        candidates.forEach(function (el) {
          if (!el.contains(pmEl)) {
            el.classList.add('minihalo-hidden-toolbar');
          }
        });

        // Also detect Halo 2.28's Tailwind-based toolbar strip above the content wrapper
        var sibling = pmEl.parentElement;
        var depth = 0;
        while (sibling && sibling !== document.body && depth < 5) {
          var prev = sibling.previousElementSibling;
          if (
            prev &&
            prev.tagName !== 'SCRIPT' &&
            prev.tagName !== 'STYLE' &&
            prev.querySelectorAll('button').length >= 4 &&
            !prev.querySelector('input[placeholder*="标题"]')
          ) {
            prev.classList.add('minihalo-hidden-toolbar');
          }
          sibling = sibling.parentElement;
          depth++;
        }
      }

      // Mark top Console page header bar that contains Save/Publish buttons
      document.querySelectorAll('header').forEach(function (header) {
        if (!header.contains(pmEl) && !isInsideOverlay(header) && header.offsetHeight > 0 && header.offsetHeight <= 96) {
          header.classList.add('minihalo-hidden-chrome');
        }
      });
    } catch (e) {
      // Non-fatal styling pass
    }
  }

  function looksLikeTiptapEditor(obj) {
    return (
      obj &&
      typeof obj === 'object' &&
      typeof obj.chain === 'function' &&
      typeof obj.isActive === 'function' &&
      obj.state &&
      obj.view
    );
  }

  function unwrapPotentialEditor(val) {
    if (!val) return null;
    if (looksLikeTiptapEditor(val)) return val;
    if (val && typeof val === 'object' && looksLikeTiptapEditor(val.value)) {
      return val.value;
    }
    return null;
  }

  function probeTiptapEditor(pmEl) {
    var notes = [];
    // 1. Direct DOM properties
    var directCandidates = [
      ['pmEl.editor', pmEl.editor],
      ['pmEl.__tiptapEditor', pmEl.__tiptapEditor],
      ['window.__haloEditor', window.__haloEditor],
      ['window.__HALO_EDITOR__', window.__HALO_EDITOR__],
    ];
    for (var i = 0; i < directCandidates.length; i++) {
      var ed = unwrapPotentialEditor(directCandidates[i][1]);
      if (ed) {
        notes.push('L1 命中 ' + directCandidates[i][0]);
        return { editor: ed, notes: notes };
      }
    }

    // 2. Vue 3 component tree walk (may be stripped in prod builds, safe try/catch)
    var el = pmEl;
    var steps = 0;
    var foundVueInternal = false;
    while (el && steps < 18) {
      var comp = el.__vueParentComponent || el._vueParentComponent;
      if (comp) {
        foundVueInternal = true;
        var cur = comp;
        var compDepth = 0;
        while (cur && compDepth < 20) {
          var bags = [cur.props, cur.setupState, cur.exposed, cur.ctx, cur.data];
          for (var b = 0; b < bags.length; b++) {
            var bag = bags[b];
            if (!bag || typeof bag !== 'object') continue;
            var maybeEditor = unwrapPotentialEditor(bag.editor);
            if (maybeEditor) {
              notes.push('L1 命中 Vue 组件链 (depth=' + compDepth + ')');
              return { editor: maybeEditor, notes: notes };
            }
          }
          cur = cur.parent;
          compDepth++;
        }
      }
      el = el.parentElement;
      steps++;
    }
    notes.push(
      foundVueInternal
        ? 'L1 Vue 内部节点存在但未暴露 editor 实例'
        : 'L1 生产构建已裁剪 __vueParentComponent'
    );
    return { editor: null, notes: notes };
  }

  function probeProseMirrorView(pmEl) {
    if (!pmEl) return null;
    if (pmEl.pmViewDesc && pmEl.pmViewDesc.view) {
      return pmEl.pmViewDesc.view;
    }
    return null;
  }

  function discoverDomToolbarAndToolbox() {
    state.domButtons.clear();
    var items = [];
    var seenLabels = new Set();

    var allButtons = document.querySelectorAll('button');
    var idx = 0;
    allButtons.forEach(function (btn) {
      // Skip buttons inside the ProseMirror document itself (those are NodeView edit buttons)
      if (state.pmEl && state.pmEl.contains(btn)) return;

      var rawLabel =
        btn.getAttribute('aria-label') ||
        btn.getAttribute('title') ||
        (btn.getAttribute('data-tooltip') || '') ||
        (btn.textContent || '').replace(/\s+/g, ' ').trim();

      var label = rawLabel.trim();
      if (!label || label.length > 28) return;
      if (
        label === '收起样式' ||
        label === '样式设置' ||
        label === '删除' ||
        label === '删除区块'
      ) {
        return;
      }

      var id = 'dom_btn_' + idx++;
      state.domButtons.set(id, btn);

      var inToolbar = !!btn.closest('.editor-toolbar, [class*="editor-toolbar"], .minihalo-hidden-toolbar');
      var inHeader = !!btn.closest('header, .page-header, .minihalo-hidden-chrome');

      if (inToolbar && !seenLabels.has('tb:' + label)) {
        seenLabels.add('tb:' + label);
        items.push({
          id: id,
          label: label,
          source: 'toolbar',
          description: '',
          isCustom: false,
        });
      } else if (
        inHeader &&
        /^(保存|发布|Save|Publish|更新|设置|文章设置|Settings?)$/i.test(label)
      ) {
        items.push({
          id: id,
          label: label,
          source: 'header',
          description: 'Console 顶部操作按钮',
          isCustom: false,
        });
      }
    });

    state.toolboxItems = items;
    return items;
  }

  function resolveFriendlyTitle(rawTitle, nodeName) {
    var title = String(rawTitle || '').trim();
    if (title && title.indexOf('editor.extensions.') !== 0) {
      return title;
    }
    var mapped = friendlyNodeLabel(nodeName);
    if (mapped && mapped !== nodeName) {
      return mapped;
    }
    // Extract readable fallback from i18n key suffix if unknown
    if (title.indexOf('.') >= 0) {
      var parts = title.split('.');
      return parts[parts.length - 1] || nodeName;
    }
    return mapped || title || nodeName;
  }

  function extractTiptapToolboxAndCommands(editor) {
    var result = [];
    var seenKeys = new Set();
    if (!editor || !editor.extensionManager) return result;
    try {
      var extensions = editor.extensionManager.extensions || [];
      extensions.forEach(function (ext, idx) {
        if (HIDDEN_SUB_NODES.has(ext.name)) return;
        var opts = ext.options || {};
        var isCustom =
          !CORE_NODES.has(ext.name) && !BUILTIN_EXTENSION_NODES.has(ext.name);

        if (typeof opts.getToolboxItems === 'function') {
          try {
            var tb = opts.getToolboxItems({ editor: editor });
            var arr = Array.isArray(tb) ? tb : tb ? [tb] : [];
            arr.forEach(function (item, subIdx) {
              if (!item || !item.title || typeof item.action !== 'function') return;
              var label = resolveFriendlyTitle(item.title, ext.name);
              var key = ext.name + ':' + label;
              if (seenKeys.has(key)) return;
              seenKeys.add(key);
              var itemId = 'tt_toolbox_' + ext.name + '_' + idx + '_' + subIdx;
              state.domButtons.set(itemId, { __tiptapAction: item.action });
              result.push({
                id: itemId,
                label: label,
                source: 'toolbox',
                description: item.description ? String(item.description) : '',
                nodeName: ext.name,
                isCustom: isCustom,
              });
            });
          } catch (e) {}
        }
        if (typeof opts.getCommandMenuItems === 'function') {
          try {
            var cm = opts.getCommandMenuItems({ editor: editor });
            var cArr = Array.isArray(cm) ? cm : cm ? [cm] : [];
            cArr.forEach(function (item, subIdx) {
              if (!item || !item.title || typeof item.command !== 'function') return;
              var label = resolveFriendlyTitle(item.title, ext.name);
              var key = ext.name + ':' + label;
              if (seenKeys.has(key)) return;
              seenKeys.add(key);
              var itemId = 'tt_cmd_' + ext.name + '_' + idx + '_' + subIdx;
              state.domButtons.set(itemId, {
                __tiptapAction: function () {
                  var sel = editor.state.selection;
                  item.command({
                    editor: editor,
                    range: { from: sel.from, to: sel.to },
                  });
                },
              });
              result.push({
                id: itemId,
                label: label,
                source: 'command',
                description: item.description ? String(item.description) : '',
                nodeName: ext.name,
                isCustom: isCustom,
              });
            });
          } catch (e) {}
        }
      });
    } catch (e) {}
    return result;
  }

  function buildSchemaNodeItems(view) {
    var items = [];
    if (!view || !view.state || !view.state.schema) return items;
    var nodes = Object.keys(view.state.schema.nodes || {});
    nodes.forEach(function (name) {
      if (CORE_NODES.has(name) || HIDDEN_SUB_NODES.has(name)) return;
      var isCustom = !BUILTIN_EXTENSION_NODES.has(name);
      items.push({
        id: 'pm_node_' + name,
        label: friendlyNodeLabel(name),
        source: 'schema',
        description: 'Schema 节点: ' + name,
        nodeName: name,
        isCustom: isCustom,
      });
    });
    return items;
  }

  function friendlyNodeLabel(name) {
    var map = {
      dpCallout: '提示框',
      infoCard: '信息卡片',
      photoWall: '照片墙',
      stackedGallery: '堆叠图片',
      xhhaoContentWidgetBlock: '文章组件（块级）',
      xhhaoContentWidgetInline: '文章组件（行内）',
      xhhaoContentWidgetMenu: '文章组件',
      hyperlinkCard: '超链接卡片',
      hyperlinkInlineCard: '行内链接卡片',
      linguiComponent: '灵羽组件',
      details: '折叠详情',
      columns: '多栏布局',
      column: '栏',
      figure: '图片说明',
      iframe: '内嵌网页',
      video: '视频',
      audio: '音频',
      gallery: '图库',
      emoji: '表情',
      textBox: '文本框',
    };
    return map[name] || name;
  }

  function probeEditor(reason) {
    var pmEl = document.querySelector('.ProseMirror');
    if (!pmEl) {
      state.layer = 'none';
      postToFlutter('status', {
        ready: false,
        reason: reason || 'waiting_prosemirror',
      });
      return false;
    }

    state.pmEl = pmEl;
    applyStrippedMode(state.stripped);
    applyDarkMode(state.dark);

    var notes = [];
    var ttResult = probeTiptapEditor(pmEl);
    notes = notes.concat(ttResult.notes);
    state.tiptapEditor = ttResult.editor;

    var pmView =
      probeProseMirrorView(pmEl) ||
      (state.tiptapEditor && state.tiptapEditor.view) ||
      null;
    state.pmView = pmView;
    if (pmView) {
      notes.push(
        pmEl.pmViewDesc && pmEl.pmViewDesc.view
          ? 'L2 命中 .ProseMirror.pmViewDesc.view'
          : 'L2 通过 Tiptap editor.view 获取 EditorView'
      );
    } else {
      notes.push('L2 未检测到 EditorView');
    }

    var domItems = discoverDomToolbarAndToolbox();
    var hasToolbarDom = domItems.some(function (i) {
      return i.source === 'toolbar';
    });
    var hasToolboxDom = domItems.some(function (i) {
      return i.source === 'toolbox';
    });
    notes.push('L3 发现工具栏/操作 DOM 按钮 ' + domItems.length + ' 个');

    if (state.tiptapEditor) {
      state.layer = 'tiptap';
    } else if (state.pmView) {
      state.layer = 'proseMirror';
    } else if (hasToolbarDom) {
      state.layer = 'domProxy';
    } else {
      state.layer = 'none';
    }

    var schemaNodes = [];
    var schemaMarks = [];
    var customNodes = [];
    var extensionNames = [];
    var schemaSource =
      (state.tiptapEditor && state.tiptapEditor.state && state.tiptapEditor.state.schema) ||
      (pmView && pmView.state && pmView.state.schema) ||
      null;
    if (schemaSource) {
      schemaNodes = Object.keys(schemaSource.nodes || {});
      schemaMarks = Object.keys(schemaSource.marks || {});
      customNodes = schemaNodes.filter(function (n) {
        return !CORE_NODES.has(n);
      });
    }
    if (state.tiptapEditor && state.tiptapEditor.extensionManager) {
      extensionNames = (state.tiptapEditor.extensionManager.extensions || []).map(
        function (ext) {
          return ext.name;
        }
      );
    }

    var mergedItems = [];
    var tiptapToolbox = extractTiptapToolboxAndCommands(state.tiptapEditor);
    mergedItems = mergedItems.concat(tiptapToolbox);
    var coveredNodes = new Set(
      tiptapToolbox.map(function (i) {
        return i.nodeName;
      })
    );
    var schemaView = pmView || (state.tiptapEditor && state.tiptapEditor.view) || null;
    if (!schemaView && schemaSource) {
      schemaView = { state: { schema: schemaSource } };
    }
    buildSchemaNodeItems(schemaView).forEach(function (item) {
      if (!coveredNodes.has(item.nodeName)) {
        mergedItems.push(item);
      }
    });
    mergedItems = mergedItems.concat(domItems);

    state.probeNotes = notes;
    attachListeners(pmEl);

    var capabilities = {
      layer: state.layer,
      hasTiptap: !!state.tiptapEditor,
      hasProseMirrorView: !!state.pmView,
      hasToolbarDom: hasToolbarDom,
      hasToolboxDom: hasToolboxDom || tiptapToolbox.length > 0,
      schemaNodes: schemaNodes,
      schemaMarks: schemaMarks,
      customNodes: customNodes,
      extensionNames: extensionNames,
      toolbarItems: mergedItems,
      probeNotes: notes,
      rawType: 'HTML',
    };

    postToFlutter('ready', capabilities);
    pushActiveState();
    log('info', 'Probe 完成: layer=' + state.layer + ', customNodes=' + customNodes.length);
    return true;
  }

  function findTitleInput() {
    var selectors = [
      'input.editor-title',
      'textarea.editor-title',
      'input[placeholder*="标题"]',
      'textarea[placeholder*="标题"]',
      'input[aria-label*="标题"]',
      'textarea[aria-label*="标题"]',
    ];
    for (var i = 0; i < selectors.length; i++) {
      var el = document.querySelector(selectors[i]);
      if (el) return el;
    }
    return null;
  }

  function attachTitleListener() {
    var titleEl = findTitleInput();
    if (!titleEl || titleEl === state.attachedTitleEl) return;
    state.attachedTitleEl = titleEl;
    var onTitleInput = function () {
      markDirtyFromUserInput();
    };
    titleEl.addEventListener('input', onTitleInput);
    titleEl.addEventListener('change', onTitleInput);
  }

  function attachListeners(pmEl) {
    attachTitleListener();
    if (state.attachedPmEl === pmEl) return;
    state.attachedPmEl = pmEl;

    var onChange = function () {
      scheduleStatePush();
    };
    pmEl.addEventListener('input', function () {
      markDirtyFromUserInput();
    });
    pmEl.addEventListener('keyup', onChange);
    pmEl.addEventListener('mouseup', onChange);
    pmEl.addEventListener('focus', onChange);
    pmEl.addEventListener('blur', onChange);
  }

  function scheduleStatePush() {
    if (state.stateTimer) clearTimeout(state.stateTimer);
    state.stateTimer = setTimeout(pushActiveState, 45);
  }

  function readActiveState() {
    var result = {
      headingLevel: 0,
      bold: false,
      italic: false,
      strike: false,
      underline: false,
      code: false,
      blockquote: false,
      bulletList: false,
      orderedList: false,
      taskList: false,
      codeBlock: false,
      highlight: false,
      subscript: false,
      superscript: false,
      linkHref: '',
      textAlign: 'left',
      selectionText: '',
      activeNodeName: '',
      postTitle: '',
      canUndo: false,
      canRedo: false,
      selectionLength: 0,
      hasFocus: false,
      isDirty: state.isDirty,
      changeRevision: state.changeRevision,
      lastCommandLatencyMs: state.lastCommandLatencyMs,
      lastCommandName: state.lastCommandName,
      lastCommandLayer: state.lastCommandLayer,
    };

    var titleInput = findTitleInput();
    if (titleInput && typeof titleInput.value === 'string') {
      result.postTitle = titleInput.value;
    }

    var pmEl = state.pmEl || document.querySelector('.ProseMirror');
    result.hasFocus = !!(
      pmEl &&
      (document.activeElement === pmEl || pmEl.contains(document.activeElement))
    );

    if (state.tiptapEditor) {
      var ed = state.tiptapEditor;
      for (var lvl = 1; lvl <= 6; lvl++) {
        if (ed.isActive('heading', { level: lvl })) {
          result.headingLevel = lvl;
          break;
        }
      }
      result.bold = !!ed.isActive('bold');
      result.italic = !!ed.isActive('italic');
      result.strike = !!ed.isActive('strike');
      result.underline = !!ed.isActive('underline');
      result.code = !!ed.isActive('code');
      result.blockquote = !!ed.isActive('blockquote');
      result.bulletList = !!ed.isActive('bulletList');
      result.orderedList = !!ed.isActive('orderedList');
      result.taskList = !!ed.isActive('taskList');
      result.codeBlock = !!ed.isActive('codeBlock');
      try {
        result.canUndo = !!(ed.can && ed.can().undo && ed.can().undo());
        result.canRedo = !!(ed.can && ed.can().redo && ed.can().redo());
      } catch (e) {}
      try {
        result.highlight = !!ed.isActive('highlight');
        result.subscript = !!ed.isActive('subscript');
        result.superscript = !!ed.isActive('superscript');
        if (ed.isActive('link')) {
          var linkAttrs = ed.getAttributes('link') || {};
          result.linkHref = String(linkAttrs.href || '');
        }
      } catch (e) {}
      if (ed.state && ed.state.selection) {
        var edSel = ed.state.selection;
        var edSelLength = Math.abs(edSel.to - edSel.from);
        result.selectionLength = edSelLength;
        result.activeNodeName = edSel.$from?.parent?.type?.name || '';
        if (!edSel.empty && edSelLength <= 500) {
          try {
            result.selectionText = ed.state.doc.textBetween(
              edSel.from,
              edSel.to,
              ' '
            );
          } catch (e) {}
        }
        try {
          for (var ad = edSel.$from.depth; ad >= 0; ad--) {
            var alignNode = edSel.$from.node(ad);
            if (alignNode && alignNode.attrs && alignNode.attrs.textAlign) {
              result.textAlign = String(alignNode.attrs.textAlign);
              break;
            }
          }
        } catch (e) {}
      }
      return result;
    }

    var view = state.pmView || probeProseMirrorView(pmEl);
    if (view && view.state) {
      state.pmView = view;
      var sel = view.state.selection;
      var $from = sel.$from;
      var selLength = Math.abs(sel.to - sel.from);
      result.selectionLength = selLength;
      result.activeNodeName = $from.parent?.type?.name || '';
      if (!sel.empty && selLength <= 500) {
        try {
          result.selectionText = view.state.doc.textBetween(sel.from, sel.to, ' ');
        } catch (e) {}
      }
      try {
        for (var ad2 = $from.depth; ad2 >= 0; ad2--) {
          var alignNode2 = $from.node(ad2);
          if (alignNode2 && alignNode2.attrs && alignNode2.attrs.textAlign) {
            result.textAlign = String(alignNode2.attrs.textAlign);
            break;
          }
        }
      } catch (e) {}

      for (var d = $from.depth; d >= 0; d--) {
        var node = $from.node(d);
        var typeName = node.type.name;
        if (typeName === 'heading' && result.headingLevel === 0) {
          result.headingLevel = node.attrs.level || 1;
        } else if (typeName === 'blockquote') {
          result.blockquote = true;
        } else if (typeName === 'bulletList') {
          result.bulletList = true;
        } else if (typeName === 'orderedList') {
          result.orderedList = true;
        } else if (typeName === 'taskList') {
          result.taskList = true;
        } else if (typeName === 'codeBlock') {
          result.codeBlock = true;
        }
      }

      var marks = [];
      if (view.state.storedMarks) {
        marks = view.state.storedMarks;
      } else if (sel.empty) {
        marks = $from.marks();
      } else {
        view.state.doc.nodesBetween(sel.from, sel.to, function (node) {
          if (node.isInline && node.marks) {
            node.marks.forEach(function (m) {
              marks.push(m);
            });
          }
        });
      }
      marks.forEach(function (m) {
        var mn = m.type.name;
        if (mn === 'bold' || mn === 'strong') result.bold = true;
        if (mn === 'italic' || mn === 'em') result.italic = true;
        if (mn === 'strike') result.strike = true;
        if (mn === 'underline') result.underline = true;
        if (mn === 'code') result.code = true;
        if (mn === 'highlight') result.highlight = true;
        if (mn === 'subscript') result.subscript = true;
        if (mn === 'superscript') result.superscript = true;
        if (mn === 'link') {
          result.linkHref = String((m.attrs && m.attrs.href) || '');
        }
      });

      // Check history$ plugin state if available
      try {
        var historyPlugin = view.state.plugins.find(function (p) {
          return p.key && String(p.key).indexOf('history') >= 0;
        });
        if (historyPlugin) {
          var hState = historyPlugin.getState(view.state);
          if (hState) {
            result.canUndo = (hState.done && hState.done.eventCount > 0) || false;
            result.canRedo = (hState.undone && hState.undone.eventCount > 0) || false;
          }
        }
      } catch (e) {}
    }

    return result;
  }

  function pushActiveState() {
    if (!document.querySelector('.ProseMirror')) return;
    postToFlutter('stateChanged', readActiveState());
  }

  function focusEditor() {
    var pmEl = state.pmEl || document.querySelector('.ProseMirror');
    if (state.tiptapEditor) {
      state.tiptapEditor.commands.focus();
      return;
    }
    if (state.pmView) {
      state.pmView.focus();
      return;
    }
    if (pmEl) pmEl.focus();
  }

  function toggleMarkPM(view, markNames) {
    var schema = view.state.schema;
    var markType = null;
    for (var i = 0; i < markNames.length; i++) {
      if (schema.marks[markNames[i]]) {
        markType = schema.marks[markNames[i]];
        break;
      }
    }
    if (!markType) return false;
    var sel = view.state.selection;
    var tr = view.state.tr;
    if (sel.empty) {
      var active = markType.isInSet(
        view.state.storedMarks || sel.$from.marks()
      );
      tr = active ? tr.removeStoredMark(markType) : tr.addStoredMark(markType.create());
    } else {
      var hasMark = view.state.doc.rangeHasMark(sel.from, sel.to, markType);
      tr = hasMark
        ? tr.removeMark(sel.from, sel.to, markType)
        : tr.addMark(sel.from, sel.to, markType.create());
    }
    view.dispatch(tr.scrollIntoView());
    view.focus();
    return true;
  }

  function addLinkMarkPM(view, href) {
    var linkType = view.state.schema.marks.link;
    if (!linkType) return false;
    var sel = view.state.selection;
    if (sel.empty) return false;
    var tr = view.state.tr.addMark(sel.from, sel.to, linkType.create({ href: href }));
    view.dispatch(tr.scrollIntoView());
    view.focus();
    return true;
  }

  function removeLinkPM(view) {
    var linkType = view.state.schema.marks.link;
    if (!linkType) return false;
    var sel = view.state.selection;
    if (sel.empty) return false;
    var tr = view.state.tr.removeMark(sel.from, sel.to, linkType);
    view.dispatch(tr.scrollIntoView());
    view.focus();
    return true;
  }

  function replaceWithLinkPM(view, text, href) {
    var schema = view.state.schema;
    var linkType = schema.marks.link;
    if (!linkType) return false;
    var value = String(text || '');
    var target = String(href || '').trim();
    if (!target) return removeLinkPM(view);
    if (!value) return addLinkMarkPM(view, target);
    var sel = view.state.selection;
    var linkNode = schema.text(value, [linkType.create({ href: target })]);
    var tr = view.state.tr.replaceWith(sel.from, sel.to, linkNode);
    view.dispatch(tr.scrollIntoView());
    view.focus();
    return true;
  }

  function setTextAlignPM(view, align) {
    var schema = view.state.schema;
    if (
      !schema.nodes.heading ||
      !('textAlign' in (schema.nodes.heading.attrs || {}))
    ) {
      return false;
    }
    var sel = view.state.selection;
    var $from = sel.$from;
    for (var d = $from.depth; d >= 1; d--) {
      var node = $from.node(d);
      if (!node || !node.attrs || !('textAlign' in node.attrs)) continue;
      var attrs = Object.assign({}, node.attrs);
      attrs.textAlign = align === 'left' ? null : align;
      try {
        view.dispatch(
          view.state.tr
            .setNodeMarkup($from.before(d), null, attrs)
            .scrollIntoView()
        );
        view.focus();
        return true;
      } catch (e) {
        return false;
      }
    }
    return false;
  }

  function clearFormattingPM(view) {
    var schema = view.state.schema;
    var paraType = schema.nodes.paragraph;
    if (!paraType) return false;
    var sel = view.state.selection;
    var targets = [];
    view.state.doc.nodesBetween(sel.from, sel.to, function (node, pos) {
      if (node.isTextblock && node.type.name !== 'paragraph') {
        targets.push({ node: node, pos: pos });
      }
    });
    var tr = view.state.tr.removeMark(sel.from, sel.to);
    targets.forEach(function (entry) {
      try {
        tr.setBlockType(
          entry.pos + 1,
          entry.pos + entry.node.nodeSize - 1,
          paraType
        );
      } catch (e) {}
    });
    view.dispatch(tr.scrollIntoView());
    view.focus();
    return true;
  }

  function setBlockTypePM(view, nodeName, attrs) {
    var nodeType = view.state.schema.nodes[nodeName];
    if (!nodeType) return false;
    var sel = view.state.selection;
    var tr = view.state.tr.setBlockType(sel.from, sel.to, nodeType, attrs || null);
    view.dispatch(tr.scrollIntoView());
    view.focus();
    return true;
  }

  function toggleWrapBlockquotePM(view) {
    var schema = view.state.schema;
    var bqType = schema.nodes.blockquote;
    if (!bqType) return false;
    var sel = view.state.selection;
    var $from = sel.$from;
    for (var d = $from.depth; d >= 0; d--) {
      if ($from.node(d).type === bqType) {
        // Lift out of blockquote
        var range = $from.blockRange(sel.$to);
        if (range) {
          view.dispatch(view.state.tr.lift(range, d - 1).scrollIntoView());
          view.focus();
          return true;
        }
      }
    }
    var wrapRange = $from.blockRange(sel.$to);
    if (!wrapRange) return false;
    var wrapping = wrapRange && [
      { type: bqType, attrs: null },
    ];
    try {
      view.dispatch(view.state.tr.wrap(wrapRange, wrapping).scrollIntoView());
      view.focus();
      return true;
    } catch (e) {
      return false;
    }
  }

  function insertSchemaNodePM(view, nodeName) {
    var schema = view.state.schema;
    var nodeType = schema.nodes[nodeName];
    if (!nodeType) return false;

    var node = null;
    if (nodeName === 'dpCallout') {
      var p = schema.nodes.paragraph ? schema.nodes.paragraph.create() : null;
      node = nodeType.create(
        { color: '#4a86e8', icon: 'info', title: 'Note' },
        p ? [p] : null
      );
    } else if (typeof nodeType.createAndFill === 'function') {
      node = nodeType.createAndFill();
    }
    if (!node) return false;
    var tr = view.state.tr.replaceSelectionWith(node).scrollIntoView();
    view.dispatch(tr);
    view.focus();
    return true;
  }

  function dispatchShortcut(key, shift) {
    var pmEl = state.pmEl || document.querySelector('.ProseMirror');
    if (!pmEl) return false;
    pmEl.focus();
    var ev = new KeyboardEvent('keydown', {
      key: key,
      code: 'Key' + key.toUpperCase(),
      ctrlKey: true,
      shiftKey: !!shift,
      bubbles: true,
      cancelable: true,
    });
    pmEl.dispatchEvent(ev);
    return true;
  }

  function findAndClickSettingsButton() {
    var pmEl = state.pmEl || document.querySelector('.ProseMirror');
    var patterns = [/^文章设置$/, /^页面设置$/, /^设置$/, /^Settings?$/i, /文章设置/, /页面设置/, /setting/i];
    var headerBtns = [];

    // 1. Prefer buttons in header / hidden chrome (where Halo PostEditor places Setting button)
    var scopes = document.querySelectorAll(
      'header, .page-header, .minihalo-hidden-chrome'
    );
    var candidates = [];
    scopes.forEach(function (scope) {
      scope.querySelectorAll('button').forEach(function (btn) {
        if (pmEl && pmEl.contains(btn)) return;
        if (isInsideOverlay(btn)) return;
        candidates.push(btn);
      });
    });

    // Also include cached DOM buttons as fallback
    state.domButtons.forEach(function (btn) {
      if (!btn || btn.__tiptapAction || !btn.click) return;
      if (candidates.indexOf(btn) === -1) candidates.push(btn);
    });

    for (var i = 0; i < candidates.length; i++) {
      var btn = candidates[i];
      var text = (
        btn.getAttribute('aria-label') ||
        btn.getAttribute('title') ||
        btn.getAttribute('data-tooltip') ||
        btn.textContent ||
        ''
      )
        .replace(/\s+/g, ' ')
        .trim();
      if (text && i < 20) headerBtns.push(text);
      for (var p = 0; p < patterns.length; p++) {
        if (patterns[p].test(text)) {
          btn.click();
          log('info', 'openSettings 命中按钮: "' + text + '"');
          return { ok: true, label: text };
        }
      }
    }

    // 2. Fallback: find button with a gear/settings SVG class inside header next to Save/Publish
    for (var j = 0; j < candidates.length; j++) {
      var gBtn = candidates[j];
      var html = (gBtn.innerHTML || '').toLowerCase();
      if (html.indexOf('setting') >= 0 || html.indexOf('cog') >= 0 || html.indexOf('gear') >= 0) {
        gBtn.click();
        log('info', 'openSettings 命中图标按钮 (svg/class)');
        return { ok: true, label: 'icon-settings' };
      }
    }

    // 3. Fallback: try Halo Console shortcut (none guaranteed, log discovered header labels)
    log('warn', 'openSettings 未找到按钮，顶栏候选: ' + JSON.stringify(headerBtns));
    return { ok: false, candidates: headerBtns };
  }

  function clickDomButtonByLabel(patterns) {
    for (var entry of state.domButtons.entries()) {
      var btn = entry[1];
      if (!btn || btn.__tiptapAction || !btn.click) continue;
      var text = (
        btn.getAttribute('aria-label') ||
        btn.getAttribute('title') ||
        btn.textContent ||
        ''
      )
        .replace(/\s+/g, ' ')
        .trim();
      for (var i = 0; i < patterns.length; i++) {
        if (patterns[i].test(text)) {
          btn.click();
          return true;
        }
      }
    }
    return false;
  }

  function scrollSelectionIntoView() {
    try {
      var sel = window.getSelection();
      if (!sel || sel.rangeCount === 0) return;
      var range = sel.getRangeAt(0);
      var target =
        range.startContainer.nodeType === 1
          ? range.startContainer
          : range.startContainer.parentElement;
      if (target && typeof target.scrollIntoView === 'function') {
        target.scrollIntoView({ behavior: 'smooth', block: 'nearest' });
      }
    } catch (e) {}
  }

  var TOOLBAR_DUPLICATE_PATTERNS = [
    /^(加粗|粗体|bold)$/i,
    /^(斜体|italic)$/i,
    /^(下划线|underline)$/i,
    /^(删除线|strike|strikethrough)$/i,
    /^(高亮|highlight)$/i,
    /^(行内代码|代码|code)$/i,
    /^(引用|blockquote|quote)$/i,
    /^(代码块|code\s*block)$/i,
    /^(无序列表|bullet\s*list)$/i,
    /^(有序列表|ordered\s*list)$/i,
    /^(任务列表|task\s*list)$/i,
    /^(撤销|undo)$/i,
    /^(重做|恢复|redo)$/i,
    /^(清除格式|clear\s*format)/i,
    /^(上标|superscript)$/i,
    /^(下标|subscript)$/i,
    /^(文本类型|正文|paragraph)$/i,
  ];

  function cleanBubbleLabel(raw) {
    return String(raw || '')
      .replace(/\s+/g, ' ')
      .replace(/[,，]\s*(Ctrl|Cmd|Alt|Shift)\+.*$/i, '')
      .replace(/\s*\((Ctrl|Cmd|Alt|Shift)\+[^)]*\)\s*$/i, '')
      .trim();
  }

  function extractButtonSvg(btn) {
    try {
      var svg = btn && btn.querySelector ? btn.querySelector('svg') : null;
      if (!svg) return '';
      var clone = svg.cloneNode(true);

      // Inline <use href="#id"> references from SVG sprite sheets when present
      var uses = clone.querySelectorAll('use');
      for (var u = 0; u < uses.length; u++) {
        var useEl = uses[u];
        var href =
          useEl.getAttribute('href') || useEl.getAttribute('xlink:href') || '';
        if (href && href.charAt(0) === '#') {
          var sym = document.getElementById(href.slice(1));
          if (sym) {
            if (!clone.getAttribute('viewBox') && sym.getAttribute('viewBox')) {
              clone.setAttribute('viewBox', sym.getAttribute('viewBox'));
            }
            var frag = document.createDocumentFragment();
            for (var c = 0; c < sym.childNodes.length; c++) {
              frag.appendChild(sym.childNodes[c].cloneNode(true));
            }
            if (useEl.parentNode) {
              useEl.parentNode.replaceChild(frag, useEl);
            }
          }
        }
      }

      if (!clone.getAttribute('xmlns')) {
        clone.setAttribute('xmlns', 'http://www.w3.org/2000/svg');
      }
      if (!clone.getAttribute('viewBox')) {
        var w = parseFloat(svg.getAttribute('width') || '');
        var h = parseFloat(svg.getAttribute('height') || '');
        if (w > 0 && h > 0) {
          clone.setAttribute('viewBox', '0 0 ' + w + ' ' + h);
        } else {
          clone.setAttribute('viewBox', '0 0 24 24');
        }
      }

      // Let Flutter control final size & tint cleanly
      clone.removeAttribute('width');
      clone.removeAttribute('height');
      clone.removeAttribute('class');
      clone.removeAttribute('style');
      Array.prototype.slice.call(clone.attributes).forEach(function (attr) {
        if (
          attr.name.indexOf('data-') === 0 ||
          attr.name.indexOf('aria-') === 0 ||
          attr.name.indexOf('on') === 0
        ) {
          clone.removeAttribute(attr.name);
        }
      });

      // Strip non-visual / unsafe descendants
      clone.querySelectorAll('title, desc, script').forEach(function (el) {
        if (el.parentNode) el.parentNode.removeChild(el);
      });

      var markup = clone.outerHTML || '';
      if (!markup || markup.length > 8192) return '';
      return markup.replace(/currentColor/gi, '#000000');
    } catch (e) {
      return '';
    }
  }

  function inferBubbleIconLabel(btn, idx) {
    return '操作' + (idx + 1);
  }

  function isDuplicateToolbarLabel(label) {
    for (var i = 0; i < TOOLBAR_DUPLICATE_PATTERNS.length; i++) {
      if (TOOLBAR_DUPLICATE_PATTERNS[i].test(label)) return true;
    }
    return false;
  }

  function isLikelyHaloBubbleMenu(root, pmEl) {
    if (!root || root === document.body || root === document.documentElement) return false;
    if (pmEl && (pmEl.contains(root) || root.contains(pmEl))) return false;
    if (root.closest('[role="dialog"], .modal-wrapper, .modal-content')) return false;

    // Exclude slash command menus & vertical list popovers
    var classStr = (root.className && typeof root.className === 'string' ? root.className : '').toLowerCase();
    if (/command|slash|dropdown|autocomplete|mention/.test(classStr)) return false;
    if (root.querySelector('[class*="command-menu"], [class*="command-item"], [class*="slash"]')) return false;

    // Never hide a popup while it hosts an active text input/select (e.g. inline link URL input)
    if (root.querySelector('input, textarea, select')) return false;

    var cs = window.getComputedStyle(root);
    if (cs.display === 'none' || cs.visibility === 'hidden' || Number(cs.opacity || '1') === 0) {
      // Allow re-checking already-docked bubble nodes
      if (!root.classList.contains('minihalo-docked-bubble')) return false;
    }
    if (root.getAttribute('aria-hidden') === 'true') return false;

    var buttons = root.querySelectorAll('button, [role="button"]');
    if (buttons.length === 0) return false;

    var hasExplicitBubbleClass =
      /bubble/.test(classStr) ||
      !!root.querySelector('.bubble-menu, [class*="bubble-menu"], [class*="BubbleMenu"]');

    if (hasExplicitBubbleClass) return true;

    // For generic Tippy roots, require a compact horizontal toolbar shape
    if (root.hasAttribute('data-tippy-root') && buttons.length >= 2) {
      var box = root.querySelector('.tippy-box') || root;
      if (root.classList.contains('minihalo-docked-bubble')) return true;
      var rect = box.getBoundingClientRect();
      if (rect.width >= 60 && rect.height > 0 && rect.height <= 76 && rect.width >= rect.height * 1.3) {
        return true;
      }
    }
    return false;
  }

  function resolveBubbleContextLabel() {
    var st = readActiveState();
    if (st.linkHref) return '链接';
    var nodeName = st.activeNodeName || '';
    if (!nodeName || nodeName === 'paragraph' || nodeName === 'text' || nodeName === 'heading') {
      return st.selectionLength > 0 ? '选区' : '';
    }
    var mapped = friendlyNodeLabel(nodeName);
    return mapped === nodeName ? '' : mapped;
  }

  function scanAndDockBubbleMenu() {
    if (!state.stripped) return;
    var pmEl = state.pmEl || document.querySelector('.ProseMirror');
    if (!pmEl) return;

    var candidates = document.querySelectorAll(
      '.bubble-menu, [class*="bubble-menu"], [class*="BubbleMenu"], [data-tippy-root]'
    );
    var activeRoots = [];
    for (var i = 0; i < candidates.length; i++) {
      var el = candidates[i];
      if (!isLikelyHaloBubbleMenu(el, pmEl)) continue;
      // Prefer outermost tippy root so the Tippy wrapper/arrow is also hidden cleanly
      var tippyRoot = el.closest('[data-tippy-root]');
      var root = tippyRoot && !tippyRoot.contains(pmEl) ? tippyRoot : el;
      if (activeRoots.indexOf(root) === -1) {
        activeRoots.push(root);
      }
    }

    // Release any previously docked root that is no longer active
    document.querySelectorAll('.minihalo-docked-bubble').forEach(function (prev) {
      if (activeRoots.indexOf(prev) === -1) {
        prev.classList.remove('minihalo-docked-bubble');
      }
    });

    state.bubbleButtons.clear();
    var actions = [];
    var seen = new Set();
    var st = readActiveState();
    var isPlainTextSelection =
      st.selectionLength > 0 &&
      !st.linkHref &&
      (!st.activeNodeName ||
        st.activeNodeName === 'paragraph' ||
        st.activeNodeName === 'heading' ||
        st.activeNodeName === 'text');

    var btnIdx = 0;
    activeRoots.forEach(function (root) {
      root.classList.add('minihalo-docked-bubble');
      var btns = root.querySelectorAll('button, [role="button"]');
      btns.forEach(function (btn) {
        if (btn.disabled || btn.getAttribute('aria-disabled') === 'true') return;
        var rawLabel =
          btn.getAttribute('aria-label') ||
          btn.getAttribute('title') ||
          btn.getAttribute('data-tooltip') ||
          btn.getAttribute('data-title') ||
          btn.textContent ||
          (btn.parentElement &&
            (btn.parentElement.getAttribute('title') ||
              btn.parentElement.getAttribute('aria-label'))) ||
          '';
        var label = cleanBubbleLabel(rawLabel);
        if (!label || label.length > 18) {
          label = inferBubbleIconLabel(btn, btnIdx);
        }
        if (isPlainTextSelection && isDuplicateToolbarLabel(label)) {
          return;
        }
        if (seen.has(label)) return;
        seen.add(label);

        var id = 'bm_btn_' + btnIdx++;
        state.bubbleButtons.set(id, btn);

        var cls = (btn.className && typeof btn.className === 'string' ? btn.className : '').toLowerCase();
        var active =
          btn.getAttribute('aria-pressed') === 'true' ||
          btn.getAttribute('data-active') === 'true' ||
          /\b(is-active|active)\b/.test(cls);
        var danger = /删除|移除|delete|remove|trash/.test(label.toLowerCase()) || /danger|error|text-red/.test(cls);
        var iconSvg = extractButtonSvg(btn);

        actions.push({
          id: id,
          label: label,
          iconSvg: iconSvg,
          active: active,
          danger: danger,
          tooltip: label,
        });
      });
    });

    var contextLabel = actions.length > 0 ? resolveBubbleContextLabel() : '';
    var sig =
      contextLabel +
      '::' +
      actions
        .map(function (a) {
          return a.id + '|' + a.label + '|' + a.active + '|' + a.danger;
        })
        .join(',');

    if (sig !== state.lastBubbleSig) {
      state.lastBubbleSig = sig;
      if (actions.length > 0) {
        log(
          'info',
          'bubbleMenu[' +
            contextLabel +
            ']: ' +
            actions
              .map(function (a) {
                return a.label + (a.iconSvg ? '(svg)' : '(text)');
              })
              .join(', ')
        );
      }
      postToFlutter('bubbleMenu', {
        context: contextLabel,
        actions: actions,
      });
    }
  }

  function scheduleBubbleScan(delayMs) {
    if (state.bubbleScanTimer) clearTimeout(state.bubbleScanTimer);
    state.bubbleScanTimer = setTimeout(scanAndDockBubbleMenu, delayMs || 60);
  }

  function execCommand(command, payload) {
    var t0 = performance.now();
    payload = payload || {};
    var ok = false;
    var usedLayer = 'none';

    try {
      var ed = state.tiptapEditor;
      var view = state.pmView || probeProseMirrorView(state.pmEl || document.querySelector('.ProseMirror'));
      state.pmView = view;

      if (command === 'focus') {
        focusEditor();
        ok = true;
        usedLayer = state.layer;
      } else if (command === 'blur') {
        if (document.activeElement && document.activeElement.blur) {
          document.activeElement.blur();
        }
        ok = true;
        usedLayer = 'dom';
      } else if (command === 'triggerDomItem') {
        var target = state.domButtons.get(payload.id);
        if (target && typeof target.__tiptapAction === 'function') {
          target.__tiptapAction();
          ok = true;
          usedLayer = 'tiptap';
        } else if (target && typeof target.click === 'function') {
          target.click();
          ok = true;
          usedLayer = 'domProxy';
        } else if (String(payload.id || '').startsWith('pm_node_') && view) {
          var nodeName = String(payload.id).replace('pm_node_', '');
          ok = insertSchemaNodePM(view, nodeName);
          usedLayer = 'proseMirror';
        }
      } else if (command === 'triggerBubbleItem') {
        var bmBtn = state.bubbleButtons.get(payload.id);
        if (bmBtn && typeof bmBtn.click === 'function') {
          bmBtn.click();
          ok = true;
          usedLayer = 'domProxy';
          scheduleBubbleScan(90);
          setTimeout(scanAndDockBubbleMenu, 240);
        }
      } else if (command === 'insertImage') {
        // 1. Prefer Halo's own image extension toolbox/command action (opens 上传/附件库/输入链接 card)
        if (ed && ed.extensionManager && Array.isArray(ed.extensionManager.extensions)) {
          var imgExt = ed.extensionManager.extensions.find(function (e) {
            return e && e.name === 'image';
          });
          if (imgExt && imgExt.options) {
            try {
              if (typeof imgExt.options.getToolboxItems === 'function') {
                var tb = imgExt.options.getToolboxItems({ editor: ed });
                var tbList = Array.isArray(tb) ? tb : tb ? [tb] : [];
                if (tbList[0] && typeof tbList[0].action === 'function') {
                  tbList[0].action();
                  ok = true;
                  usedLayer = 'tiptap';
                }
              }
              if (!ok && typeof imgExt.options.getCommandMenuItems === 'function') {
                var cm = imgExt.options.getCommandMenuItems({ editor: ed });
                var cmList = Array.isArray(cm) ? cm : cm ? [cm] : [];
                if (cmList[0] && typeof cmList[0].command === 'function') {
                  var imgSel = ed.state.selection;
                  cmList[0].command({
                    editor: ed,
                    range: { from: imgSel.from, to: imgSel.to },
                  });
                  ok = true;
                  usedLayer = 'tiptap';
                }
              }
            } catch (imgErr) {
              ok = false;
            }
          }
        }
        // 2. Fallback: insert empty Tiptap image node directly
        if (!ok && ed && ed.chain) {
          try {
            ok = ed.chain().focus().insertContent({ type: 'image' }).run();
            if (ok) usedLayer = 'tiptap';
          } catch (imgErr2) {
            ok = false;
          }
        }
        // 3. Fallback: ProseMirror schema node
        if (!ok && view) {
          ok = insertSchemaNodePM(view, 'image');
          if (ok) usedLayer = 'proseMirror';
        }
        // 4. Fallback: Console DOM toolbar button
        if (!ok) {
          ok = clickDomButtonByLabel([/^图片$/, /插入图片/, /^image$/i]);
          if (ok) usedLayer = 'domProxy';
        }
      } else if (command === 'insertMedia') {
        var mediaItems = Array.isArray(payload.items) ? payload.items : [];
        var mediaMode = String(payload.mode || 'single');
        var schemaForMedia =
          (ed && ed.state && ed.state.schema) ||
          (view && view.state.schema) ||
          null;

        if (mediaItems.length > 0 && schemaForMedia) {
          var isGalleryMode =
            (mediaMode === 'stackedGallery' || mediaMode === 'photoWall') &&
            !!schemaForMedia.nodes[mediaMode];

          if (isGalleryMode) {
            var galleryImages = mediaItems
              .map(function (item) {
                var src = String((item && item.url) || '').trim();
                if (!src) return null;
                return {
                  src: src,
                  alt: String((item && item.alt) || ''),
                  caption: String((item && item.caption) || ''),
                };
              })
              .filter(Boolean);
            if (galleryImages.length > 0) {
              if (ed && ed.chain) {
                try {
                  var galleryAttrs = { images: galleryImages };
                  var galleryCmdOk = false;
                  if (
                    mediaMode === 'stackedGallery' &&
                    typeof ed.chain().focus().setStackedGallery === 'function'
                  ) {
                    try {
                      galleryCmdOk = ed
                        .chain()
                        .focus()
                        .setStackedGallery(galleryImages)
                        .run();
                    } catch (galleryCmdErr) {
                      galleryCmdOk = false;
                    }
                  } else if (
                    mediaMode === 'photoWall' &&
                    typeof ed.chain().focus().setPhotoWall === 'function'
                  ) {
                    try {
                      galleryCmdOk = ed
                        .chain()
                        .focus()
                        .setPhotoWall(galleryImages)
                        .run();
                    } catch (galleryCmdErr2) {
                      galleryCmdOk = false;
                    }
                  }
                  if (galleryCmdOk) {
                    ok = true;
                    usedLayer = 'tiptap';
                  } else {
                    ok = ed
                      .chain()
                      .focus()
                      .insertContent({
                        type: mediaMode,
                        attrs: galleryAttrs,
                      })
                      .run();
                    if (ok) usedLayer = 'tiptap';
                  }
                } catch (galleryErr) {
                  ok = false;
                }
              }
              if (!ok && view) {
                try {
                  var galleryNode =
                    schemaForMedia.nodes[mediaMode].createAndFill({
                      images: galleryImages,
                    });
                  if (galleryNode) {
                    view.dispatch(
                      view.state.tr
                        .replaceSelectionWith(galleryNode)
                        .scrollIntoView()
                    );
                    view.focus();
                    ok = true;
                    usedLayer = 'proseMirror';
                  }
                } catch (galleryErr2) {
                  ok = false;
                }
              }
            }
          } else {
            var mediaNodes = [];
            mediaItems.forEach(function (item) {
              if (!item) return;
              var url = String(item.url || '').trim();
              if (!url) return;
              var mediaType = String(item.mediaType || '').toLowerCase();
              var alt = String(item.alt || '');
              var nodeTypeName = '';
              if (mediaType.indexOf('image/') === 0) {
                nodeTypeName = 'image';
              } else if (mediaType.indexOf('video/') === 0) {
                nodeTypeName = 'video';
              } else if (mediaType.indexOf('audio/') === 0) {
                nodeTypeName = 'audio';
              }
              var attrKey = nodeTypeName === 'image' ? 'src' : 'src';
              var mediaNode = null;
              if (nodeTypeName && schemaForMedia.nodes[nodeTypeName]) {
                var mediaAttrs = {};
                mediaAttrs[attrKey] = url;
                if (nodeTypeName === 'image') {
                  mediaAttrs.alt = alt;
                  var caption = String(item.caption || '');
                  if (caption) mediaAttrs.caption = caption;
                }
                mediaNode = { type: nodeTypeName, attrs: mediaAttrs };
              } else {
                var linkText = { type: 'text', text: alt || url };
                if (schemaForMedia.marks && schemaForMedia.marks.link) {
                  linkText.marks = [
                    { type: 'link', attrs: { href: url } },
                  ];
                }
                if (schemaForMedia.nodes.paragraph) {
                  mediaNode = { type: 'paragraph', content: [linkText] };
                } else if (schemaForMedia.nodes.text) {
                  mediaNode = linkText;
                }
              }
              if (mediaNode) mediaNodes.push(mediaNode);
            });

            if (mediaNodes.length > 0) {
              if (ed && ed.chain) {
                try {
                  ok = ed.chain().focus().insertContent(mediaNodes).run();
                  if (ok) usedLayer = 'tiptap';
                } catch (mediaErr) {
                  ok = false;
                }
              }
              if (!ok && view) {
                try {
                  var mediaTr = view.state.tr;
                  mediaNodes.forEach(function (nodeJson) {
                    var created = schemaForMedia.nodeFromJSON(nodeJson);
                    mediaTr.replaceSelectionWith(created);
                  });
                  view.dispatch(mediaTr.scrollIntoView());
                  view.focus();
                  ok = true;
                  usedLayer = 'proseMirror';
                } catch (mediaErr2) {
                  ok = false;
                }
              }
            }
          }
        }
      } else if (command === 'setContent') {
        var newHtml = String(payload.html || '');
        if (ed && ed.commands && typeof ed.commands.setContent === 'function') {
          try {
            ed.commands.setContent(newHtml, false);
            ok = true;
            usedLayer = 'tiptap';
          } catch (contentErr) {
            ok = false;
          }
        }
        if (!ok && view) {
          try {
            if (typeof view.pasteHTML === 'function') {
              view.pasteHTML(newHtml);
            } else {
              var parser = new DOMParser();
              var parsedDoc = parser.parseFromString(newHtml, 'text/html');
              var plainText = parsedDoc.body ? parsedDoc.body.textContent || '' : '';
              var paraType = view.state.schema.nodes.paragraph;
              if (paraType) {
                var content = plainText ? view.state.schema.text(plainText) : null;
                view.dispatch(
                  view.state.tr
                    .replaceSelectionWith(paraType.create(null, content))
                    .scrollIntoView()
                );
              }
            }
            view.focus();
            ok = true;
            usedLayer = 'proseMirror';
          } catch (contentErr2) {
            ok = false;
          }
        }
      } else if (command === 'slash') {
        // Insert a literal "/" at the cursor/selection so Halo's suggestion
        // plugin (char "/") can open the slash-command menu when applicable.
        if (ed) {
          try {
            focusEditor();
            ok = ed.chain().focus().insertContent('/').run();
            if (ok) usedLayer = 'tiptap';
          } catch (slashErr) {
            ok = false;
          }
        }
        if (!ok && view) {
          try {
            var slashSel = view.state.selection;
            view.dispatch(
              view.state.tr
                .insertText('/', slashSel.from, slashSel.to)
                .scrollIntoView()
            );
            view.focus();
            ok = true;
            usedLayer = 'proseMirror';
          } catch (slashErr2) {
            ok = false;
          }
        }
      } else if (command === 'insertNode' && payload.nodeName) {
        if (ed && ed.commands && payload.nodeName === 'dpCallout' && ed.commands.setDpCallout) {
          ok = ed.chain().focus().setDpCallout({}).run();
          usedLayer = 'tiptap';
        } else if (view) {
          ok = insertSchemaNodePM(view, payload.nodeName);
          usedLayer = 'proseMirror';
        }
      } else if (command === 'triggerSave') {
        ok = clickDomButtonByLabel([/^保存$/, /^Save$/i, /保存草稿/]);
        if (!ok) {
          ok = dispatchShortcut('s', false);
        }
        usedLayer = 'domProxy';
        if (ok) state.isDirty = false;
      } else if (command === 'openSettings') {
        var settingsRes = findAndClickSettingsButton();
        ok = settingsRes.ok;
        usedLayer = 'domProxy';
      } else if (command === 'setTitle') {
        var titleEl = findTitleInput();
        if (titleEl) {
          try {
            var nextTitle = String(payload.title == null ? '' : payload.title);
            var wasDirty = state.isDirty;
            var keepRevision = state.changeRevision;
            var proto =
              titleEl.tagName === 'TEXTAREA'
                ? HTMLTextAreaElement.prototype
                : HTMLInputElement.prototype;
            var descriptor = Object.getOwnPropertyDescriptor(proto, 'value');
            if (descriptor && descriptor.set) {
              descriptor.set.call(titleEl, nextTitle);
            } else {
              titleEl.value = nextTitle;
            }
            titleEl.dispatchEvent(new Event('input', { bubbles: true }));
            titleEl.dispatchEvent(new Event('change', { bubbles: true }));
            if (!wasDirty) {
              state.isDirty = false;
              state.changeRevision = keepRevision;
            }
            ok = true;
            usedLayer = 'domProxy';
          } catch (titleErr) {
            ok = false;
          }
        }
      } else if (command === 'setLink' || command === 'unsetLink') {
        var hrefVal = command === 'unsetLink' ? '' : String(payload.href || '').trim();
        var textVal = command === 'unsetLink' ? '' : String(payload.text || '');
        var linkSelection = view ? view.state.selection : null;
        var sameSelectionText = false;
        if (view && textVal && linkSelection && !linkSelection.empty) {
          try {
            sameSelectionText =
              view.state.doc.textBetween(linkSelection.from, linkSelection.to, ' ') === textVal;
          } catch (e) {}
        }
        if (view && textVal && !sameSelectionText) {
          // Editing link text changes document content, so use the ProseMirror transaction directly.
          ok = false;
          usedLayer = 'proseMirror';
        } else if (ed && view && view.state.schema.marks.link) {
          try {
            usedLayer = 'tiptap';
            if (!hrefVal) {
              ok = ed.chain().focus().extendMarkRange('link').unsetLink().run();
            } else {
              ok = ed.chain().focus().extendMarkRange('link').setLink({ href: hrefVal }).run();
            }
          } catch (inner) {
            ok = false;
            usedLayer = 'proseMirror';
          }
        }
      } else if (ed) {
        usedLayer = 'tiptap';
        var ch = ed.chain().focus();
        switch (command) {
          case 'heading':
            var lvl = Number(payload.level || 0);
            ok = lvl > 0 ? ch.toggleHeading({ level: lvl }).run() : ch.setParagraph().run();
            break;
          case 'blockquote':
            ok = ch.toggleBlockquote().run();
            break;
          case 'bold':
            ok = ch.toggleBold().run();
            break;
          case 'italic':
            ok = ch.toggleItalic().run();
            break;
          case 'strike':
            ok = ch.toggleStrike().run();
            break;
          case 'underline':
            ok = ch.toggleUnderline ? ch.toggleUnderline().run() : false;
            break;
          case 'code':
            ok = ch.toggleCode().run();
            break;
          case 'bulletList':
            ok = ch.toggleBulletList().run();
            break;
          case 'orderedList':
            ok = ch.toggleOrderedList().run();
            break;
          case 'taskList':
            ok = ch.toggleTaskList ? ch.toggleTaskList().run() : false;
            break;
          case 'codeBlock':
            ok = ch.toggleCodeBlock().run();
            break;
          case 'horizontalRule':
            ok = ch.setHorizontalRule ? ch.setHorizontalRule().run() : false;
            break;
          case 'undo':
            ok = ch.undo().run();
            break;
          case 'redo':
            ok = ch.redo().run();
            break;
          case 'highlight':
            ok = typeof ch.toggleHighlight === 'function' ? ch.toggleHighlight().run() : false;
            break;
          case 'subscript':
            ok = typeof ch.toggleSubscript === 'function' ? ch.toggleSubscript().run() : false;
            break;
          case 'superscript':
            ok = typeof ch.toggleSuperscript === 'function' ? ch.toggleSuperscript().run() : false;
            break;
          case 'align':
            var alignVal = String(payload.align || 'left');
            ok = typeof ch.setTextAlign === 'function' ? ch.setTextAlign(alignVal).run() : false;
            break;
          case 'clearFormatting':
            ok =
              typeof ch.unsetAllMarks === 'function' && typeof ch.clearNodes === 'function'
                ? ch.unsetAllMarks().clearNodes().run()
                : false;
            break;
          default:
            ok = false;
        }
      }

      // Layer 2 fallback (ProseMirror EditorView direct transaction)
      if (!ok && view) {
        usedLayer = 'proseMirror';
        switch (command) {
          case 'heading':
            var hLevel = Number(payload.level || 0);
            var cur = readActiveState();
            if (hLevel <= 0 || cur.headingLevel === hLevel) {
              ok = setBlockTypePM(view, 'paragraph', null);
            } else {
              ok = setBlockTypePM(view, 'heading', { level: hLevel });
            }
            break;
          case 'blockquote':
            ok = toggleWrapBlockquotePM(view);
            break;
          case 'bold':
            ok = toggleMarkPM(view, ['bold', 'strong']);
            break;
          case 'italic':
            ok = toggleMarkPM(view, ['italic', 'em']);
            break;
          case 'strike':
            ok = toggleMarkPM(view, ['strike']);
            break;
          case 'underline':
            ok = toggleMarkPM(view, ['underline']);
            break;
          case 'code':
            ok = toggleMarkPM(view, ['code']);
            break;
          case 'codeBlock':
            var curState = readActiveState();
            ok = curState.codeBlock
              ? setBlockTypePM(view, 'paragraph', null)
              : setBlockTypePM(view, 'codeBlock', null);
            break;
          case 'horizontalRule':
            ok = insertSchemaNodePM(view, 'horizontalRule');
            break;
          case 'undo':
            ok = dispatchShortcut('z', false);
            break;
          case 'redo':
            ok = dispatchShortcut('z', true);
            break;
          case 'highlight':
            ok = toggleMarkPM(view, ['highlight']);
            break;
          case 'subscript':
            ok = toggleMarkPM(view, ['subscript']);
            break;
          case 'superscript':
            ok = toggleMarkPM(view, ['superscript']);
            break;
          case 'setLink':
            var linkText = String(payload.text || '');
            var linkHref = String(payload.href || '').trim();
            if (linkText) {
              ok = replaceWithLinkPM(view, linkText, linkHref);
            } else if (!linkHref) {
              ok = removeLinkPM(view);
            } else {
              ok = addLinkMarkPM(view, linkHref);
            }
            break;
          case 'unsetLink':
            ok = removeLinkPM(view);
            break;
          case 'align':
            ok = setTextAlignPM(view, String(payload.align || 'left'));
            break;
          case 'clearFormatting':
            ok = clearFormattingPM(view);
            break;
          default:
            ok = false;
        }
      }

      // Layer 3 fallback (DOM Toolbar proxy for lists / plugins / actions)
      if (!ok) {
        usedLayer = 'domProxy';
        var labelMap = {
          bulletList: [/无序列表/, /bullet/i],
          orderedList: [/有序列表/, /ordered/i],
          taskList: [/任务列表/, /task/i],
          blockquote: [/引用/, /quote/i],
          bold: [/粗体/, /加粗/, /bold/i],
          italic: [/斜体/, /italic/i],
          strike: [/删除线/, /strike/i],
          underline: [/下划线/, /underline/i],
          code: [/行内代码/, /^代码$/],
          codeBlock: [/代码块/, /code block/i],
          horizontalRule: [/分割线/, /分隔线/, /horizontal/i],
          insertImage: [/^图片$/, /插入图片/, /^image$/i],
          undo: [/撤销/, /undo/i],
          redo: [/重做/, /redo/i],
        };
        if (labelMap[command]) {
          ok = clickDomButtonByLabel(labelMap[command]);
        }
      }
    } catch (e) {
      log('error', 'exec ' + command + ' 异常: ' + (e.message || e));
    }

    var latency = Math.max(0, Math.round(performance.now() - t0));
    state.lastCommandName = command;
    state.lastCommandLayer = usedLayer;
    state.lastCommandLatencyMs = latency;
    if (
      ok &&
      command !== 'blur' &&
      command !== 'triggerSave' &&
      command !== 'focus' &&
      command !== 'setTitle' &&
      command !== 'openSettings'
    ) {
      state.isDirty = true;
      state.changeRevision += 1;
      scrollSelectionIntoView();
    }

    log('cmd', command + ' -> ' + (ok ? 'OK' : 'FAIL') + ' (' + usedLayer + ', ' + latency + 'ms)');
    scheduleStatePush();
    return { ok: ok, layer: usedLayer, latencyMs: latency };
  }

  function getSnapshot() {
    var html = '';
    if (state.tiptapEditor && typeof state.tiptapEditor.getHTML === 'function') {
      html = state.tiptapEditor.getHTML();
    } else if (state.pmEl) {
      html = state.pmEl.innerHTML;
    } else {
      var pm = document.querySelector('.ProseMirror');
      html = pm ? pm.innerHTML : '';
    }
    return {
      html: html,
      rawType: 'HTML',
      layer: state.layer,
      length: html.length,
      changeRevision: state.changeRevision,
    };
  }

  document.addEventListener('selectionchange', function () {
    if (!state.pmEl) return;
    scheduleStatePush();
    scheduleBubbleScan(90);
  });

  document.addEventListener('touchend', function () {
    if (!state.pmEl) return;
    scheduleBubbleScan(120);
  }, { passive: true });

  if (window.visualViewport) {
    window.visualViewport.addEventListener('resize', function () {
      if (state.stripped) {
        markDynamicConsoleChrome();
      }
      if (document.activeElement && state.pmEl && state.pmEl.contains(document.activeElement)) {
        setTimeout(scrollSelectionIntoView, 120);
      }
    });
  }

  function startObserver() {
    if (state.observer) return;
    var retries = 0;
    var tick = function () {
      if (probeEditor('poll_' + retries)) {
        return;
      }
      retries++;
      if (retries < 40) {
        setTimeout(tick, 400);
      } else {
        log('warn', '超时未检测到 .ProseMirror，请确认已进入文章编辑页面或切换“原样网页”检查登录状态');
      }
    };
    setTimeout(tick, 250);

    state.observer = new MutationObserver(function () {
      var pmNow = document.querySelector('.ProseMirror');
      if (pmNow && pmNow !== state.attachedPmEl) {
        probeEditor('mutation_new_pm');
      }
      attachTitleListener();
      if (state.stripped && state.pmEl) {
        scheduleBubbleScan(60);
      }
    });
    if (document.documentElement) {
      state.observer.observe(document.documentElement, {
        childList: true,
        subtree: true,
      });
    }
  }

  window.haloEditorBridge = {
    probe: function () {
      return probeEditor('manual');
    },
    exec: execCommand,
    getState: readActiveState,
    getSnapshot: getSnapshot,
    setStripped: applyStrippedMode,
    setDark: applyDarkMode,
    markClean: function () {
      state.isDirty = false;
      scheduleStatePush();
    },
  };

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', startObserver);
  } else {
    startObserver();
  }
})();
