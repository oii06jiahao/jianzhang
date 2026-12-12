import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';

typedef Record = Map<String, dynamic>;
typedef ArchiveGroup = ({
  (String, Object) key,
  String title,
  List<Record> rows,
});
typedef AaOrigin = ({
  String label,
  String group,
  String title,
  int? singleId,
  String billTitle,
  String? billDate,
});

class AaProgress {
  const AaProgress(this.pending, this.settled);
  final int pending;
  final int settled;
  bool get isSettled => pending == 0;
  int get percent => isSettled ? 100 : settled * 100 ~/ (settled + pending);
}

class AaDisplay {
  const AaDisplay([this.data = const {}]);
  final Record data;
  String get titleMode => data['titleMode'] as String? ?? 'ledger';
  String get dateMode => data['dateMode'] as String? ?? 'none';
  String get groupMode => data['groupMode'] as String? ?? 'cash';
  bool get showOrigin => data['showOrigin'] as bool? ?? true;

  String titleFor(AaOrigin origin, Record entry, String fallback) {
    final note = (entry['note'] as String).trim();
    return switch (titleMode) {
      'bill' => origin.billTitle,
      'flow' =>
        entry['aaAdvance'] != null ? '垫付 · ${origin.billTitle}' : origin.title,
      _ =>
        note.isEmpty ||
                (entry['aaSettlement'] != null && note.startsWith('AA 结清 · '))
            ? origin.title
            : fallback,
    };
  }

