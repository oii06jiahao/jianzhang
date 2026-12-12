import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import 'about_page.dart';
import 'account_icons.dart';
import 'budget_status.dart';
import 'entry_editor.dart';
import 'ledger.dart';
import 'ledger_colors.dart';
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
            child: Actions(
              actions: {
                EditableTextTapOutsideIntent:
                    CallbackAction<EditableTextTapOutsideIntent>(
                      onInvoke: (intent) => intent.focusNode.unfocus(),
                    ),
              },
              child: child!,
            ),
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
  var _entryPosition = const Offset(1, 1);
  var _entryPositionChanged = false;
  Ledger? get _ledger => _session.value;
  String? _loadError;
  var _month = thisMonth;
  var _type = '';
  var _query = '';
  var _editing = false;
  var _tab = 0;
  String? _lastStatisticsEntries;
  var _rollStatisticsSummary = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _session.addListener(_updated);
    _session.onImported = _drafts.clear;
    _reload();
    _restoreGlass();
    _restoreAppearance();
    _restoreEntryPosition();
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
      final ledger = await _session.mutate('openBook');
      if (mounted && ledger != null) setState(() => _loadError = null);
    } catch (error) {
      if (mounted) setState(() => _loadError = errorText(error));
    }
  }

  void _changeFilter(VoidCallback update) {
    setState(update);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _restoreEntryPosition() async {
    try {
      final saved = (await _storage.request('getEntryPosition'))['data'];
      if (mounted &&
          !_entryPositionChanged &&
          saved is List &&
          saved.length == 2 &&
          saved.every((item) => item is num && item >= 0 && item <= 1)) {
        setState(
          () => _entryPosition = Offset(
            (saved[0] as num).toDouble(),
            (saved[1] as num).toDouble(),
          ),
        );
      }
    } catch (_) {
      // The tool defaults to the bottom right.
    }
  }

  Future<void> _moveEntryButton(Offset position) async {
    _entryPositionChanged = true;
    setState(() => _entryPosition = position);
    try {
      await _storage.request('setEntryPosition', [position.dx, position.dy]);
    } catch (_) {
      if (mounted) notice(context, '悬浮球位置未保存', error: true);
    }
  }

  void _openAbout() {
    _scaffold.currentState?.handleExitSearching();
    Navigator.of(context).push(
      editorRoute<void>(context, (_) => const AboutPage(version: '1.41.0')),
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
            configureAa: (page, draft) =>
                editAaEntry(page, _session, draft: draft, sourceId: id),
            showAa: (page, aaId) async {
              await openAaEntry(page, _session, aaId);
              return _ledger;
            },
            manageAccounts: (page) async {
              await openSettings(page, _session, 'accounts');
              return _ledger;
            },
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
    final aa = _ledger?.aaOrigin(entry);
    final fallback = note.isEmpty ? category : note;
    final title = aa == null
        ? fallback
        : _ledger!.aaDisplay.titleFor(aa, entry, fallback);
    final subtitle = aa == null
        ? null
        : _ledger!.aaDisplay.subtitleFor(aa, entry);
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
      remove: _ledger?.fault == true || _editing || aa != null
          ? null
          : () => removeWithUndo(context, _session, 'remove', id, '已删除'),
      child: prism.PressRegion(
        onTap: () => _edit(entry),
        overlay: prism.PressRegion.focusOverlay,
        child: prism.ListRow(
          leading: GlyphIcon(
            aa != null
                ? LedgerIcons.aa
                : transfer
                ? LedgerIcons.transfer
                : LedgerIcons.category(entry['category'] as String? ?? ''),
            size: 21,
          ),
          title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: subtitle == null
              ? null
              : rowSubtitle(subtitle, maxLines: 2),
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
                    style: TextStyle(color: amountColor(context, type)),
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
      final day = _tab == 0
          ? ledger!.aaDisplay.archiveDate(entry, ledger.aaOrigin(entry))
          : entry['date'] as String;
      months.add(day.substring(0, 7));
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
    setState(() {
      if (index == 1) {
        final ledger = _ledger;
        if (ledger != null && !ledger.fault) {
          final entries = ledger.entriesSnapshot;
          _rollStatisticsSummary = entries != _lastStatisticsEntries;
          _lastStatisticsEntries = entries;
        } else {
          _rollStatisticsSummary = false;
        }
      }
      _tab = index;
    });
  }

  Widget _title(Ledger? ledger, int count) {
    final status = ledger?.book['headerStatus'] as Record?;
    final budget = status?['mode'] == 'medal' && ledger?.fault == false
        ? BudgetStatus.forMonth(ledger!, DateTime.now())
        : null;
    final medalColor = budget == null
        ? null
        : budgetStandingColor(context, budget.standing);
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
                2 => '${ledger.rows('aaEntries').length} 笔 AA 账目',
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
        'medal' when budget != null => LedgerIcons.info,
        _ => null,
      },
      statusColor: status?['mode'] == 'custom'
          ? statusTextColor(context, status?['color'])
          : medalColor,
      statusGlyphColor: medalColor,
      onStatusTap: () => openSettings(context, _session, 'status'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ledger = _ledger;
    final rows = _tab == 0
        ? ledger?.search(_month, _type, _query, useArchiveDate: true) ??
              const <Record>[]
        : const <Record>[];
    final count = _tab == 0
        ? ledger?.search(_month, '', '', useArchiveDate: true).length ?? 0
        : 0;
    final accounts = ledger?.names('accounts') ?? {};
    final categories = ledger?.names('categories') ?? {};
    final theme = prism.Theme.of(context).colorScheme;
    final archives =
        ledger?.aaDisplay.archiveGroups(rows, ledger.aaOrigin) ??
        const <ArchiveGroup>[];
    final dock = prism.NavigationDock(
      destinations: [
        for (final (index, title) in _pages.indexed)
          prism.NavigationDockDestination(glyph: _icons[index], label: title),
      ],
      selectedIndex: _tab,
      onSelected: _selectPage,
    );
    final dockInset = prism.NavigationDock.insetOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final scaffold = upstream.Scaffold(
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
              child: SizedBox(
                key: const ValueKey('ledger-calendar-row'),
                height: 44,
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
            ),
      foot: dock,
      footInset: dockInset,
      footHidden: _editing || keyboard,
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
                      for (final group in archives) ...[
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(22, 12, 22, 6),
                            child: Text(
                              group.title,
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
                            key: switch (group.key) {
                              ('day', final String day) => ValueKey((
                                'day',
                                day,
                              )),
                              ('aa', final int id) => ValueKey(('aa', id)),
                              _ => ValueKey(group.key),
                            },
                            decoration: ShapeDecoration(
                              color: cardFill(context),
                              shape: RoundedSuperellipseBorder(
                                borderRadius: BorderRadius.circular(22),
                              ),
                            ),
                            sliver: SliverList.builder(
                              itemCount: group.rows.length,
                              findChildIndexCallback: (key) {
                                final index = group.rows.indexWhere(
                                  (row) => ValueKey(row['id']) == key,
                                );
                                return index < 0 ? null : index;
                              },
                              itemBuilder: (_, index) => ClipRSuperellipse(
                                key: ValueKey(group.rows[index]['id']),
                                borderRadius: BorderRadius.vertical(
                                  top: index == 0
                                      ? const Radius.circular(22)
                                      : Radius.zero,
                                  bottom: index == group.rows.length - 1
                                      ? const Radius.circular(22)
                                      : Radius.zero,
                                ),
                                child: RowLine(
                                  show: index > 0,
                                  child: _row(
                                    group.rows[index],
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
                          height:
                              dockInset + prism.FloatingDockButton.extent + 16,
                        ),
                      ),
                    ],
                  ),
                )
              : _otherPage(context, ledger),
        ),
      ),
    );
    final safe = MediaQuery.paddingOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        scaffold,
        if (_tab == 0 && !_editing && !keyboard)
          Positioned.fill(
            left: safe.left + 16,
            right: safe.right + 16,
            top: safe.top + 126,
            bottom: dockInset + 12,
            child: prism.FloatingDockButton(
              label: '记一笔',
              glyph: LedgerIcons.plus,
              position: _entryPosition,
              onMoved: _moveEntryButton,
              onPressed: ledger == null || ledger.fault || _session.busy
                  ? null
                  : () => _edit(null),
            ),
          ),
      ],
    );
  }

  Widget _otherPage(BuildContext context, Ledger? ledger) {
    final child = ledger == null || ledger.fault
        ? Text(_loadError ?? '无法读取本地账本')
        : switch (_tab) {
            1 => StatisticsContent(
              ledger: ledger,
              month: _month,
              rollSummary: _rollStatisticsSummary,
            ),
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
