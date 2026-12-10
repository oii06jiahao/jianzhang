import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jianzhang_pilot/budget_status.dart';
import 'package:jianzhang_pilot/ledger.dart';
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
      messenger.setMockMethodCallHandler(
        LedgerStorage.channel,
        (_) async => jsonEncode({'book': book}),
      );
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

      await tester.tap(
        find.byWidgetPredicate(
          (widget) => widget is Semantics && widget.properties.label == '记一笔',
        ),
      );
      await tester.pumpAndSettle();
      final noteField = find.byKey(const ValueKey('entry-note'));
      final amountField = find.byKey(const ValueKey('entry-amount'));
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
      expect(tester.getSize(typeButton), tester.getSize(presetButton));
      final presetMenu = await _openCapsuleMenu(tester, presetButton);
      expect(presetMenu.placement, prism.PopupPlacement.overAnchorEnd);
      await tester.tap(find.text('工作餐'));
      await tester.pumpAndSettle();
      expect(tester.widget<prism.TextField>(noteField).controller?.text, '午餐');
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
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('entry-amount')), findsNothing);
      await tester.tap(lunch);
      await tester.pumpAndSettle();
      expect(find.text('编辑账目'), findsOneWidget);
      expect(
        tester.getRect(noteField).right,
        lessThan(tester.getRect(amountField).left),
      );
      expect(tester.widget<prism.TextField>(noteField).controller?.text, '午餐');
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
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(LedgerStorage.channel, (call) async {
        calls.add(call.method);
        if (call.method == 'remove')
          current.removeWhere((row) => row['id'] == call.arguments);
        if (call.method == 'undo') current = entries.toList();
        if (call.method == 'group') groupDraft = call.arguments as Map;
        return jsonEncode({
          'book': {
            'entries': current,
            'groups': [
              {
                'id': 4,
                'name': '周末旅行',
                'members': [
                  {'id': 'm1', 'name': '小王'},
                  {'id': 'm2', 'name': '小李'},
                ],
                'bills': [],
                'settled': [],
              },
            ],
            'accounts': [
              {'id': 'cash', 'name': '现金', 'opening': 0},
            ],
            'categories': [
              {'id': 'e0', 'name': '餐饮', 'type': 'expense'},
            ],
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

      await tester.tap(dock('统计'));
      await tester.pumpAndSettle();
      expect(find.text('支付方式占比'), findsOneWidget);
      await tester.tap(dock('AA 账单'));
      await tester.pumpAndSettle();
      expect(find.text('周末旅行'), findsOneWidget);
      await tester.tap(find.text('新建账单组'));
      await tester.pumpAndSettle();
      expect(
        ModalRoute.of(tester.element(find.text('保存'))),
        isA<prism.CardPageRoute<Object?>>(),
      );
      Finder editable(String key) => find.descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.byType(EditableText),
      );
      final memberInput = editable('aa-member-name');
      Future<void> addMember(String name) async {
        await tester.tap(find.text('添加成员'));
        await tester.pumpAndSettle();
        expect(find.text('成员姓名'), findsOneWidget);
        expect(memberInput, findsOneWidget);
        await tester.enterText(memberInput, name);
        await tester.tap(find.text('添加'));
        await tester.pumpAndSettle();
      }

      expect(find.text('账单组名称'), findsOneWidget);
      expect(find.text('成员 · 0 人'), findsOneWidget);
      await tester.enterText(editable('aa-group-name'), '郊游');
      await addMember('小陈');
      expect(find.text('成员 · 1 人'), findsOneWidget);
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(find.text('请至少添加 2 位成员'), findsOneWidget);
      expect(groupDraft, isNull);
      await addMember('小林');
      await addMember('临时');
      await tester.tap(
        find.byWidgetPredicate(
          (widget) => widget is prism.IconButton && widget.tooltip == '移除临时',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('成员 · 2 人'), findsOneWidget);
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(groupDraft, {
        'id': null,
        'name': '郊游',
        'names': {},
        'additions': ['小陈', '小林'],
      });
      await tester.tap(find.text('周末旅行'));
      await tester.pumpAndSettle();
      expect(find.text('待结清'), findsOneWidget);
      expect(dock('账本').hitTestable(), findsNothing);
      await tester.tap(find.text('成员'));
      await tester.pumpAndSettle();
      expect(find.text('编辑账单组'), findsOneWidget);
      expect(find.text('成员 · 2 人'), findsOneWidget);
      await tester.tap(find.text('小李'));
      await tester.pumpAndSettle();
      expect(find.text('编辑成员'), findsOneWidget);
      await tester.enterText(memberInput, '小李同学');
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      await addMember('小周');
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(groupDraft, {
        'id': 4,
        'name': '周末旅行',
        'names': {'m1': '小王', 'm2': '小李同学'},
        'additions': ['小周'],
      });
      await tester.tap(
        find.byWidgetPredicate(
          (widget) =>
              widget is prism.AppBarActionButton &&
              widget.data.tooltip == '添加费用',
        ),
      );
      await tester.pumpAndSettle();
      final feeName = find.byKey(const ValueKey('fee-name'));
      final feeAmount = find.byKey(const ValueKey('fee-amount'));
      expect(
        tester.getRect(feeName).right,
        lessThan(tester.getRect(feeAmount).left),
      );
      expect(tester.getRect(feeName).top, tester.getRect(feeAmount).top);
      expect(tester.getSize(feeName).height, tester.getSize(feeAmount).height);
      expect(
        tester.getSize(find.byKey(const ValueKey('fee-amount'))).height,
        lessThanOrEqualTo(56),
      );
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
      messenger.setMockMethodCallHandler(LedgerStorage.channel, (call) async {
        if (call.method == 'setGlass') mode = call.arguments as String;
        if (call.method == 'setAppearance')
          appearance = call.arguments as String;
        if (call.method == 'setting') {
          final args = call.arguments as Map;
          headerStatus = {'mode': args['mode']};
        }
        return jsonEncode({
          'book': {
            if (headerStatus != null) 'headerStatus': headerStatus,
            'budget': 100000,
            'accounts': [
              {'id': 'cash', 'name': '现金'},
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
      await tester.tap(find.text('隐藏'));
      await tester.pumpAndSettle();
      expect(tester.widget<HeaderLabel>(preview).status, isEmpty);
      await tester.tap(find.text('预算勋章'));
      await tester.pumpAndSettle();
      expect(tester.widget<HeaderLabel>(preview).status, '本月暂无支出');
      expect(find.text('Lv.3 · 省钱达人'), findsOneWidget);
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(headerStatus, {'mode': 'medal'});
      await tester.pump(const Duration(milliseconds: 1200));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('本月暂无支出'), findsOneWidget);
    },
  );
}
