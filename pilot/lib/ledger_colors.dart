import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import 'budget_status.dart';

bool _dark(BuildContext context) =>
    prism.Theme.of(context).brightness == Brightness.dark;

Color? amountColor(BuildContext context, String? type) {
  final dark = _dark(context);
  return switch (type) {
    'expense' => dark ? const Color(0xffec939a) : const Color(0xffa13b45),
    'income' => dark ? const Color(0xff83c8a6) : const Color(0xff24684a),
    _ => null,
  };
}

String? balanceType(int cents) => switch (cents) {
  > 0 => 'income',
  < 0 => 'expense',
  _ => null,
};

Color budgetStandingColor(BuildContext context, BudgetStanding standing) {
  final dark = _dark(context);
  return switch (standing.level) {
    1 => dark ? const Color(0xffdda58a) : const Color(0xff8c4d37),
    2 => dark ? const Color(0xffbac9dc) : const Color(0xff52647a),
    3 => dark ? const Color(0xffe9c779) : const Color(0xff805800),
    _ => amountColor(context, 'expense')!,
  };
}

const statusTextColors = [
  ('auto', '跟随主题'),
  ('blue', '雾蓝'),
  ('teal', '松绿'),
  ('violet', '灰紫'),
  ('rose', '玫瑰棕'),
];

Color? statusTextColor(BuildContext context, Object? name) {
  final dark = _dark(context);
  return switch (name) {
    'blue' => dark ? const Color(0xffa9c7ee) : const Color(0xff375f92),
    'teal' => dark ? const Color(0xff9cc7bb) : const Color(0xff36675c),
    'violet' => dark ? const Color(0xffc7b9e4) : const Color(0xff675780),
    'rose' => dark ? const Color(0xffddb3b5) : const Color(0xff84535a),
    _ => null,
  };
}
