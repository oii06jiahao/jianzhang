import 'package:prism_ui/icons/icons.dart';

/// The ledger's 24-unit line icons, redrawn from the original WebView set.
abstract final class LedgerIcons {
  static const book = Glyph([
    GlyphBox(4.5, 3.5, 19.5, 20.5, 3, role: GlyphRole.line),
    GlyphPath('M8.5 4v16M12 8.5h4m-4 3.5h4m-4 3.5h2.5', role: GlyphRole.line),
  ]);
  static const stats = Glyph([GlyphPath('M4 19.5h16M7 16v-4m5 4V7m5 9V4')]);
  static const person = Glyph([
    GlyphCircle(12, 7.5, 3.5, role: GlyphRole.line),
    GlyphPath(
      'M5 20v-1.5a5 5 0 0 1 5-5h4a5 5 0 0 1 5 5V20',
      role: GlyphRole.line,
    ),
  ]);
  static const aa = Glyph([
    GlyphCircle(9, 8, 3),
    GlyphPath(
      'M3.5 19v-2a4 4 0 0 1 4-4h3a4 4 0 0 1 4 4v2m2-6a4 4 0 0 1 4 4v2M15 5a3 3 0 1 1 0 6',
    ),
  ]);
  static const settings = Glyph([
    GlyphPath('M4 7h4m4 0h8M4 17h9m4 0h3'),
    GlyphCircle(10, 7, 2),
    GlyphCircle(15, 17, 2),
  ]);
  static const info = Glyph([
    GlyphCircle(12, 12, 8, role: GlyphRole.line),
    GlyphPath('M12 11v5', role: GlyphRole.line),
    GlyphCircle(12, 8, 0.9, role: GlyphRole.line, solid: true),
  ]);
  static const alert = Glyph([
    GlyphCircle(12, 12, 8, role: GlyphRole.line),
    GlyphPath('M12 7.5v5', role: GlyphRole.line),
    GlyphCircle(12, 15.9, .9, role: GlyphRole.line, solid: true),
  ]);
  static const plus = Glyph([GlyphPath('M5 12h14M12 5v14')]);
  static const right = Glyph([
    GlyphPath('m9 6 6 6-6 6'),
  ], matchTextDirection: true);
  static const left = Glyph([
    GlyphPath('m15 6-6 6 6 6'),
  ], matchTextDirection: true);
  static const down = Glyph([GlyphPath('m6 9 6 6 6-6')]);
  static const calendar = Glyph([
    GlyphBox(4, 6, 20, 20, 2.5, role: GlyphRole.line),
    GlyphPath('M4 10.5h16M8 4v4m8-4v4m-8 7.5h2m4 0h2', role: GlyphRole.line),
  ]);
  static const receipt = Glyph([
    GlyphPath('M6 3.5h12v17l-3-2-3 2-3-2-3 2zM9 8h6m-6 4h6m-6 4h3'),
  ]);
  static const scan = Glyph([
    GlyphPath(
      'M8 4H5a1 1 0 0 0-1 1v3m12-4h3a1 1 0 0 1 1 1v3M4 16v3a1 1 0 0 0 1 1h3m12-4v3a1 1 0 0 1-1 1h-3M8 10h8m-8 4h5',
    ),
  ]);
  static const income = Glyph([GlyphPath('M12 4v12m-4-4 4 4 4-4M5 20h14')]);
  static const expense = Glyph([GlyphPath('M12 20V8m-4 4 4-4 4 4M5 4h14')]);
  static const transfer = Glyph([
    GlyphPath('M4 8h15m-4-4 4 4-4 4M20 16H5m4-4-4 4 4 4'),
  ]);
  static const card = Glyph([
    GlyphPath(
      'M6 5.5H18a2.5 2.5 0 0 1 2.5 2.5V16a2.5 2.5 0 0 1 -2.5 2.5H6a2.5 2.5 0 0 1 -2.5 -2.5V8a2.5 2.5 0 0 1 2.5 -2.5z',
    ),
    GlyphPath('M4 10h16m-12 5h3'),
  ]);
  static const cash = Glyph([
    GlyphPath(
      'M5 6H19a2 2 0 0 1 2 2V16a2 2 0 0 1 -2 2H5a2 2 0 0 1 -2 -2V8a2 2 0 0 1 2 -2z',
    ),
    GlyphCircle(12, 12, 2.4),
    GlyphPath('M6 10v4m12-4v4'),
  ]);
  static const food = Glyph([
    GlyphPath(
      'M4 12h16c-.6 4.4-3.7 7-8 7s-7.4-2.6-8-7ZM8.5 20h7M9 5l9 4M12 4l7 3',
    ),
  ]);
  static const transit = Glyph([
    GlyphPath(
      'M8 4h8a3 3 0 0 1 3 3v9a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V7a3 3 0 0 1 3-3Z',
    ),
    GlyphPath('M5 11h14M8 14.5h1m6 0h1M8 18l-1 2m9-2 1 2'),
  ]);
  static const shopping = Glyph([
    GlyphPath(
      'M6 8h12l1 10a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2L6 8ZM9 9V7a3 3 0 0 1 6 0v2',
    ),
  ]);
  static const home = Glyph([
    GlyphPath(
      'm4 11 8-7 8 7M6 10v8a2 2 0 0 0 2 2h8a2 2 0 0 0 2-2v-8m-8 10v-6h4v6',
    ),
  ]);
  static const play = Glyph([
    GlyphBox(4, 6, 20, 18, 3),
    GlyphPath('m10 9 5 3-5 3z'),
  ]);
  static const health = Glyph([
    GlyphBox(5, 5, 19, 19, 4),
    GlyphPath('M12 8.5v7m-3.5-3.5h7'),
  ]);
  static const clock = Glyph([
    GlyphCircle(12, 12, 8, role: GlyphRole.line),
    GlyphPath('M12 7v5l3 2', role: GlyphRole.line),
  ]);
  static const archive = Glyph([GlyphPath('M4 5h16v4H4zM6 9v10h12V9m-8 4h4')]);
  static const check = Glyph([GlyphPath('m5 12 5 5L19 8')]);
  static const spark = Glyph([
    GlyphPath('M12 2.5 14.6 9l6.9 3-6.9 2.6L12 21.5l-2.6-6.9L2.5 12l6.9-3z'),
  ]);
  static const drop = Glyph([
    GlyphPath(
      'M12 3c3.6 3.8 7 7.4 7 11a7 7 0 0 1-14 0c0-3.6 3.4-7.2 7-11z',
      role: GlyphRole.line,
    ),
    GlyphPath('M8.5 14a3.5 3.5 0 0 0 3.5 3.5', role: GlyphRole.line),
  ]);
  static const appearance = Glyph([
    GlyphCircle(12, 12, 8, role: GlyphRole.line),
    GlyphPath('M12 4v16m3-12v8m2.5-5.5v3', role: GlyphRole.line),
  ]);
  static const medal = Glyph([
    GlyphCircle(12, 13.5, 5, role: GlyphRole.line),
    GlyphPath(
      'm8.5 10-3-6h4l2.5 4.5L14.5 4h4l-3 6m-5.5 3.5 1.4 1.5 2.7-2.9',
      role: GlyphRole.line,
    ),
  ]);
  static const sun = Glyph([
    GlyphCircle(12, 12, 4, role: GlyphRole.line),
    GlyphPath(
      'M12 2v2m0 16v2M2 12h2m16 0h2M5 5l1.4 1.4m11.2 11.2L19 19M5 19l1.4-1.4M17.6 6.4 19 5',
    ),
  ]);
  static const moon = Glyph([
    GlyphPath('M20.7 14.3A8.8 8.8 0 0 1 9.7 3.3a8.8 8.8 0 1 0 11 11z'),
  ]);
  static const heart = Glyph([
    GlyphPath('M12 20 4.9 13a4.5 4.5 0 1 1 7.1-5.4A4.5 4.5 0 1 1 19.1 13z'),
  ]);
  static const preset = Glyph([
    GlyphPath('M7 4h10a2 2 0 0 1 2 2v14l-7-4-7 4V6a2 2 0 0 1 2-2Z'),
    GlyphPath('M9 8h6m-6 3h4'),
  ]);
  static const trash = Glyph([
    GlyphPath('M4.5 7h15m-11-3h7m-9 3 .9 13h9.2l.9-13M10 10.5v6m4-6v6'),
  ]);
  static const basket = Glyph([
    GlyphPath(
      'M4 9h16m-15 0 1.4 8.7A2 2 0 0 0 8.4 19.5h7.2a2 2 0 0 0 2-1.8L19 9',
    ),
    GlyphPath('M8 9l2.5-5m5.5 5-2.5-5m-4 8.5v3m5-3v3'),
  ]);
  static const shirt = Glyph([
    GlyphPath('M9 4.5 4.5 7l2 4 2.5-1V19h6v-9l2.5 1 2-4L15 4.5a3 3 0 0 1-6 0Z'),
  ]);
  static const wifi = Glyph([
    GlyphPath(
      'M4 8.5a13 13 0 0 1 16 0M6.5 12a9 9 0 0 1 11 0M9 15.5a5 5 0 0 1 6 0',
    ),
    GlyphCircle(12, 19, .8, solid: true),
  ]);
  static const gift = Glyph([
    GlyphBox(4, 9, 20, 13, 1.2),
    GlyphPath('M6 13v6h12v-6m-6-4v10'),
    GlyphPath(
      'M12 9H9a2.5 2.5 0 1 1 0-5c1.8 0 3 2.6 3 5h3a2.5 2.5 0 1 0 0-5c-1.8 0-3 2.6-3 5Z',
    ),
  ]);
  static const plane = Glyph([
    GlyphPath('M4 11.5 20 5l-5.5 14-3-6-7.5-1.5ZM11.5 13 20 5'),
  ]);
  static const dumbbell = Glyph([
    GlyphBox(6.5, 7.5, 9.5, 16.5, 1),
    GlyphBox(14.5, 7.5, 17.5, 16.5, 1),
    GlyphPath('M4 10v4m16-4v4m-10.5-2h5'),
  ]);
  static const device = Glyph([
    GlyphBox(6.5, 4, 17.5, 20, 3),
    GlyphPath('M10 7h4m-3.5 10h3'),
  ]);
  static const paw = Glyph([
    GlyphCircle(6, 9.5, 1.4),
    GlyphCircle(10, 6.5, 1.4),
    GlyphCircle(14, 6.5, 1.4),
    GlyphCircle(18, 9.5, 1.4),
    GlyphPath(
      'M7.5 16c0-2.6 2.5-4.5 4.5-4.5s4.5 1.9 4.5 4.5c0 1.7-1.2 2.5-2.6 2.5-.8 0-1.2-.3-1.9-.3s-1.1.3-1.9.3c-1.4 0-2.6-.8-2.6-2.5Z',
    ),
  ]);
  static const award = Glyph([
    GlyphCircle(12, 9, 4.5),
    GlyphPath('M9 12.5 7.5 20l4.5-2 4.5 2-1.5-7.5m-4.3-3.6 1 1 1.7-1.8'),
  ]);
  static const trend = Glyph([GlyphPath('M4 16l5-5 3 3 7-8m-5 0h5v5')]);
  static const education = Glyph([
    GlyphPath(
      'M12 6.5C10 5 7 5 4 6v12c3-1 6-1 8 1 2-2 5-2 8-1V6c-3-1-6-1-8 .5Zm0 0V19',
    ),
  ]);
  static const salary = Glyph([
    GlyphBox(4, 7.5, 20, 19, 3),
    GlyphPath(
      'M9 7.5V6a1.5 1.5 0 0 1 1.5-1.5h3A1.5 1.5 0 0 1 15 6v1.5M4 12h16m-9 0v2h2v-2',
    ),
  ]);
  static const sideJob = Glyph([
    GlyphBox(5, 4.5, 19, 19.5, 3),
    GlyphPath('M8.5 9h7m-7 3.5h7m-7 3.5H12'),
  ]);
  static const other = Glyph([
    GlyphBox(4.5, 4.5, 19.5, 19.5, 5),
    GlyphCircle(8, 12, .85, solid: true),
    GlyphCircle(12, 12, .85, solid: true),
    GlyphCircle(16, 12, .85, solid: true),
  ]);
  static const grid = Glyph([
    GlyphPath('M4 4h7v7H4zM13 4h7v7h-7zM4 13h7v7H4zM13 13h7v7h-7z'),
  ]);
  static const service = Glyph([
    GlyphPath('M7 14a5 5 0 1 1 10 0m-12 1h14M9 18h6m-3-12V4'),
  ]);
  static const utility = Glyph([
    GlyphBox(5, 3.5, 19, 20.5, 3),
    GlyphPath('m13.5 7-4 5h5l-4 5'),
  ]);
  static const shield = Glyph([
    GlyphPath('m12 3 7 3v5c0 4.6-2.6 8-7 10-4.4-2-7-5.4-7-10V6zM9 12l2 2 4-4'),
  ]);
  static const refund = Glyph([
    GlyphPath('M9 6 5 10l4 4M5 10h9a4 4 0 0 1 0 8h-4'),
  ]);
  static const storefront = Glyph([
    GlyphPath('M5 11v8h14v-8M3.5 9l2-4h13l2 4v2H3.5zM10 19v-4h4v4'),
  ]);

  static Glyph category(String id) => switch (id) {
    'e0' => food,
    'e1' => transit,
    'e2' => shopping,
    'e3' => home,
    'e4' => play,
    'e5' => health,
    'e7' => basket,
    'e8' => shirt,
    'e9' => wifi,
    'e10' => education,
    'e11' => gift,
    'e12' => plane,
    'e13' => dumbbell,
    'e14' => device,
    'e15' => paw,
    'e16' => service,
    'e17' => utility,
    'e18' => shield,
    'e19' => heart,
    'e20' => gift,
    'e21' => refund,
    'i0' => salary,
    'i1' => award,
    'i3' => sideJob,
    'i4' => trend,
    'i5' => gift,
    'i6' || 'i8' => storefront,
    'i7' => transfer,
    'i9' => refund,
    'i10' => person,
    _ => other,
  };
}
