import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jianzhang_pilot/budget_status.dart';
import 'package:jianzhang_pilot/ledger.dart';
import 'package:jianzhang_pilot/ledger_colors.dart';
import 'package:jianzhang_pilot/main.dart';
import 'package:jianzhang_pilot/page_ui.dart';
import 'package:jianzhang_pilot/ledger_icons.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

Future<prism.AnchoredPopupRoute<void>> _openCapsuleMenu(
  WidgetTester tester,
  Finder trigger,
) async {
  final anchor = find.ancestor(
    of: trigger,
    matching: find.byType(prism.PopupAnchor),
  );
  final group = find.descendant(
    of: anchor,
    matching: find.byType(prism.TonalButtonGroup),
  );
  expect(
    tester.widget<prism.TonalButtonGroup>(group).size,
    prism.TonalButtonSize.section,
  );
  final size = tester.getSize(anchor);
  expect(size.width / size.height, greaterThan(1.5));
  await tester.tap(trigger);
  await tester.pumpAndSettle();
  final menu = find.byType(prism.PopupMenu);
  final route =
      ModalRoute.of(tester.element(menu))! as prism.AnchoredPopupRoute<void>;
  final snapshot = route.sourceImage?.value;
  expect(snapshot, isNotNull);
  expect(
    snapshot!.width,
    closeTo(size.width * tester.view.devicePixelRatio, 1),
  );
  expect(
    snapshot.height,
    closeTo(size.height * tester.view.devicePixelRatio, 1),
  );
  expect(route.reverseTransitionDuration, const Duration(milliseconds: 500));
  return route;
}

