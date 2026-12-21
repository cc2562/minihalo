enum EditorBridgeLayer {
  tiptap('L1 Tiptap'),
  proseMirror('L2 PM'),
  domProxy('L3 DOM'),
  none('未连接');

  const EditorBridgeLayer(this.badgeLabel);
  final String badgeLabel;

  static EditorBridgeLayer fromWire(String? value) {
    switch (value) {
      case 'tiptap':
        return EditorBridgeLayer.tiptap;
      case 'proseMirror':
        return EditorBridgeLayer.proseMirror;
      case 'domProxy':
        return EditorBridgeLayer.domProxy;
      default:
        return EditorBridgeLayer.none;
    }
  }
}

class PluginToolbarItem {
  const PluginToolbarItem({
    required this.id,
    required this.label,
    required this.source,
    this.description = '',
    this.nodeName,
    this.isCustom = false,
  });

  final String id;
  final String label;
  final String source; // 'toolbox' | 'toolbar' | 'command'
  final String description;
  final String? nodeName;
  final bool isCustom;

  factory PluginToolbarItem.fromJson(Map<String, dynamic> json) {
    return PluginToolbarItem(
      id: json['id']?.toString() ?? '',
      label: json['label']?.toString() ?? '',
      source: json['source']?.toString() ?? 'dom',
      description: json['description']?.toString() ?? '',
      nodeName: json['nodeName']?.toString(),
      isCustom: json['isCustom'] == true,
    );
  }
}

class EditorCapabilities {
  const EditorCapabilities({
    this.layer = EditorBridgeLayer.none,
    this.hasTiptap = false,
    this.hasProseMirrorView = false,
    this.hasToolbarDom = false,
    this.hasToolboxDom = false,
    this.schemaNodes = const [],
    this.schemaMarks = const [],
    this.customNodes = const [],
    this.toolbarItems = const [],
    this.extensionNames = const [],
    this.probeNotes = const [],
    this.rawType = '',
  });

  final EditorBridgeLayer layer;
  final bool hasTiptap;
  final bool hasProseMirrorView;
  final bool hasToolbarDom;
  final bool hasToolboxDom;
  final List<String> schemaNodes;
  final List<String> schemaMarks;
  final List<String> customNodes;
  final List<PluginToolbarItem> toolbarItems;
  final List<String> extensionNames;
  final List<String> probeNotes;
  final String rawType;

  factory EditorCapabilities.fromJson(Map<String, dynamic> json) {
    List<String> stringList(String key) {
      final raw = json[key];
      if (raw is List) {
        return raw.map((e) => e.toString()).toList(growable: false);
      }
      return const [];
    }

    final rawItems = json['toolbarItems'];
    final items = rawItems is List
        ? rawItems
              .whereType<Map>()
              .map(
                (e) => PluginToolbarItem.fromJson(Map<String, dynamic>.from(e)),
              )
              .where((item) => item.id.isNotEmpty && item.label.isNotEmpty)
              .toList(growable: false)
        : const <PluginToolbarItem>[];

    return EditorCapabilities(
      layer: EditorBridgeLayer.fromWire(json['layer']?.toString()),
      hasTiptap: json['hasTiptap'] == true,
      hasProseMirrorView: json['hasProseMirrorView'] == true,
      hasToolbarDom: json['hasToolbarDom'] == true,
      hasToolboxDom: json['hasToolboxDom'] == true,
      schemaNodes: stringList('schemaNodes'),
      schemaMarks: stringList('schemaMarks'),
      customNodes: stringList('customNodes'),
      toolbarItems: items,
      extensionNames: stringList('extensionNames'),
      probeNotes: stringList('probeNotes'),
      rawType: json['rawType']?.toString() ?? '',
    );
  }
}

class EditorActiveState {
  const EditorActiveState({
    this.headingLevel = 0,
    this.bold = false,
    this.italic = false,
    this.strike = false,
    this.underline = false,
    this.code = false,
    this.blockquote = false,
    this.bulletList = false,
    this.orderedList = false,
    this.taskList = false,
    this.codeBlock = false,
    this.highlight = false,
    this.subscript = false,
    this.superscript = false,
    this.linkHref = '',
    this.textAlign = 'left',
    this.selectionText = '',
    this.changeRevision = 0,
    this.activeNodeName = '',
    this.postTitle = '',
    this.canUndo = false,
    this.canRedo = false,
    this.selectionLength = 0,
    this.hasFocus = false,
    this.isDirty = false,
    this.lastCommandLatencyMs,
    this.lastCommandName = '',
    this.lastCommandLayer = '',
  });

