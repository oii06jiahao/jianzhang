import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import 'account_icons.dart';
import 'budget_status.dart';
import 'entry_editor.dart';
import 'ledger.dart';
import 'ledger_icons.dart';
import 'page_ui.dart';
import 'statistics.dart';
import 'shared_page.dart';
import 'settings_page.dart';
import 'upstream/scaffold.dart' as upstream;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(const JianzhangApp());
}

class JianzhangApp extends StatelessWidget {
  const JianzhangApp({super.key});

  static final _appearance = Listenable.merge([glassMode, appearanceMode]);

  @override
  Widget build(BuildContext context) {
    prism.ThemeData theme(Brightness brightness) => prism.ThemeData(
      colorScheme: prism.ColorScheme.fromSeed(
        seedColor: const Color(0xFF3167B3),
        brightness: brightness,
        style: prism.ColorStyle.soft,
      ),
    );
    return ListenableBuilder(
      listenable: _appearance,
      builder: (context, _) => prism.PrismApp(
        title: '简账',
        theme: theme(Brightness.light),
        darkTheme: theme(Brightness.dark),
        themeMode: appearanceMode.value.theme,
        locale: const Locale('zh', 'CN'),
        supportedLocales: const [Locale('zh', 'CN')],
        localizationsDelegates: const [
          _PrismChineseDelegate(),
          GlobalWidgetsLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        debugShowCheckedModeBanner: false,
        liquidGlass: glassMode.value.quality,
        builder: (context, child) {
          final size = MediaQuery.sizeOf(context);
          return prism.ViewScope(
            size: size,
            isMobile: size.width < 600,
            child: child!,
          );
        },
        home: const LedgerPage(),
      ),
    );
  }
}

const _pages = ['账本', '统计', 'AA 账单', '设置'];
const _icons = [
  LedgerIcons.book,
  LedgerIcons.stats,
  LedgerIcons.aa,
  LedgerIcons.settings,
];

class LedgerPage extends StatefulWidget {
  const LedgerPage({super.key});

  @override
  State<LedgerPage> createState() => _LedgerPageState();
}

class _LedgerPageState extends State<LedgerPage> with WidgetsBindingObserver {
  final _session = LedgerSession();
  LedgerStorage get _storage => _session.storage;
  final _scaffold = GlobalKey<upstream.ScaffoldState>();
  final _scroll = ScrollController();
  final _drafts = <int?, Record>{};
  Ledger? get _ledger => _session.value;
  String? _loadError;
  var _month = thisMonth;
  var _type = '';
  var _query = '';
  var _editing = false;
  var _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _session.addListener(_updated);
    _session.onImported = _drafts.clear;
    _reload();
    _restoreGlass();
    _restoreAppearance();
  }

  Future<void> _restoreGlass() async {
    try {
      final configured = await _storage.request('getGlass');
      if (mounted) glassMode.value = GlassMode.fromStored(configured['data']);
    } catch (_) {
      // The default is the quality used by the original Flutter pilot.
    }
  }

