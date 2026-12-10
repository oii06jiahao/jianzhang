import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';

typedef Record = Map<String, dynamic>;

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
      fault = result['fault'] == true,
      changed = result['changed'] == true,
      undoToken = result['undoToken'] as int?;

  final Record book;
  final bool fault;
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

  List<Record> search(String month, String type, String query) {
    final accounts = names('accounts');
    final categories = names('categories');
    final needle = query.trim().toLowerCase();
    final found = rows('entries').where((entry) {
      if (month.isNotEmpty && !(entry['date'] as String).startsWith(month)) {
        return false;
      }
      if (type.isNotEmpty && entry['type'] != type) return false;
      final cents = entry['cents'] as int;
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