  String? subtitleFor(AaOrigin origin, Record entry) {
    final showBillDate =
        origin.billDate != null &&
        (dateMode == 'bill' ||
            (dateMode == 'both' && origin.billDate != entry['date']));
    final parts = [
      if (showOrigin)
        origin.singleId == null
            ? '${origin.label} · ${origin.group}'
            : origin.label,
      if (dateMode == 'cash' || dateMode == 'both') '入账 ${entry['date']}',
      if (showBillDate) '原账 ${origin.billDate}',
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  String archiveDate(Record entry, AaOrigin? origin) =>
      (groupMode == 'billDate' ? origin?.billDate : null) ??
      entry['date'] as String;

  List<ArchiveGroup> archiveGroups(
    Iterable<Record> rows,
    AaOrigin? Function(Record) originFor,
  ) {
    final dated = [for (final row in rows) (row: row, origin: originFor(row))]
      ..sort((a, b) {
        final order = archiveDate(
          b.row,
          b.origin,
        ).compareTo(archiveDate(a.row, a.origin));
        if (order != 0) return order;
        final cashOrder = (b.row['date'] as String).compareTo(
          a.row['date'] as String,
        );
        return cashOrder == 0
            ? (b.row['id'] as int).compareTo(a.row['id'] as int)
            : cashOrder;
      });
    final groups = <(String, Object), ArchiveGroup>{};
    for (final item in dated) {
      final origin = item.origin;
      final aaId = groupMode == 'bill' ? origin?.singleId : null;
      final day = archiveDate(item.row, origin);
      final (String, Object) key = aaId == null ? ('day', day) : ('aa', aaId);
      final group = groups.putIfAbsent(
        key,
        () => (
          key: key,
          title: aaId == null ? day : 'AA · ${origin!.billTitle}',
          rows: <Record>[],
        ),
      );
      group.rows.add(item.row);
    }
    return groups.values.toList();
  }
}

const typeNames = {'expense': '支出', 'income': '收入', 'transfer': '转账'};

String dateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

String get today => dateKey(DateTime.now());
String get thisMonth => today.substring(0, 7);
String amountText(int cents) =>
    '${cents < 0 ? '−' : ''}${cents.abs() ~/ 100}.${(cents.abs() % 100).toString().padLeft(2, '0')}';

String moneyText(int cents) =>
    '${cents < 0 ? '−' : ''}¥${amountText(cents.abs())}';
Iterable<Record> records(Object? value) =>
    (value as List? ?? const []).cast<Record>();
Record? recordAt(Iterable<Record> list, Object? id) =>
    list.where((item) => item['id'] == id).firstOrNull;

class Ledger {
  Ledger(Record result)
    : book = result['book'] as Record,
      _aaProgress = result['aaProgress'] as Record? ?? const {},
      fault = result['fault'] == true,
      changed = result['changed'] == true,
      undoToken = result['undoToken'] as int?;

  final Record book;
  late final String entriesSnapshot = jsonEncode(book['entries'] ?? const []);
  final Record _aaProgress;
  final bool fault;
  late final aaDisplay = AaDisplay(book['aaDisplay'] as Record? ?? const {});
  AaProgress? aaProgress(int id) {
    final row = _aaProgress['$id'] as Record?;
    return row == null
        ? null
        : AaProgress(row['pending'] as int, row['settled'] as int);
  }

  final bool changed;
  final int? undoToken;

  late final Map<String, int> _balances = _accountBalances();
  int balance(String id) => _balances[id] ?? 0;

  Map<String, int> _accountBalances() {
    final balances = {
      for (final row in rows('accounts'))
        row['id'] as String: row['opening'] as int? ?? 0,
    };
    for (final row in rows('entries')) {
      final cents = row['cents'] as int;
      final from = row['account'] as String;
      final type = row['type'];
      balances[from] =
          (balances[from] ?? 0) + (type == 'income' ? cents : -cents);
      if (type == 'transfer') {
        final to = row['to'] as String;
        balances[to] = (balances[to] ?? 0) + cents;
      }
    }
    return balances;
  }

  Iterable<Record> rows(String key) => records(book[key]);

  Map<String, String> names(String key) => {
    for (final row in rows(key)) row['id'] as String: row['name'] as String,
  };

  late final _aaIds = {for (final row in rows('aaEntries')) row['id'] as int};
  late final _aaCategories = {
    for (final row in rows('entries'))
      if (row['aaAdvance'] != null) row['aaAdvance']: row['category'] as String,
  };
  String? aaCategory(Record bill) =>
      (bill['category'] as String?) ?? _aaCategories[bill['id']];

  int? _singleAaId(Record group) {
    final id = group['id'] as int;
    return _aaIds.contains(id) ? id : null;
  }

  late final Map<int, AaOrigin> _aaOrigins = {
    for (final group in [...rows('groups'), ...rows('aaEntries')]) ...{
      for (final bill in records(group['bills']))
        if (bill['advanceMember'] != null)
          bill['id'] as int: (
            label: 'AA 垫付',
            group: (group['sourceName'] ?? group['name']) as String,
            title: bill['title'] as String,
            billTitle: bill['title'] as String,
            billDate: bill['date'] as String?,
            singleId: _singleAaId(group),
          ),
      for (final payment in records(group['settled']))
        if (payment['selfId'] != null)
          payment['id'] as int: (
            label: 'AA 结清',
            group: (group['sourceName'] ?? group['name']) as String,
            title: _settlementTitle(group, payment),
            billTitle:
                (recordAt(
                          records(group['bills']),
                          payment['billId'],
                        )?['title'] ??
                        group['name'])
                    as String,
            billDate:
                recordAt(records(group['bills']), payment['billId'])?['date']
                    as String?,
            singleId: _singleAaId(group),
          ),
    },
  };

  static String _settlementTitle(Record group, Record payment) {
    final outgoing = payment['selfId'] == payment['from'];
    final other = recordAt(
      records(group['members']),
      payment[outgoing ? 'to' : 'from'],
    );
    return outgoing
        ? '结清付给${other?['name'] ?? '成员'}'
        : '收到${other?['name'] ?? '成员'}结清';
  }

  AaOrigin? aaOrigin(Record entry) =>
      _aaOrigins[entry['aaAdvance'] ?? entry['aaSettlement']];

  List<Record> search(
    String month,
    String type,
    String query, {
    bool useArchiveDate = false,
  }) {
    final accounts = names('accounts');
    final categories = names('categories');
    final needle = query.trim().toLowerCase();
    final found = rows('entries').where((entry) {
      final date = useArchiveDate
          ? aaDisplay.archiveDate(entry, aaOrigin(entry))
          : entry['date'] as String;
      if (month.isNotEmpty && !date.startsWith(month)) {
        return false;
      }
      if (type.isNotEmpty && entry['type'] != type) return false;
      final cents = entry['cents'] as int;
      final aa = aaOrigin(entry);
      return needle.isEmpty ||
          [
            entry['note'] as String?,
            amountText(cents),
            '¥${amountText(cents)}',
            (cents / 100).toString(),
            accounts[entry['account']],
            accounts[entry['to']],
            categories[entry['category']],
            typeNames[entry['type']],
            aa?.label,
            aa?.group,
            aa?.title,
            aa?.billTitle,
            aa?.billDate,
          ].whereType<String>().any(
            (value) => value.toLowerCase().contains(needle),
          );
    }).toList();
    found.sort((a, b) {
      final order = (b['date'] as String).compareTo(a['date'] as String);
      return order == 0 ? (b['id'] as int).compareTo(a['id'] as int) : order;
    });
    return found;
  }
}

class LedgerStorage {
  const LedgerStorage();

  static const channel = MethodChannel('jianzhang/ledger');

  Future<Ledger> call(String method, [Object? arguments]) async {
    return Ledger(await request(method, arguments));
  }

  Future<Record> request(String method, [Object? arguments]) async {
    final raw = await channel.invokeMethod<String>(method, arguments);
    if (raw == null) throw StateError('无法读取本地账本');
    final result = jsonDecode(raw) as Record;
    if (result['error'] case final String message) throw StateError(message);
    return result;
  }

  Future<String?> readBackup() => channel.invokeMethod<String>('readBackup');
  Future<bool?> writeBackup(String content) =>
      channel.invokeMethod<bool>('writeBackup', content);

  Future<void> playEntrySound() async {
    try {
      await channel.invokeMethod<void>('playEntrySound');
    } on PlatformException {
      // Sound is optional after the ledger has saved successfully.
    } on MissingPluginException {
      // Audio feedback is provided by the Android host.
    }
  }
}

class LedgerSession extends ValueNotifier<Ledger?> {
  LedgerSession() : super(null);
  final storage = const LedgerStorage();
  bool busy = false;
  VoidCallback? onImported;

  Future<Ledger?> mutate(String operation, [Object? data]) async {
    if (busy) return null;
    busy = true;
    try {
      final next = await storage.call(operation, data);
      if (operation == 'importBackup' && next.changed) onImported?.call();
      value = next;
      return next;
    } finally {
      busy = false;
    }
  }
}

String errorText(Object error) => switch (error) {
  StateError(:final message) => message,
  PlatformException(:final message?) => message,
  _ => '账本操作失败，请重试',
};