  Future<void> _restoreAppearance() async {
    try {
      final configured = await _storage.request('getAppearance');
      if (mounted)
        appearanceMode.value = AppearanceMode.fromStored(configured['data']);
    } catch (_) {
      // The app follows the device appearance when the preference is unavailable.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_editing) {
      _reload();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _session.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _updated() {
    if (mounted) setState(() {});
  }

  Future<void> _reload() async {
    try {
      final ledger = await _session.mutate('load');
      if (mounted && ledger != null) setState(() => _loadError = null);
    } catch (error) {
      if (mounted) setState(() => _loadError = errorText(error));
    }
  }

  void _changeFilter(VoidCallback update) {
    setState(update);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Widget _entryTool(BuildContext context, Ledger? ledger) {
    final scheme = prism.Theme.of(context).colorScheme;
    final enabled = ledger != null && !ledger.fault && !_session.busy;
    return Semantics(
      button: true,
      enabled: enabled,
      label: '记一笔',
      child: prism.PressRegion(
        onTap: enabled ? () => _edit(null) : null,
        shape: prism.AppShape.circle,
        fill: enabled ? scheme.primary : scheme.surfaceContainerHighest,
        overlay: prism.PressRegion.pressOverlay,
        child: Center(
          child: GlyphIcon(
            LedgerIcons.plus,
            size: 26,
            color: enabled ? scheme.onPrimary : scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  void _openAbout() {
    _scaffold.currentState?.handleExitSearching();
    Navigator.of(context).push(
      editorRoute<void>(
        context,
        (_) => DetailPage(
          title: '关于简账',
          children: [
            roundedGroup(context, [
              rowAction(
                title: '版本',
                subtitle: 'Flutter 试点',
                leading: const GlyphIcon(LedgerIcons.info, size: 21),
                trailing: const Text('1.28.0'),
              ),
              rowAction(
                title: '账本',
                subtitle: '本机 JSON · 原子写入 · 可导出备份',
                leading: const GlyphIcon(LedgerIcons.receipt, size: 21),
              ),
              rowAction(
                title: '界面组件',
                subtitle: 'prism_ui · GPL-3.0',
                leading: const GlyphIcon(LedgerIcons.grid, size: 21),
              ),
            ]),
            const SizedBox(height: 14),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                '简账把账目保存在本机，不联网、不上传。'
                '导出备份会生成一个 JSON 文件，可在新设备上恢复。',
                style: TextStyle(height: 1.6),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _edit(Record? entry) async {
    final ledger = _ledger;
    if (ledger == null || ledger.fault || _editing || _session.busy) return;
    _scaffold.currentState?.handleExitSearching();
    final id = entry?['id'] as int?;
    setState(() => _editing = true);
    try {
      await Navigator.of(context).push(
        editorRoute<void>(
          context,
          (_) => EntryEditor(
            ledger: ledger,
            storage: _storage,
            entry: entry,
            initialDraft: _drafts[id],
            onDraft: (draft) {
              if (draft == null)
                _drafts.remove(id);
              else
                _drafts[id] = draft;
            },
            onUpdated: (updated) {
              if (mounted) _session.value = updated;
            },
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _editing = false);
    }
  }

  Widget _row(
    Record entry,
    Map<String, String> accounts,
    Map<String, String> categories,
  ) {
    final type = entry['type'] as String;
    final transfer = type == 'transfer';
    final id = entry['id'] as int;
    final note = (entry['note'] as String).trim();
    final category = categories[entry['category']] ?? typeNames[type]!;
    final account = accounts[entry['account']] ?? '';
    final target = accounts[entry['to']];
    final accountId = entry['account'] as String;
    final targetId = entry['to'] as String?;
    final sign = type == 'income'
        ? '+'
        : transfer
        ? ''
        : '−';
    return swipeRemove(
      context,
      key: ValueKey(id),
      remove: _ledger?.fault == true || _editing
          ? null
          : () => removeWithUndo(context, _session, 'remove', id, '已删除'),
      child: prism.PressRegion(
        onTap: () => _edit(entry),
        overlay: prism.PressRegion.focusOverlay,
        child: prism.ListRow(
          leading: GlyphIcon(
            transfer
                ? LedgerIcons.transfer
                : LedgerIcons.category(entry['category'] as String? ?? ''),
            size: 21,
          ),
          title: Text(
            note.isEmpty ? category : note,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerEnd,
                  child: Text(
                    '$sign¥${amountText(entry['cents'] as int)}',
                    maxLines: 1,
                  ),
                ),
              ),
              Semantics(
                label: target == null ? account : '$account 转至 $target',
                child: ExcludeSemantics(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 3,
                    children: [
                      accountIcon(accountId, size: 15),
                      if (transfer && targetId != null && target != null) ...[
                        const GlyphIcon(LedgerIcons.right, size: 10),
                        accountIcon(targetId, size: 15),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _period(Ledger? ledger) {
    final months = <String>{thisMonth, if (_month.isNotEmpty) _month};
    final now = DateTime.now();
    for (var n = 1; n < 12; n++) {
      months.add(dateKey(DateTime(now.year, now.month - n)).substring(0, 7));
    }
    for (final entry in ledger?.rows('entries') ?? <Record>[]) {
      months.add((entry['date'] as String).substring(0, 7));
    }
    final ordered = months.toList()..sort((a, b) => b.compareTo(a));
    return optionMenu(
      placement: prism.PopupPlacement.overAnchorStart,
      label: _month.isEmpty ? '全部日期' : _month,
      glyph: calendarGlyph,
      items: () => [
        for (final month in ['', ...ordered])
          prism.PopupMenuItem(
            label: month.isEmpty ? '全部日期' : month,
            checked: _month == month,
            onPressed: () => _changeFilter(() => _month = month),
          ),
      ],
    );
  }

  void _selectPage(int index) {
    if (index == _tab) return;
    _scaffold.currentState?.handleExitSearching();
    setState(() => _tab = index);
  }

  Widget _title(Ledger? ledger, int count) {
    final status = ledger?.book['headerStatus'] as Record?;
    final budget = status?['mode'] == 'medal' && ledger?.fault == false
        ? BudgetStatus.forMonth(ledger!, DateTime.now())
        : null;
    final period = _month == thisMonth
        ? '本月'
        : _month.isEmpty
        ? '全期'
        : _month;
    final text = switch (status?['mode']) {
      'hidden' => '',
      'custom' => status?['text'] as String? ?? '',
      'medal' => budget?.standing.title ?? '',
      _ =>
        ledger == null
            ? ''
            : switch (_tab) {
                0 => '$period · $count 笔账目',
                1 =>
                  '$period · ${ledger.search(_month, 'expense', '').map((item) => item['category']).toSet().length} 类支出',
                2 => '${ledger.rows('groups').length} 个账单组',
                _ =>
                  '${ledger.rows('accounts').length} 个账户 · ${ledger.rows('categories').length} 个分类',
              },
    };
    return HeaderLabel(
      title: _pages[_tab],
      glyph: _icons[_tab],
      status: text,
      statusGlyph: switch (status?['mode']) {
        'custom' => statusIcons[status?['icon']] ?? LedgerIcons.spark,
        'medal' when budget?.standing.level != null => LedgerIcons.medal,
        'medal' when budget != null => LedgerIcons.stats,
        _ => null,
      },
      onStatusTap: () => openSettings(context, _session, 'status'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ledger = _ledger;
    final rows = ledger?.search(_month, _type, _query) ?? [];
    final count = ledger?.search(_month, '', '').length ?? 0;
    final accounts = ledger?.names('accounts') ?? {};
    final categories = ledger?.names('categories') ?? {};
    final theme = prism.Theme.of(context).colorScheme;
    final dates = <String, List<Record>>{};
    for (final row in rows) {
      (dates[row['date'] as String] ??= []).add(row);
    }
    final dock = prism.NavigationDock(
      destinations: [
        for (final (index, title) in _pages.indexed)
          prism.NavigationDockDestination(glyph: _icons[index], label: title),
      ],
      selectedIndex: _tab,
      onSelected: _selectPage,
      trailing: _tab == 0 ? _entryTool(context, ledger) : null,
    );
    return upstream.Scaffold(
      key: _scaffold,
      titleWidget: _title(ledger, count),
      toolbarHeight: 72,
      searchInBar: true,
      searchState: _tab != 0
          ? null
          : upstream.AppBarSearchState(
              onSearch: (query) => _changeFilter(() => _query = query),
            ),
      menuItems: [
        prism.PopupMenuItem(
          label: '关于简账',
          glyph: LedgerIcons.info,
          onPressed: _openAbout,
        ),
      ],
      header: _tab > 1
          ? null
          : Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  _period(ledger),
                  const SizedBox(width: 12),
                  if (_tab == 0)
                    Expanded(
                      child: prism.SegmentedControl<String>(
                        key: const ValueKey('entry-type-filter'),
                        segments: const [
                          ('', '全部'),
                          ('expense', '支出'),
                          ('income', '收入'),
                        ],
                        value: _type,
                        pressLook: prism.PressLook.none,
                        onChanged: (value) =>
                            _changeFilter(() => _type = value),
                      ),
                    ),
                ],
              ),
            ),
      foot: dock,
      footInset: prism.NavigationDock.insetOf(context),
      footHidden: _editing || MediaQuery.viewInsetsOf(context).bottom > 0,
      body: prism.PageTransitionSwitcher(
        transitionBuilder: (child, enter, exit) => prism.FadeThroughTransition(
          animation: enter,
          secondaryAnimation: exit,
          child: child,
        ),
        child: KeyedSubtree(
          key: ValueKey(_tab),
          child: _tab == 0
              ? GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: () => _scaffold.currentState?.handleExitSearching(),
                  child: CustomScrollView(
                    controller: _scroll,
                    physics: const BouncingScrollPhysics(
                      parent: AlwaysScrollableScrollPhysics(),
                    ),
                    slivers: [
                      if (_loadError != null || ledger?.fault == true)
                        SliverToBoxAdapter(
                          child: Center(
                            child: prism.TextButton(
                              onPressed: _reload,
                              child: Text(_loadError ?? '本地数据读取失败，原数据已保留'),
                            ),
                          ),
                        )
                      else if (ledger == null)
                        const SliverFillRemaining(
                          child: Center(child: prism.ActivityIndicator()),
                        )
                      else if (rows.isEmpty)
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: Center(
                            child: Text(
                              _query.isNotEmpty || _type.isNotEmpty
                                  ? '暂无匹配账目'
                                  : '暂无账目',
                            ),
                          ),
                        ),
                      for (final day in dates.entries) ...[
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(22, 12, 22, 6),
                            child: Text(
                              day.key,
                              style: TextStyle(
                                color: theme.onSurfaceVariant,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          sliver: DecoratedSliver(
                            key: ValueKey(('day', day.key)),
                            decoration: ShapeDecoration(
                              color: cardFill(context),
                              shape: RoundedSuperellipseBorder(
                                borderRadius: BorderRadius.circular(22),
                              ),
                            ),
                            sliver: SliverList.builder(
                              itemCount: day.value.length,
                              findChildIndexCallback: (key) {
                                final index = day.value.indexWhere(
                                  (row) => ValueKey(row['id']) == key,
                                );
                                return index < 0 ? null : index;
                              },
                              itemBuilder: (_, index) => ClipRSuperellipse(
                                key: ValueKey(day.value[index]['id']),
                                borderRadius: BorderRadius.vertical(
                                  top: index == 0
                                      ? const Radius.circular(22)
                                      : Radius.zero,
                                  bottom: index == day.value.length - 1
                                      ? const Radius.circular(22)
                                      : Radius.zero,
                                ),
                                child: RowLine(
                                  show: index > 0,
                                  child: _row(
                                    day.value[index],
                                    accounts,
                                    categories,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                      SliverToBoxAdapter(
                        child: SizedBox(
                          height: prism.NavigationDock.insetOf(context) + 8,
                        ),
                      ),
                    ],
                  ),
                )
              : _otherPage(context, ledger),
        ),
      ),
    );
  }

  Widget _otherPage(BuildContext context, Ledger? ledger) {
    final child = ledger == null || ledger.fault
        ? Text(_loadError ?? '无法读取本地账本')
        : switch (_tab) {
            1 => StatisticsContent(ledger: ledger, month: _month),
            2 => SharedContent(session: _session, ledger: ledger),
            _ => SettingsContent(session: _session),
          };
    return prism.AppBarClearance(
      child: ListView(
        key: PageStorageKey(_tab),
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          prism.NavigationDock.insetOf(context) + 12,
        ),
        children: [child],
      ),
    );
  }
}

class _PrismChineseDelegate
    extends LocalizationsDelegate<prism.UiLocalizations> {
  const _PrismChineseDelegate();
  @override
  bool isSupported(Locale locale) => locale.languageCode == 'zh';
  @override
  Future<prism.UiLocalizations> load(Locale locale) =>
      SynchronousFuture(_PrismChinese());
  @override
  bool shouldReload(_PrismChineseDelegate old) => false;
}

class _PrismChinese extends prism.UiLocalizations {
  @override
  String get back => '返回';
  @override
  String get cancel => '取消';
  @override
  String get clearSearch => '清除搜索';
  @override
  String get close => '关闭';
  @override
  String get copy => '复制';
  @override
  String get cut => '剪切';
  @override
  String get dialog => '对话框';
  @override
  String get hidePassword => '隐藏密码';
  @override
  String get more => '更多';
  @override
  String get noSearchResults => '暂无匹配结果';
  @override
  String get paste => '粘贴';
  @override
  String get reset => '重置';
  @override
  String get search => '搜索';
  @override
  String get select => '选择';
  @override
  String get selectAll => '全选';
  @override
  String get showLess => '收起';
  @override
  String get showMore => '显示更多';
  @override
  String get showPassword => '显示密码';
  @override
  String get sort => '排序';
  @override
  String get submit => '保存';
}