void main() {
  testWidgets('about opens offline tutorials and troubleshooting articles', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(414, 882);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      LedgerStorage.channel,
      (_) async => jsonEncode({'book': {}}),
    );
    addTearDown(
      () => messenger.setMockMethodCallHandler(LedgerStorage.channel, null),
    );
    await tester.pumpWidget(const JianzhangApp());
    await tester.pumpAndSettle();
    await tester.tap(
      find.byWidgetPredicate(
        (widget) => widget is prism.IconButton && widget.tooltip == '更多',
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(prism.PopupMenu),
        matching: find.text('关于简账'),
      ),
    );
    await tester.pumpAndSettle();
    Finder social(String name) => find.byWidgetPredicate(
      (widget) => widget is prism.IconButton && widget.tooltip == name,
    );
    for (final (name, feature) in [
      ('X（Twitter）', '短帖'),
      ('YouTube', '视频播放 · 0:00'),
      ('Instagram', '照片滤镜'),
      ('Facebook', '点赞'),
      ('TikTok', '原声 · 循环播放'),
    ]) {
      expect(social(name), findsOneWidget);
      await tester.ensureVisible(social(name));
      await tester.pumpAndSettle();
      await tester.tap(social(name));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.text('404 not fund')).textAlign,
        TextAlign.center,
      );
      expect(find.text('$name · $feature'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(prism.AlertDialog),
          matching: find.byType(GlyphIcon),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('记下了'));
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(find.text('组件与素材来源'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('组件与素材来源'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Zip4j'), findsOneWidget);
    expect(find.textContaining('Google ML Kit'), findsOneWidget);
    expect(find.textContaining('Android SoundPool'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('操作教程'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('AA 分账'));
    await tester.pumpAndSettle();
    expect(find.textContaining('选定实际付款账户'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('常见问题'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('旧 AA 费用为什么显示待补记？'));
    await tester.pumpAndSettle();
    expect(find.textContaining('可查看待补记的垫付款'), findsOneWidget);
  });

  test('AA ledger display can reference the bill date without moving the cash entry', () {
    const entry = {
      'id': 3,
      'aaSettlement': 51,
      'note': '晚饭回款',
      'date': '2026-12-10',
    };
    const origin = (
      label: 'AA 结清',
      group: '聚餐',
      title: '收到小陈结清',
      singleId: 12,
      billTitle: '周末聚餐',
      billDate: '2026-12-08',
    );
    const defaults = AaDisplay();
    expect(defaults.titleFor(origin, entry, '晚饭回款'), '晚饭回款');
    expect(defaults.subtitleFor(origin, entry), 'AA 结清');
    const preferred = AaDisplay({
      'titleMode': 'bill',
      'dateMode': 'both',
      'showOrigin': false,
    });
    expect(preferred.titleFor(origin, entry, '晚饭回款'), '周末聚餐');
    expect(
      preferred.subtitleFor(origin, entry),
      '入账 2026-12-10 · 原账 2026-12-08',
    );
    expect(entry['date'], '2026-12-10');
    const advance = {'id': 1, 'aaAdvance': 41, 'date': '2026-12-08'};
    const other = {'id': 2, 'date': '2026-12-10'};
    AaOrigin? originFor(Record row) => row == other ? null : origin;
    final rows = [entry, other, advance];
    final cash = defaults.archiveGroups(rows, originFor);
    expect(cash.map((group) => group.key), [
      ('day', '2026-12-10'),
      ('day', '2026-12-08'),
    ]);
    final dates = const AaDisplay({'groupMode': 'billDate'})
        .archiveGroups(rows, originFor);
    expect(dates.map((group) => group.rows.map((row) => row['id']).toList()), [
      [2],
      [3, 1],
    ]);
    final bills = const AaDisplay({'groupMode': 'bill'})
        .archiveGroups(rows, originFor);
    expect(bills.first.title, 'AA · 周末聚餐');
    expect(bills.first.rows, [entry, advance]);
    expect(bills.last.rows.single, other);

    final book = Ledger({
      'book': {
        'aaDisplay': {'groupMode': 'billDate'},
        'entries': [
          {...entry, 'type': 'income', 'cents': 3800},
        ],
        'aaEntries': [
          {
            'id': 12,
            'name': '周末聚餐',
            'bills': [
              {'id': 41, 'title': '周末聚餐', 'date': '2026-11-28'},
            ],
            'settled': [
              {'id': 51, 'from': 'a', 'to': 'b', 'selfId': 'b', 'billId': 41},
            ],
          },
        ],
      },
    });
    expect(
      book.search('2026-11', '', '', useArchiveDate: true).single['date'],
      '2026-12-10',
    );
    expect(book.search('2026-11', '', ''), isEmpty);
    expect(book.search('2026-12', '', '').single['id'], 3);
  });

  test('budget medals follow current-month expenses and elapsed days', () {
    BudgetStatus status(
      int target,
      int spent, {
      int day = 15,
      int records = 3,
    }) {
      final ledger = Ledger({
        'book': {
          'budget': target,
          'entries': [
            if (spent > 0)
              for (var i = 1; i <= records; i++)
                {
                  'type': 'expense',
                  'date': '2026-06-0$i',
                  'cents': i == 1 ? spent - records + 1 : 1,
                },
            {'type': 'income', 'date': '2026-06-02', 'cents': 50000},
            {'type': 'transfer', 'date': '2026-06-03', 'cents': 100000},
            {'type': 'expense', 'date': '2026-05-31', 'cents': 100000},
            {'type': 'expense', 'date': '2026-06-30', 'cents': 100000},
          ],
        },
      });
      return BudgetStatus.forMonth(ledger, DateTime(2026, 6, day));
    }

    expect(status(0, 100).standing, BudgetStanding.needsBudget);
    expect(status(30000, 0).standing, BudgetStanding.needsExpenses);
    expect(status(30000, 30001).standing, BudgetStanding.overBudget);
    expect(status(30000, 15001).standing, BudgetStanding.aheadOfPace);
    expect(status(30000, 15000).standing, BudgetStanding.steady);
    expect(status(30000, 13500).standing, BudgetStanding.balanced);
    final saver = status(30000, 11250);
    expect(saver.standing, BudgetStanding.saver);
    expect(saver.spent, 11250);
    expect(saver.monthProgress, 50);
    expect(status(30000, 100, day: 6).standing, BudgetStanding.steady);
    expect(status(30000, 100, records: 2).standing, BudgetStanding.steady);
  });

  testWidgets(
    'keeps account icons after the amount and opens recording as a page',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(414, 882);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final book = {
        'entryDefaults': {
          'type': 'expense',
          'account': 'bank',
          'category': 'e0',
        },
        'accounts': [
          {'id': 'cash', 'name': '现金'},
          {'id': 'bank', 'name': '银行卡'},
        ],
        'categories': [
          {'id': 'e0', 'name': '餐饮', 'type': 'expense'},
          {'id': 'i0', 'name': '工资', 'type': 'income'},
        ],
        'entryPresets': [
          {
            'title': '工作餐',
            'type': 'expense',
            'account': 'cash',
            'category': 'e0',
            'to': '',
            'note': '午餐',
            'cents': 1800,
          },
        ],
        'entries': [
          {
            'id': 1,
            'date': today,
            'type': 'expense',
            'amount': '22.00',
            'cents': 2200,
            'account': 'cash',
            'category': 'e0',
            'note': '午餐',
          },
          {
            'id': 2,
            'date': today,
            'type': 'income',
            'amount': '200.00',
            'cents': 20000,
            'account': 'bank',
            'category': 'i0',
            'note': '奖金',
          },
        ],
      };
      var soundCalls = 0;
      var rejectSave = true;
      messenger.setMockMethodCallHandler(LedgerStorage.channel, (call) async {
        if (call.method == 'playEntrySound') {
          soundCalls++;
          return null;
        }
        if (call.method == 'save' && rejectSave)
          return jsonEncode({'error': '保存失败'});
        return jsonEncode({'book': book, 'changed': call.method == 'save'});
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(LedgerStorage.channel, null),
      );
      Finder action(String label) => find.byWidgetPredicate(
        (widget) =>
            widget is prism.AppBarActionButton && widget.data.tooltip == label,
      );

      await tester.pumpWidget(const JianzhangApp());
      await tester.pumpAndSettle();
      final calendarMenu = await _openCapsuleMenu(tester, find.text(thisMonth));
      expect(calendarMenu.placement, prism.PopupPlacement.overAnchorStart);
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(calendarMenu.animation?.status, AnimationStatus.reverse);
      await tester.pumpAndSettle();
      expect(find.byType(prism.PopupMenu), findsNothing);
      final lunch = find.descendant(
        of: find.byType(prism.ListRow),
        matching: find.text('午餐'),
      );
      expect(lunch, findsOneWidget);
      final debit = find.text('−¥22.00');
      expect(
        tester.widget<Text>(debit).style?.color,
        amountColor(tester.element(debit), 'expense'),
      );
      final lunchRow = find.ancestor(
        of: lunch,
        matching: find.byType(prism.ListRow),
      );
      expect(tester.widget<prism.ListRow>(lunchRow).subtitle, isNull);
      final accountMark = find.descendant(
        of: lunchRow,
        matching: find.byWidgetPredicate(
          (widget) => widget is Semantics && widget.properties.label == '现金',
        ),
      );
      expect(
        tester.getCenter(accountMark).dx,
        greaterThan(tester.getCenter(find.text('−¥22.00')).dx),
      );
      final entryPress = find.ancestor(
        of: lunchRow,
        matching: find.byType(prism.PressRegion),
      );
      expect(
        tester.widget<prism.PressRegion>(entryPress.first).overlay,
        prism.PressRegion.focusOverlay,
      );
      final filter = find.byKey(const ValueKey('entry-type-filter'));
      final highlight = find.descendant(
        of: filter,
        matching: find.byType(AnimatedAlign),
      );
      final indicator = find.descendant(
        of: highlight,
        matching: find.byType(DecoratedBox),
      );
      final startX = tester.getCenter(indicator).dx;
      await tester.tap(find.text('收入'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      final slidingX = tester.getCenter(indicator).dx;
      await tester.pumpAndSettle();
      expect(slidingX, greaterThan(startX));
      expect(slidingX, lessThan(tester.getCenter(indicator).dx));
      expect(
        tester
            .widgetList<prism.PressSurface>(
              find.descendant(
                of: filter,
                matching: find.byType(prism.PressSurface),
              ),
            )
            .map((widget) => widget.look),
        everyElement(prism.PressLook.none),
      );
      expect(lunch, findsNothing);
      await tester.tap(find.text('全部'));
      await tester.pumpAndSettle();
      expect(lunch, findsOneWidget);

      await tester.tap(action('搜索'));
      await tester.pumpAndSettle();
      final search = find.descendant(
        of: find.byType(prism.SearchField),
        matching: find.byType(EditableText),
      );
      await tester.enterText(search, '午餐');
      await tester.pumpAndSettle();
      expect(lunch, findsOneWidget);
      expect(find.text('奖金'), findsNothing);
      await tester.tapAt(const Offset(200, 650));
      await tester.pumpAndSettle();
      expect(find.text('奖金'), findsOneWidget);

      final entryTool = find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.label == '记一笔',
      );
      final start = tester.getCenter(entryTool);
      final drag = await tester.startGesture(start);
      await tester.pump(const Duration(milliseconds: 240));
      await drag.moveBy(const Offset(-100, -140));
      await tester.pumpAndSettle();
      expect(find.byType(prism.FloatingDockButton), findsOneWidget);
      final ballPanes = find.descendant(
        of: entryTool,
        matching: find.byType(prism.LiquidGlass),
      );
      expect(ballPanes, findsNWidgets(3));
      final optics = tester
          .widgetList<prism.LiquidGlass>(ballPanes)
          .where((pane) => pane.style.dispersion > 0)
          .map((pane) => pane.style.refraction.sign);
      expect(optics, containsAll([-1, 1]));
      await drag.up();
      await tester.pumpAndSettle();
      expect(ballPanes, findsOneWidget);
      expect(tester.getCenter(entryTool).dx, lessThan(start.dx - 70));
      expect(tester.getCenter(entryTool).dy, lessThan(start.dy - 110));
      await tester.tap(entryTool);
      await tester.pumpAndSettle();
      final noteField = find.byKey(const ValueKey('entry-note'));
      final amountField = find.byKey(const ValueKey('entry-amount'));
      final noteLabel = find.descendant(
        of: noteField,
        matching: find.text('备注'),
      );
      final largeLabel = tester.widget<Text>(noteLabel).style!.fontSize!;
      final fieldHeight = tester.getSize(noteField).height;
      expect(tester.getCenter(noteLabel).dy, tester.getCenter(noteField).dy);
      await tester.tapAt(tester.getCenter(noteLabel));
      await tester.pumpAndSettle();
      expect(tester.getSize(noteField).height, fieldHeight);
      expect(
        tester.getCenter(noteLabel).dy,
        closeTo(tester.getTopLeft(noteField).dy, 1),
      );
      final noteInput = find.descendant(
        of: noteField,
        matching: find.byType(EditableText),
      );
      expect(tester.widget<EditableText>(noteInput).focusNode.hasFocus, isTrue);
      await _openCapsuleMenu(tester, find.text('银行卡'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        tester.widget<EditableText>(noteInput).focusNode.hasFocus,
        isFalse,
      );
      expect(tester.testTextInput.isVisible, isFalse);
      expect(
        tester.getRect(noteField).right,
        lessThan(tester.getRect(amountField).left),
      );
      expect(tester.getRect(noteField).top, tester.getRect(amountField).top);
      expect(
        tester.getSize(noteField).height,
        tester.getSize(amountField).height,
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('entry-amount'))).height,
        lessThanOrEqualTo(56),
      );
      expect(
        ModalRoute.of(
          tester.element(find.byKey(const ValueKey('entry-amount'))),
        ),
        isA<prism.CardPageRoute<void>>(),
      );
      Finder suffix(Finder field, String label) => find.descendant(
        of: field,
        matching: find.byWidgetPredicate(
          (widget) => widget is prism.IconButton && widget.tooltip == label,
        ),
      );
      final typeButton = suffix(amountField, '收支类型 · 支出');
      final presetButton = suffix(noteField, '习惯预设');
      expect(find.text('银行卡'), findsOneWidget);
      expect(tester.getSize(typeButton), tester.getSize(presetButton));
      await tester.tapAt(tester.getCenter(noteLabel));
      await tester.pumpAndSettle();
      expect(tester.widget<EditableText>(noteInput).focusNode.hasFocus, isTrue);
      final presetMenu = await _openCapsuleMenu(tester, presetButton);
      expect(presetMenu.placement, prism.PopupPlacement.overAnchorEnd);
      await tester.tap(find.text('工作餐'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<EditableText>(noteInput).focusNode.hasFocus,
        isFalse,
      );
      expect(tester.testTextInput.isVisible, isFalse);
      expect(tester.widget<prism.TextField>(noteField).controller?.text, '午餐');
      expect(
        tester.widget<Text>(noteLabel).style!.fontSize,
        lessThan(largeLabel),
      );
      expect(tester.getSize(noteField).height, fieldHeight);
      expect(
        tester.getCenter(noteLabel).dy,
        closeTo(tester.getTopLeft(noteField).dy, 1),
      );
      expect(find.text('现金'), findsOneWidget);
      expect(
        tester.widget<prism.TextField>(amountField).controller?.text,
        '18.00',
      );
      await _openCapsuleMenu(tester, typeButton);
      final menuIncome = find.descendant(
        of: find.byType(prism.PopupMenu),
        matching: find.text('收入'),
      );
      await tester.tap(menuIncome);
      await tester.pumpAndSettle();
      expect(find.text('工资'), findsOneWidget);

      final amount = find.descendant(
        of: find.byKey(const ValueKey('entry-amount')),
        matching: find.byType(EditableText),
      );
      await tester.enterText(amount, '22.50');
      expect(tester.testTextInput.isVisible, isTrue);
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(find.text('保存').hitTestable(), findsOneWidget);
      FocusManager.instance.primaryFocus?.unfocus();
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await tester.fling(find.text('记一笔'), const Offset(0, 490), 1100);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('entry-amount')), findsOneWidget);
      await tester.tap(find.text('日期'));
      await tester.pumpAndSettle();
      expect(
        ModalRoute.of(tester.element(find.text('确定'))),
        isA<prism.CardPageRoute<String>>(),
      );
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(find.text('保存失败'), findsOneWidget);
      expect(soundCalls, 0);
      rejectSave = false;
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('entry-amount')), findsNothing);
      expect(soundCalls, 1);
      await tester.tap(lunch);
      await tester.pumpAndSettle();
      expect(find.text('编辑账目'), findsOneWidget);
      expect(
        tester.getRect(noteField).right,
        lessThan(tester.getRect(amountField).left),
      );
      expect(tester.widget<prism.TextField>(noteField).controller?.text, '午餐');
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(soundCalls, 1);
    },
  );

  testWidgets(
    'day groups contain their swipe actions and other tabs stay in Flutter',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(414, 882);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final otherDay = '$thisMonth-${today.endsWith('-01') ? '02' : '01'}';
      Record entry(int id, String date, String name) => {
        'id': id,
        'date': date,
        'type': 'expense',
        'cents': 2200,
        'account': 'cash',
        'category': 'e0',
        'note': name,
      };
      final entries = [
        entry(1, today, '午餐'),
        entry(2, today, '咖啡'),
        entry(3, otherDay, '早餐'),
      ];
      var current = entries.toList();
      final calls = <String>[];
      Map<Object?, Object?>? groupDraft;
      Map<Object?, Object?>? settlementDraft;
      Map<Object?, Object?>? standaloneSettlement;
      Map<Object?, Object?>? memberSettlement;
      Map<Object?, Object?>? aaDraft;
      Map<Object?, Object?>? backfill;
      final aaMembers = <Map<String, String>>[];
      String? aaSelf;
      final payment = {'from': 'm1', 'to': 'm2', 'cents': 1000};
      final singlePayment = {
        'from': 'catalog-1',
        'to': 'catalog-0',
        'cents': 2200,
      };
      final multiPayment = {'from': 'm3', 'to': 'catalog-0', 'cents': 1500};
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(LedgerStorage.channel, (call) async {
        calls.add(call.method);
        if (call.method == 'aaAdvancePreview') {
          return jsonEncode({
            'data': {
              'rows': [
                if (backfill == null)
                  {'id': 40, 'title': '上周聚餐', 'date': today, 'cents': 2400},
              ],
              'version': 'old-advance',
            },
          });
        }
        if (call.method == 'remove')
          current.removeWhere((row) => row['id'] == call.arguments);
        if (call.method == 'undo') current = entries.toList();
        if (call.method == 'group') groupDraft = call.arguments as Map;
        if (call.method == 'settle') {
          final args = call.arguments as Map;
          if (args['group'] == 9) {
            standaloneSettlement = args;
          } else if (args['group'] == 22) {
            memberSettlement = args;
          } else {
            settlementDraft = args;
          }
        }
        if (call.method == 'aaMember') {
          final args = call.arguments as Map;
          aaMembers.add({
            'id': 'catalog-${aaMembers.length}',
            'name': args['name'] as String,
          });
        }
        if (call.method == 'aaSelf') {
          final args = call.arguments;
          if (args is Map) {
            backfill = args;
            aaSelf = args['member'] as String;
          } else {
            aaSelf = args as String?;
          }
        }
        if (call.method == 'aa') aaDraft = call.arguments as Map;
        final hasSelf = (groupDraft?['self'] as Map?)?['id'] == 'm1';
        return jsonEncode({
          'aaProgress': {
            '9': {
              'pending': standaloneSettlement == null ? 2200 : 0,
              'settled': standaloneSettlement == null ? 0 : 2200,
            },
            '22': {
              'pending': memberSettlement == null ? 1500 : 0,
              'settled': memberSettlement == null ? 1500 : 3000,
            },
          },
          'book': {
            'entries': current,
            'aaMembers': aaMembers,
            'aaSelfId': aaSelf,
            if (aaDraft != null)
              'aaEntries': [
                {
                  'id': 9,
                  'name': aaDraft!['title'],
                  'selfId': aaSelf,
                  'members': aaMembers,
                  'settled': [
                    if (standaloneSettlement != null)
                      {
                        ...singlePayment,
                        'id': 11,
                        'selfId': aaSelf,
                        'billId': 10,
                        'date': today,
                      },
                  ],
                  'bills': [
                    {
                      'id': 10,
                      'title': aaDraft!['title'],
                      'date': today,
                      'total': 4400,
                      'category': aaDraft!['category'],
                      'payments': [
                        {'member': aaSelf, 'cents': 4400},
                      ],
                      'splits': [
                        {'member': aaSelf, 'cents': 2200},
                        {'member': 'catalog-1', 'cents': 2200},
                      ],
                    },
                  ],
                },
                {
                  'id': 22,
                  'name': '多人聚餐',
                  'selfId': aaSelf,
                  'members': [
                    ...aaMembers,
                    {'id': 'm3', 'name': '小周'},
                  ],
                  'settled': [],
                  'bills': [
                    {
                      'id': 23,
                      'title': '多人聚餐',
                      'date': today,
                      'total': 4500,
                      'category': 'e0',
                      'payments': [
                        {'member': aaSelf, 'cents': 4500},
                      ],
                      'splits': [
                        {'member': aaSelf, 'cents': 1500},
                        {'member': 'catalog-1', 'cents': 1500},
                        {'member': 'm3', 'cents': 1500},
                      ],
                    },
                  ],
                },
              ],
            'groups': [
              {
                'id': 4,
                'name': '周末旅行',
                if (hasSelf) 'selfId': 'm1',
                'members': [
                  {'id': 'm1', 'name': '小王'},
                  {'id': 'm2', 'name': '小李'},
                ],
                'bills': [
                  {
                    'id': 5,
                    'title': '住宿',
                    'date': today,
                    'total': 2000,
                    'payments': [
                      {'member': 'm2', 'cents': 2000},
                    ],
                  },
                ],
                'settled': [],
              },
            ],
            'accounts': [
              {'id': 'cash', 'name': '现金', 'opening': 0},
              {'id': 'bank', 'name': '银行卡', 'opening': 0},
            ],
            'categories': [
              {'id': 'e0', 'name': '餐饮', 'type': 'expense'},
            ],
          },
          if (call.method == 'aaMemberFlows')
            'data': {
              'pending': [
                if (call.arguments == null && memberSettlement == null)
                  {
                    ...multiPayment,
                    'title': '多人聚餐',
                    'date': today,
                    'entryId': 22,
                    'fromName': '小周',
                    'toName': '小陈',
                  },
              ],
              'settled': [
                {
                  ...singlePayment,
                  'entryId': 9,
                  'title': '郊游打车',
                  'date': today,
                  'fromName': '小林',
                  'toName': '小陈',
                },
              ],
            }
          else if (call.method == 'groupSummary' && call.arguments == 22 ||
              call.method == 'billSettlement' &&
                  (call.arguments as Map)['group'] == 22)
            'data': {
              'version': 'multi-v1',
              'pending': [if (memberSettlement == null) multiPayment],
              'balances': [],
            }
          else if (call.method == 'groupSummary' && call.arguments == 9 ||
              call.method == 'billSettlement' &&
                  (call.arguments as Map)['group'] == 9)
            'data': {
              'version': 'standalone-v1',
              'pending': [if (standaloneSettlement == null) singlePayment],
              'balances': [],
            }
          else if (call.method == 'groupSummary')
            'data': {
              'version': 'aa-v1',
              'pending': [if (settlementDraft == null) payment],
              'balances': [],
            }
          else if (call.method == 'billSettlement')
            'data': {
              'version': hasSelf ? 'aa-fee-v2' : 'aa-fee-v1',
              'pending': [payment],
            },
          'changed': call.method == 'remove' || call.method == 'undo',
        });
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(LedgerStorage.channel, null),
      );
      Finder dock(String label) => find.descendant(
        of: find.byType(prism.NavigationDock),
        matching: find.text(label),
      );
      Finder dayGroup(String date) => find.byKey(ValueKey(('day', date)));
      Finder dayRows(String date) => find.descendant(
        of: dayGroup(date),
        matching: find.byType(prism.ListRow),
      );

      await tester.pumpWidget(const JianzhangApp());
      await tester.pumpAndSettle();
      expect(dayRows(today), findsNWidgets(2));
      expect(dayRows(otherDay), findsOneWidget);
      await tester.fling(find.text('咖啡'), const Offset(-320, 0), 1000);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey(2)),
          matching: find.text('删除'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('咖啡'), findsNothing);
      await tester.tap(find.text('已删除 · 点击撤销'));
      await tester.pumpAndSettle();
      expect(dayRows(today), findsNWidgets(2));

      final nav = find.byType(prism.NavigationDock);
      final navBar = tester.getRect(find.byType(prism.FloatingNavigationBar));
      Iterable<int> dockCaptureLevels() => prism
          .LiquidGlassHost
          .debugLastCapture!
          .panes
          .where((capture) => capture.pane.overlaps(navBar))
          .map((capture) => capture.level);
      final panes = find.descendant(
        of: nav,
        matching: find.byType(prism.LiquidGlass),
      );
      expect(panes, findsOneWidget);
      final dockItems = find.descendant(
        of: find.byType(prism.FloatingNavigationBar),
        matching: find.byType(GlyphIcon),
      );
      expect(dockItems, findsNWidgets(4));
      final finger = await tester.startGesture(navBar.center);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(panes, findsNWidgets(3));
      expect(
        dockCaptureLevels(),
        contains(1),
        reason: 'The lifted lens samples a composited pane beneath it.',
      );
      final styles = tester
          .widgetList<prism.LiquidGlass>(panes)
          .map((pane) => pane.style);
      expect(
        styles.any((style) => style.dispersion > 0 && style.refraction < 0),
        isTrue,
      );
      expect(
        styles.any((style) => style.dispersion > 0 && style.refraction > 0),
        isTrue,
      );
      await finger.up();
      await tester.pumpAndSettle();
      expect(panes, findsOneWidget);
      expect(dockItems, findsNWidgets(4));

      await tester.tap(dock('账本'));
      await tester.pumpAndSettle();
      final calendarRow = find.byKey(const ValueKey('ledger-calendar-row'));
      final calendarBefore = tester.getRect(calendarRow);
      final rolling = find.byKey(const ValueKey('rolling-statistics-amount'));
      await tester.tap(dock('统计'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 180));
      expect(rolling, findsWidgets);
      await tester.pumpAndSettle();
      expect(rolling, findsNothing);
      await tester.tap(dock('账本'));
      await tester.pumpAndSettle();
      await tester.tap(dock('统计'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 180));
      expect(rolling, findsNothing);
      await tester.pumpAndSettle();
      await tester.tap(dock('账本'));
      await tester.pumpAndSettle();
      await tester.fling(find.text('咖啡'), const Offset(-320, 0), 1000);
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除').hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(dock('统计'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 180));
      expect(rolling, findsWidgets);
      await tester.pumpAndSettle();
      expect(tester.getRect(calendarRow), calendarBefore);
      expect(find.text('支出占比'), findsOneWidget);
      await tester.ensureVisible(find.text('支付方式'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('支付方式'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final ring = find.byKey(const ValueKey('expense-breakdown-ring')).last;
      double reveal() =>
          (tester.widget<CustomPaint>(ring).painter as dynamic).reveal
              as double;
      expect(reveal(), allOf(greaterThan(0), lessThan(1)));
      await tester.pumpAndSettle();
      expect(reveal(), 1);
      expect(find.text('现金').hitTestable(), findsOneWidget);
      expect(find.text('收入占比'), findsOneWidget);
      await tester.ensureVisible(find.text('收款账户'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('收款账户'));
      await tester.pumpAndSettle();
      expect(find.text('暂无收入'), findsOneWidget);
      await tester.ensureVisible(find.text('日'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('日'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 70));
      expect(find.byType(SlideTransition), findsWidgets);
      final todayBar = find.byKey(ValueKey(('trend-expense', today)));
      final risingHeight = tester.getSize(todayBar).height;
      expect(risingHeight, greaterThan(0));
      await tester.pumpAndSettle();
      expect(tester.getSize(todayBar).height, greaterThan(risingHeight));
      final date = DateTime.parse(today);
      expect(find.text('${date.month}/${date.day}'), findsOneWidget);
      await tester.tap(find.text('月'));
      await tester.pumpAndSettle();
      expect(find.text('${date.month}月'), findsOneWidget);
      final trendList = find.byWidgetPredicate(
        (widget) =>
            widget is ListView &&
            widget.scrollDirection == Axis.horizontal &&
            widget.reverse,
      );
      final trendScroll = find.descendant(
        of: trendList,
        matching: find.byType(Scrollable),
      );
      final horizontal = tester.state<ScrollableState>(trendScroll).position;
      expect(horizontal.maxScrollExtent, greaterThan(0));
      await tester.drag(trendList, const Offset(260, 0));
      await tester.pumpAndSettle();
      expect(horizontal.pixels, greaterThan(0));
      await tester.tap(dock('AA 账单'));
      await tester.pumpAndSettle();
      expect(find.text('新建账单组'), findsNothing);
      await tester.tap(find.text('成员管理'));
      await tester.pumpAndSettle();
      Finder editable(String key) => find.descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.byType(EditableText),
      );
      final memberInput = editable('aa-member-name');
      Future<void> addMember(String name) async {
        final plus = find.byWidgetPredicate(
          (widget) =>
              widget is prism.AppBarActionButton &&
              widget.data.tooltip == '添加成员',
        );
        await tester.tap(
          plus.hitTestable().evaluate().isEmpty ? find.text('添加成员') : plus,
        );
        await tester.pumpAndSettle();
        expect(find.text('成员姓名'), findsOneWidget);
        expect(memberInput, findsOneWidget);
        await tester.enterText(memberInput, name);
        await tester.tap(find.text('添加'));
        await tester.pumpAndSettle();
      }

      await addMember('小陈');
      await addMember('小林');
      await addMember('小赵');
      await tester.fling(find.text('小陈'), const Offset(180, 0), 900);
      await tester.pumpAndSettle();
      await tester.tap(find.text('设为本人').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('补记本人垫付'), findsOneWidget);
      expect(find.text('¥24.00'), findsOneWidget);
      expect(aaSelf, isNull);
      await _openCapsuleMenu(tester, find.text('选择'));
      await tester.tap(find.text('银行卡'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认入账'));
      await tester.pumpAndSettle();
      expect(backfill, {
        'member': 'catalog-0',
        'version': 'old-advance',
        'accounts': {'40': 'bank'},
      });
      expect(aaSelf, 'catalog-0');
      expect(
        find.byWidgetPredicate(
          (widget) => widget is Semantics && widget.properties.label == '本人',
        ),
        findsOneWidget,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(dock('账本'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byWidgetPredicate(
          (widget) => widget is Semantics && widget.properties.label == '记一笔',
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(editable('entry-note'), '郊游打车');
      await tester.enterText(editable('entry-amount'), '44');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.tap(find.text('AA 分摊'));
      await tester.pumpAndSettle();
      final feeName = find.byKey(const ValueKey('fee-name'));
      final feeAmount = find.byKey(const ValueKey('fee-amount'));
      expect(tester.widget<prism.TextField>(feeName).controller?.text, '郊游打车');
      expect(tester.widget<prism.TextField>(feeAmount).controller?.text, '44');
      expect(tester.getSize(feeName).height, tester.getSize(feeAmount).height);
      expect(find.text('消费类型'), findsOneWidget);
      expect(find.text('付款方式'), findsNothing);
      await tester.tap(find.text('参与成员'));
      await tester.pumpAndSettle();
      expect(find.text('选择参与成员'), findsOneWidget);
      await tester.tap(find.text('小陈'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认成员'));
      await tester.pumpAndSettle();
      expect(find.text('请选择 2–30 位参与成员'), findsOneWidget);
      await tester.tap(find.text('小林'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认成员'));
      await tester.pumpAndSettle();
      expect(find.text('选择参与成员'), findsNothing);
      expect(find.text('小陈、小林'), findsOneWidget);
      expect(find.text('本人'), findsNothing);
      expect(find.text('垫付入账账户'), findsOneWidget);
      await _openCapsuleMenu(tester, find.text('小陈'));
      expect(find.text('小赵'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      final compactFields = find.byWidgetPredicate(
        (widget) => widget is prism.TextField && widget.decoration == null,
      );
      await _openCapsuleMenu(tester, find.text('一人垫付'));
      await tester.tap(find.text('多人垫付'));
      await tester.pumpAndSettle();
      expect(compactFields, findsNWidgets(2));
      expect(tester.getSize(compactFields.first).height, lessThan(36));
      final shell = find.ancestor(
        of: compactFields.first,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Container &&
              widget.constraints?.maxWidth == 94 &&
              widget.decoration is ShapeDecoration,
        ),
      );
      expect(
        (tester.widget<Container>(shell).decoration as ShapeDecoration).color,
        isNull,
      );
      await tester.tap(compactFields.first);
      await tester.pumpAndSettle();
      final theme = prism.Theme.of(tester.element(compactFields.first))
          .colorScheme;
      final frame =
          tester.widget<Container>(shell).decoration as ShapeDecoration;
      expect(frame.color, theme.primary.withValues(alpha: .08));
      final editableAmount = find.descendant(
        of: compactFields.first,
        matching: find.byType(EditableText),
      );
      expect(
        tester.widget<EditableText>(editableAmount).selectionColor,
        theme.primary.withValues(alpha: .28),
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await _openCapsuleMenu(tester, find.text('多人垫付'));
      await tester.tap(find.text('一人垫付'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('平均分摊'));
      await tester.pumpAndSettle();
      await _openCapsuleMenu(tester, find.text('平均分摊'));
      await tester.tap(find.text('按金额'));
      await tester.pumpAndSettle();
      expect(compactFields, findsNWidgets(2));
      expect(tester.getSize(compactFields.first).height, lessThan(36));
      await _openCapsuleMenu(tester, find.text('按金额'));
      await tester.tap(find.text('平均分摊'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(aaDraft?['included'], ['catalog-0', 'catalog-1']);
      expect(aaDraft?['self'], 'catalog-0');
      expect(aaDraft?['category'], 'e0');
      await tester.tap(dock('AA 账单'));
      await tester.pumpAndSettle();
      await tester.fling(find.text('多人聚餐'), const Offset(160, 0), 900);
      await tester.pumpAndSettle();
      expect(find.text('50%').hitTestable(), findsOneWidget);
      await tester.tap(find.text('结清进度').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('确认结清'), findsNothing);
      expect(find.text('消费类型'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('郊游打车'));
      await tester.pumpAndSettle();
      expect(find.text('分摊明细'), findsOneWidget);
      expect(find.text('待结清'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.fling(find.text('郊游打车'), const Offset(160, 0), 900);
      await tester.pumpAndSettle();
      await tester.tap(find.text('结清').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('计入本人收入'), findsOneWidget);
      await tester.tap(find.text('结清').hitTestable());
      await tester.pumpAndSettle();
      expect(standaloneSettlement, {
        'group': 9,
        'billId': 10,
        'payment': singlePayment,
        'version': 'standalone-v1',
        'account': 'cash',
      });
      expect(find.text('结清记录'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('郊游打车')).dy,
        greaterThan(tester.getTopLeft(find.text('已结清')).dy),
      );
      await tester.tap(find.text('成员管理'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('待结清款项'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('小周 → 小陈'));
      await tester.pumpAndSettle();
      expect(find.text('确认结清'), findsOneWidget);
      await tester.tap(find.text('结清').hitTestable());
      await tester.pumpAndSettle();
      expect(memberSettlement?['payment'], multiPayment);
      expect(find.text('暂无待结清款项'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('小林'));
      await tester.pumpAndSettle();
      expect(find.text('待结清总额'), findsOneWidget);
      expect(find.text('已结清资金流向'), findsOneWidget);
      expect(find.text('小林 → 小陈'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('历史 AA'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('周末旅行'));
      await tester.pumpAndSettle();
      expect(find.text('待结清'), findsOneWidget);
      expect(find.text('成员余额'), findsNothing);
      expect(dock('账本').hitTestable(), findsNothing);
      await tester.tap(find.text('小王 → 小李'));
      await tester.pumpAndSettle();
      expect(find.byType(prism.AlertDialog), findsOneWidget);
      expect(find.text('尚未设置本人'), findsOneWidget);
      await tester.tap(find.text('仍要结清'));
      await tester.pumpAndSettle();
      expect(find.text('仅记录组内结清'), findsOneWidget);
      expect(find.text('结算账户'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('成员'));
      await tester.pumpAndSettle();
      expect(find.text('编辑账单组'), findsOneWidget);
      expect(find.text('成员 · 2 人'), findsOneWidget);
      await tester.tap(find.text('小李').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('编辑成员'), findsOneWidget);
      await tester.enterText(memberInput, '小李同学');
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      await addMember('小周');
      await tester.fling(find.text('小王'), const Offset(-42, 0), 1600);
      await tester.pumpAndSettle();
      expect(find.text('删除').hitTestable(), findsNothing);
      await tester.fling(find.text('小王'), const Offset(42, 0), 1600);
      await tester.pumpAndSettle();
      expect(find.text('设为本人').hitTestable(), findsNothing);
      await tester.fling(find.text('小王'), const Offset(180, 0), 900);
      await tester.pumpAndSettle();
      await tester.tap(find.text('设为本人').hitTestable());
      await tester.pumpAndSettle();
      await tester.fling(find.text('小王'), const Offset(180, 0), 900);
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消本人').hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(groupDraft, {
        'id': 4,
        'name': '周末旅行',
        'names': {'m1': '小王', 'm2': '小李同学'},
        'additions': ['小周'],
        'removed': [],
        'self': null,
      });
      await tester.fling(find.text('住宿'), const Offset(-42, 0), 1600);
      await tester.pumpAndSettle();
      expect(find.text('删除').hitTestable(), findsNothing);
      await tester.fling(find.text('住宿'), const Offset(42, 0), 1600);
      await tester.pumpAndSettle();
      expect(find.text('结清').hitTestable(), findsNothing);
      await tester.fling(find.text('住宿'), const Offset(155, 0), 900);
      await tester.pumpAndSettle();
      await tester.tap(find.text('结清').hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(find.text('去设定'));
      await tester.pumpAndSettle();
      expect(find.text('选择自己的姓名'), findsOneWidget);
      await tester.tap(find.text('小王').hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(find.text('确认结清'), findsOneWidget);
      expect(find.text('计入本人支出'), findsOneWidget);
      await _openCapsuleMenu(tester, find.text('现金'));
      await tester.tap(find.text('银行卡'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('结清').hitTestable());
      await tester.pumpAndSettle();
      expect(settlementDraft, {
        'group': 4,
        'payment': payment,
        'version': 'aa-fee-v2',
        'billId': 5,
        'account': 'bank',
      });
      expect(find.text('已结清并入账'), findsOneWidget);
      await tester.pump(const Duration(seconds: 7));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(dock('设置'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('账户'));
      await tester.pumpAndSettle();
      expect(find.text('现金'), findsOneWidget);
      expect(dock('账本').hitTestable(), findsNothing);
      expect(calls, isNot(contains('legacy')));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('关联账本'));
      await tester.pumpAndSettle();
      final preview = find.byKey(const ValueKey('aa-archive-preview'));
      Finder previewLabel(String label) =>
          find.descendant(of: preview, matching: find.text(label));
      expect(previewLabel('2026-12-08'), findsOneWidget);
      expect(
        tester.widget<Text>(find.text('按入账日期')).style?.fontWeight,
        FontWeight.w400,
      );
      await tester.ensureVisible(find.text('按入账日期'));
      await tester.pumpAndSettle();
      await _openCapsuleMenu(tester, find.text('按入账日期'));
      await tester.tap(find.text('按 AA 账单'));
      await tester.pumpAndSettle();
      expect(previewLabel('AA · 周末聚餐'), findsOneWidget);
      expect(previewLabel('2026-12-08'), findsNothing);
    },
  );

  testWidgets(
    'morphs settings menus from the value and applies appearance and header status',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(414, 882);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var mode = 'ultra';
      var appearance = 'dark';
      Record? headerStatus;
      String? newAccount;
      messenger.setMockMethodCallHandler(LedgerStorage.channel, (call) async {
        if (call.method == 'setGlass') mode = call.arguments as String;
        if (call.method == 'setAppearance')
          appearance = call.arguments as String;
        if (call.method == 'setting') {
          final args = call.arguments as Map;
          if (args['kind'] == 'accounts') {
            newAccount = args['name'] as String;
          } else {
            headerStatus = {
              'mode': args['mode'],
              if (args['mode'] == 'custom') ...{
                'icon': args['icon'],
                'text': args['text'],
                'color': args['color'],
              },
            };
          }
        }
        return jsonEncode({
          'book': {
            if (headerStatus != null) 'headerStatus': headerStatus,
            'budget': 100000,
            'accounts': [
              {'id': 'cash', 'name': '现金'},
              if (newAccount != null) {'id': 'bank', 'name': newAccount},
            ],
            'categories': [
              {'id': 'e0', 'name': '餐饮', 'type': 'expense'},
              {'id': 'c90', 'name': '旅行基金', 'type': 'expense'},
              {'id': 'i2', 'name': '其他收入', 'type': 'income'},
            ],
            'entries': [],
          },
          'data': call.method.endsWith('Appearance') ? appearance : mode,
        });
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(LedgerStorage.channel, null),
      );
      await tester.pumpWidget(const JianzhangApp());
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(prism.NavigationDock),
          matching: find.text('设置'),
        ),
      );
      await tester.pumpAndSettle();
      final appearanceLabel = find.text('外观模式');
      expect(
        prism.Theme.of(tester.element(appearanceLabel)).brightness,
        Brightness.dark,
      );
      for (final (from, to, saved, theme) in [
        ('深色', '浅色', 'light', prism.ThemeMode.light),
        ('浅色', '深色', 'dark', prism.ThemeMode.dark),
        ('深色', '跟随系统', 'system', prism.ThemeMode.system),
      ]) {
        await tester.tap(find.text(from));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(prism.PopupMenu),
            matching: find.text(to),
          ),
        );
        await tester.pumpAndSettle();
        expect(appearance, saved);
        expect(
          tester.widget<prism.PrismApp>(find.byType(prism.PrismApp)).themeMode,
          theme,
        );
        expect(appearanceLabel, findsOneWidget);
      }
      final anchor = find.ancestor(
        of: find.text('极致'),
        matching: find.byType(prism.PopupAnchor),
      );
      expect(
        tester.getRect(anchor).left,
        greaterThan(tester.getRect(find.text('液态玻璃')).right),
      );
      for (final (from, to, quality) in [
        ('极致', '无', null),
        ('无', '标准', prism.LiquidGlassQuality.standard),
        ('标准', '极致', prism.LiquidGlassQuality.ultra),
      ]) {
        final route = await _openCapsuleMenu(tester, find.text(from));
        expect(route.placement, prism.PopupPlacement.overAnchorEnd);
        final menu = find.byType(prism.PopupMenu);
        expect(menu, findsOneWidget);
        await tester.tap(find.descendant(of: menu, matching: find.text(to)));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<prism.PrismApp>(find.byType(prism.PrismApp))
              .liquidGlass,
          quality,
        );
      }

      await tester.tap(find.text('分类'));
      await tester.pumpAndSettle();
      final category = find.ancestor(
        of: find.text('旅行基金'),
        matching: find.byType(prism.ListRow),
      );
      expect(
        (tester.widget<prism.ListRow>(category).leading as GlyphIcon).glyph,
        LedgerIcons.other,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('顶栏状态'));
      await tester.pumpAndSettle();
      final preview = find.descendant(
        of: find.byKey(const ValueKey('header-status-preview')),
        matching: find.byType(HeaderLabel),
      );
      expect(tester.widget<HeaderLabel>(preview).status, contains('本月'));
      await tester.tap(find.text('自定义'));
      await tester.pumpAndSettle();
      final status = find.byKey(const ValueKey('status-text'));
      final statusGroup = find
          .ancestor(of: status, matching: find.byType(ClipRSuperellipse))
          .first;
      expect(
        tester.getRect(status).left,
        greaterThan(tester.getRect(statusGroup).left),
      );
      expect(
        tester.getRect(status).top,
        greaterThan(tester.getRect(statusGroup).top),
      );
      await tester.enterText(
        find.descendant(of: status, matching: find.byType(EditableText)),
        '旅行中',
      );
      await tester.pumpAndSettle();
      expect(tester.widget<HeaderLabel>(preview).status, '旅行中');
      final iconMenu = await _openCapsuleMenu(tester, find.text('星芒'));
      expect(iconMenu.placement, prism.PopupPlacement.overAnchorEnd);
      await tester.tap(
        find.descendant(
          of: find.byType(prism.PopupMenu),
          matching: find.text('月亮'),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<HeaderLabel>(preview).statusGlyph, LedgerIcons.moon);
      expect(tester.testTextInput.isVisible, isFalse);
      await _openCapsuleMenu(tester, find.text('跟随主题'));
      await tester.tap(find.text('松绿'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<HeaderLabel>(preview).statusColor,
        statusTextColor(tester.element(preview), 'teal'),
      );
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(headerStatus, {
        'mode': 'custom',
        'icon': 'moon',
        'text': '旅行中',
        'color': 'teal',
      });
      await tester.pump(const Duration(milliseconds: 1200));
      await tester.tap(find.text('隐藏'));
      await tester.pumpAndSettle();
      expect(tester.widget<HeaderLabel>(preview).status, isEmpty);
      await tester.tap(find.text('预算勋章'));
      await tester.pumpAndSettle();
      expect(tester.widget<HeaderLabel>(preview).status, '本月暂无支出');
      expect(
        tester.widget<HeaderLabel>(preview).statusColor,
        amountColor(tester.element(preview), 'expense'),
      );
      expect(find.text('Lv.3 · 省钱达人'), findsOneWidget);
      expect(find.textContaining('至少 3 天有支出记录'), findsNothing);
      final medalHelp = find.byWidgetPredicate(
        (widget) => widget is prism.IconButton && widget.tooltip == '勋章等级说明',
      );
      await tester.ensureVisible(medalHelp);
      await tester.pumpAndSettle();
      await tester.tap(medalHelp);
      await tester.pumpAndSettle();
      expect(find.textContaining('至少 3 天有支出记录'), findsOneWidget);
      await tester.tap(find.text('知道了'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(headerStatus, {'mode': 'medal'});
      await tester.pump(const Duration(milliseconds: 1200));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('本月暂无支出'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(prism.NavigationDock),
          matching: find.text('账本'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byWidgetPredicate(
          (widget) => widget is Semantics && widget.properties.label == '记一笔',
        ),
      );
      await tester.pumpAndSettle();
      final amount = find.byKey(const ValueKey('entry-amount'));
      await tester.enterText(
        find.descendant(of: amount, matching: find.byType(EditableText)),
        '15',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await _openCapsuleMenu(
        tester,
        find.byWidgetPredicate(
          (widget) =>
              widget is prism.IconButton && widget.tooltip == '收支类型 · 支出',
        ),
      );
      await tester.tap(find.text('转账'));
      await tester.pumpAndSettle();
      expect(find.text('添加转入账户'), findsOneWidget);
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(find.text('还需要一个账户'), findsOneWidget);
      await tester.tap(find.text('去添加'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byWidgetPredicate(
          (widget) =>
              widget is prism.AppBarActionButton &&
              widget.data.tooltip == '添加账户',
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).first, '旅行卡');
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(find.text('旅行卡'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.widget<prism.TextField>(amount).controller?.text, '15');
      expect(find.text('旅行卡'), findsOneWidget);
    },
  );
}