  final int headingLevel;
  final bool bold;
  final bool italic;
  final bool strike;
  final bool underline;
  final bool code;
  final bool blockquote;
  final bool bulletList;
  final bool orderedList;
  final bool taskList;
  final bool codeBlock;
  final bool highlight;
  final bool subscript;
  final bool superscript;
  final String linkHref;
  final String textAlign;
  final String selectionText;
  final int changeRevision;
  final String activeNodeName;
  final String postTitle;
  final bool canUndo;
  final bool canRedo;
  final int selectionLength;
  final bool hasFocus;
  final bool isDirty;
  final int? lastCommandLatencyMs;
  final String lastCommandName;
  final String lastCommandLayer;

  EditorActiveState copyWith({
    bool? isDirty,
    int? changeRevision,
    int? headingLevel,
    bool? highlight,
    bool? subscript,
    bool? superscript,
    String? linkHref,
    String? textAlign,
  }) {
    return EditorActiveState(
      headingLevel: headingLevel ?? this.headingLevel,
      bold: bold,
      italic: italic,
      strike: strike,
      underline: underline,
      code: code,
      blockquote: blockquote,
      bulletList: bulletList,
      orderedList: orderedList,
      taskList: taskList,
      codeBlock: codeBlock,
      highlight: highlight ?? this.highlight,
      subscript: subscript ?? this.subscript,
      superscript: superscript ?? this.superscript,
      linkHref: linkHref ?? this.linkHref,
      textAlign: textAlign ?? this.textAlign,
      selectionText: selectionText,
      changeRevision: changeRevision ?? this.changeRevision,
      activeNodeName: activeNodeName,
      postTitle: postTitle,
      canUndo: canUndo,
      canRedo: canRedo,
      selectionLength: selectionLength,
      hasFocus: hasFocus,
      isDirty: isDirty ?? this.isDirty,
      lastCommandLatencyMs: lastCommandLatencyMs,
      lastCommandName: lastCommandName,
      lastCommandLayer: lastCommandLayer,
    );
  }

  factory EditorActiveState.fromJson(
    Map<String, dynamic> json, {
    int? previousLatencyMs,
    String previousCommandName = '',
    String previousCommandLayer = '',
  }) {
    final rawHeading = json['headingLevel'];
    final heading = rawHeading is num ? rawHeading.toInt() : 0;
    final rawSelection = json['selectionLength'];
    final rawLatency = json['lastCommandLatencyMs'];
    final rawRevision = json['changeRevision'];

    return EditorActiveState(
      headingLevel: heading,
      bold: json['bold'] == true,
      italic: json['italic'] == true,
      strike: json['strike'] == true,
      underline: json['underline'] == true,
      code: json['code'] == true,
      blockquote: json['blockquote'] == true,
      bulletList: json['bulletList'] == true,
      orderedList: json['orderedList'] == true,
      taskList: json['taskList'] == true,
      codeBlock: json['codeBlock'] == true,
      highlight: json['highlight'] == true,
      subscript: json['subscript'] == true,
      superscript: json['superscript'] == true,
      linkHref: json['linkHref']?.toString() ?? '',
      textAlign: json['textAlign']?.toString() ?? 'left',
      selectionText: json['selectionText']?.toString() ?? '',
      changeRevision: rawRevision is num ? rawRevision.toInt() : 0,
      activeNodeName: json['activeNodeName']?.toString() ?? '',
      postTitle: json['postTitle']?.toString() ?? '',
      canUndo: json['canUndo'] == true,
      canRedo: json['canRedo'] == true,
      selectionLength: rawSelection is num ? rawSelection.toInt() : 0,
      hasFocus: json['hasFocus'] == true,
      isDirty: json['isDirty'] == true,
      lastCommandLatencyMs: rawLatency is num
          ? rawLatency.toInt()
          : previousLatencyMs,
      lastCommandName:
          json['lastCommandName']?.toString() ?? previousCommandName,
      lastCommandLayer:
          json['lastCommandLayer']?.toString() ?? previousCommandLayer,
    );
  }
}

class BridgeLogEntry {
  const BridgeLogEntry({
    required this.timestamp,
    required this.level,
    required this.message,
  });

  final DateTime timestamp;
  final String level; // 'info' | 'warn' | 'error' | 'cmd'
  final String message;
}

class BubbleMenuAction {
  const BubbleMenuAction({
    required this.id,
    required this.label,
    this.iconSvg = '',
    this.active = false,
    this.danger = false,
    this.tooltip = '',
  });

  final String id;
  final String label;
  final String iconSvg;
  final bool active;
  final bool danger;
  final String tooltip;

  String get signature =>
      '$id|$label|${iconSvg.length}:${iconSvg.hashCode}|$active|$danger';

  factory BubbleMenuAction.fromJson(Map<String, dynamic> json) {
    return BubbleMenuAction(
      id: json['id']?.toString() ?? '',
      label: json['label']?.toString() ?? '',
      iconSvg: json['iconSvg']?.toString() ?? '',
      active: json['active'] == true,
      danger: json['danger'] == true,
      tooltip: json['tooltip']?.toString() ?? '',
    );
  }
}
