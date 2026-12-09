import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/tr.dart';
import 'plus.dart';

/// One look of the statement: its colour, its head, where the logo sits, the table's lines,
/// and the words of its title, columns and last line. Eight come ready; a member makes his own.
class StatementStyle {
  String id, name;
  int color; // the main colour (ARGB)
  int head; // 0 a framed title, 1 a band of colour, 2 a quiet line, 3 the logo large in the middle
  int logoAt; // 0 at the start, 1 in the middle, 2 at the end
  bool zebra; // every other row lightly tinted
  bool grid; // all the table's lines, or only the lines between rows
  bool words; // the balance written in a box under each table
  String title, footer;
  Map<String, String> cols; // date, note, toMe, iOwe, run
  final bool builtIn;
  /// A printed look in black and white: 0 none (a look of colour), 1 classic, 2 compact, 3 formal
  /// with the shop's head, 4 invoice with the line's number, 5 brief with one signed amount.
  final int prt;

  StatementStyle({
    required this.id,
    required this.name,
    required this.color,
    this.head = 0,
    this.logoAt = 0,
    this.zebra = false,
    this.grid = true,
    this.words = true,
    this.title = '',
    this.footer = '',
    Map<String, String>? cols,
    this.builtIn = false,
    this.prt = 0,
  }) : cols = cols ?? {};

  bool get printed => prt > 0;

  /// The column's name: his own word when he wrote one, else the usual.
  String col(String k) {
    final v = (cols[k] ?? '').trim();
    if (v.isNotEmpty) return v;
    return switch (k) {
      'date' => tr('التاريخ'),
      'note' => tr('التفاصيل'),
      'toMe' => tr('عنده لي'),
      'iOwe' => tr('عندي له'),
      _ => tr('الرصيد'),
    };
  }

  String get titleOrUsual => title.trim().isEmpty ? tr('كشف حساب') : title.trim();

  StatementStyle copy({required String id, required String name}) => StatementStyle(
      id: id, name: name, color: color, head: head, logoAt: logoAt, zebra: zebra, grid: grid, words: words, title: title, footer: footer, cols: Map.of(cols), prt: prt);

  Map<String, dynamic> toJson() =>
      {'id': id, 'n': name, 'c': color, 'h': head, 'l': logoAt, 'z': zebra, 'g': grid, 'w': words, 't': title, 'f': footer, 'cols': cols, if (prt > 0) 'p': prt};

  factory StatementStyle.fromJson(Map<String, dynamic> j) => StatementStyle(
        id: j['id'] as String,
        name: (j['n'] ?? '') as String,
        color: (j['c'] as num?)?.toInt() ?? 0xFF9C7A2C,
        head: (j['h'] as num?)?.toInt() ?? 0,
        logoAt: (j['l'] as num?)?.toInt() ?? 0,
        zebra: j['z'] == true,
        grid: j['g'] != false,
        words: j['w'] != false,
        title: (j['t'] ?? '') as String,
        footer: (j['f'] ?? '') as String,
        cols: ((j['cols'] ?? const {}) as Map).map((k, v) => MapEntry('$k', '$v')),
        prt: (j['p'] as num?)?.toInt() ?? 0,
      );
}

/// The colours offered for a statement.
const kStyleColors = <int>[
  0xFF9C7A2C, 0xFF2E7D5B, 0xFF1F3A5F, 0xFF7A2333, 0xFF0F7C86, 0xFF5B3E96,
  0xFF1B1B1B, 0xFF4A5568, 0xFFB5542B, 0xFF2F6FB0, 0xFF8A6D1F, 0xFF3F6B2A,
];

/// The member's things that change the look: the app's icon, and the statements (their looks,
/// the shop's logo, its name and line). Kept on the phone.
class Perks extends ChangeNotifier {
  Perks._();
  static final Perks I = Perks._();

  static const _ch = MethodChannel('ledger/icon');

  /// The icons, as their colours are named in the build (tool/make_icon.py).
  static const icons = ['gold', 'silver', 'emerald', 'sapphire', 'ruby', 'rose', 'violet', 'pearl'];
  static String iconName(String k) => switch (k) {
        'gold' => tr('الذهبي'),
        'silver' => tr('الفضي'),
        'emerald' => tr('الزمردي'),
        'sapphire' => tr('الياقوتي الأزرق'),
        'ruby' => tr('العقيقي'),
        'rose' => tr('الذهب الوردي'),
        'violet' => tr('البنفسجي'),
        _ => tr('اللؤلؤي'),
      };

  /// Changing the icon is offered on the phones only.
  static bool get iconsOffered => !kIsWeb && (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android);

  String icon = 'gold';
  final List<StatementStyle> own = [];
  String selected = 'classic';
  Uint8List? logo; // ready to print: the background taken away
  Uint8List? logoSrc; // as he gave it, to be prepared again in another colour
  int logoTint = 0; // 0 its own colours, 1 the statement's colour, 2 black
  String shopName = '', shopLine = '';
  bool _loaded = false;

  /// Looks like a statement printed on paper: black and white, a full grid, the head on every page.
  static final List<StatementStyle> printedLooks = [
    StatementStyle(id: 'p_classic', name: 'كلاسيكي', color: 0xFF000000, prt: 1, builtIn: true),
    StatementStyle(id: 'p_compact', name: 'كلاسيكي مضغوط', color: 0xFF000000, prt: 2, builtIn: true),
    StatementStyle(id: 'p_formal', name: 'رسمي', color: 0xFF000000, prt: 3, builtIn: true),
    StatementStyle(id: 'p_invoice', name: 'فاتورة', color: 0xFF000000, prt: 4, builtIn: true),
    StatementStyle(id: 'p_brief', name: 'مختصر', color: 0xFF000000, prt: 5, builtIn: true),
  ];

  static final List<StatementStyle> builtIn = [
    StatementStyle(id: 'classic', name: 'الذهبي', color: 0xFF9C7A2C, head: 0, builtIn: true),
    StatementStyle(id: 'trader', name: 'التاجر', color: 0xFF2E7D5B, head: 1, zebra: true, grid: false, builtIn: true),
    StatementStyle(id: 'formal', name: 'الرسمي', color: 0xFF1F3A5F, head: 2, logoAt: 2, builtIn: true),
    StatementStyle(id: 'garnet', name: 'العنّابي', color: 0xFF7A2333, head: 1, zebra: true, grid: false, logoAt: 2, builtIn: true),
    StatementStyle(id: 'plain', name: 'البسيط', color: 0xFF4A5568, head: 2, grid: false, builtIn: true),
    StatementStyle(id: 'teal', name: 'الفيروزي', color: 0xFF0F7C86, head: 3, logoAt: 1, zebra: true, grid: false, builtIn: true),
    StatementStyle(id: 'onyx', name: 'الأسود الأنيق', color: 0xFF1B1B1B, head: 1, builtIn: true),
    StatementStyle(id: 'violet', name: 'البنفسجي', color: 0xFF5B3E96, head: 3, logoAt: 1, zebra: true, builtIn: true),
  ];

  List<StatementStyle> get all => [...printedLooks, ...builtIn, ...own];
  StatementStyle byId(String id) => all.firstWhere((s) => s.id == id, orElse: () => builtIn.first);

  /// The look a statement is written in: his chosen one when he is a member, the classic one else.
  StatementStyle get current => Plus.I.member ? byId(selected) : builtIn.first;

  /// His logo, his shop's name and line go on the statements when he is a member.
  Uint8List? get printLogo => Plus.I.member ? logo : null;
  String get printShop => Plus.I.member ? shopName.trim() : '';
  String get printLine => Plus.I.member ? shopLine.trim() : '';

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    final p = await SharedPreferences.getInstance();
    icon = p.getString('pk_icon') ?? 'gold';
    selected = p.getString('pk_sel') ?? 'classic';
    shopName = p.getString('pk_shop') ?? '';
    shopLine = p.getString('pk_line') ?? '';
    final lg = p.getString('pk_logo');
    if (lg != null) logo = base64Decode(lg);
    final ls = p.getString('pk_logo_src');
    if (ls != null) logoSrc = base64Decode(ls);
    logoTint = p.getInt('pk_tint') ?? 0;
    final raw = p.getString('pk_styles');
    if (raw != null) {
      try {
        own
          ..clear()
          ..addAll([for (final x in jsonDecode(raw) as List) StatementStyle.fromJson((x as Map).cast<String, dynamic>())]);
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('pk_icon', icon);
    await p.setString('pk_sel', selected);
    await p.setString('pk_shop', shopName);
    await p.setString('pk_line', shopLine);
    await p.setString('pk_styles', jsonEncode([for (final s in own) s.toJson()]));
    await p.setInt('pk_tint', logoTint);
    if (logo == null) {
      await p.remove('pk_logo');
      await p.remove('pk_logo_src');
    } else {
      await p.setString('pk_logo', base64Encode(logo!));
      if (logoSrc != null) await p.setString('pk_logo_src', base64Encode(logoSrc!));
    }
    notifyListeners();
  }

  void changed() => _save();

  /// Turns the app's icon to [k]; true when the phone did it.
  Future<bool> setIcon(String k) async {
    try {
      final ok = await _ch.invokeMethod<bool>('set', k) ?? false;
      if (ok) {
        Plus.I.used('icon');
        icon = k;
        await _save();
      }
      return ok;
    } catch (_) {
      return false;
    }
  }

  void choose(String id) {
    Plus.I.used('style');
    selected = id;
    _save();
  }

  StatementStyle makeOwn(StatementStyle from) {
    final s = from.copy(id: 'own${DateTime.now().microsecondsSinceEpoch}', name: tr('نموذجي {0}', [own.length + 1]));
    own.add(s);
    _save();
    return s;
  }

  void remove(StatementStyle s) {
    own.removeWhere((x) => x.id == s.id);
    if (selected == s.id) selected = 'classic';
    _save();
  }

  Future<void> setLogo(Uint8List? png, {Uint8List? src}) async {
    if (png != null) Plus.I.used('logo');
    logo = png;
    logoSrc = png == null ? null : (src ?? logoSrc);
    await _save();
  }
}

/// What came of preparing a logo: the picture ready to print, or why it could not be.
class LogoResult {
  final Uint8List? png;
  final String why;
  const LogoResult(this.png, [this.why = '']);
}

/// Takes the plain background (white, black or green) away from his logo, so it looks printed in the
/// statement and not like a picture laid on it; then trims the empty edges. [tint] paints the whole
/// logo in one colour (ARGB) when given.
Future<LogoResult> prepareLogo(Uint8List bytes, {int? tint}) => compute(_prepare, (bytes, tint));

LogoResult _prepare((Uint8List, int?) a) {
  final src = img.decodeImage(a.$1);
  if (src == null) return const LogoResult(null, 'bad');
  var im = src.width > 900 || src.height > 900 ? img.copyResize(src, width: src.width >= src.height ? 900 : null, height: src.height > src.width ? 900 : null) : src;
  im = im.convert(numChannels: 4);
  // the background: what the four corners agree on
  final pts = <img.Pixel>[];
  for (final (x, y) in [(2, 2), (im.width - 3, 2), (2, im.height - 3), (im.width - 3, im.height - 3)]) {
    pts.add(im.getPixel(x, y));
  }
  double r = 0, g = 0, b = 0;
  var clear = 0;
  for (final p in pts) {
    if (p.a < 40) clear++;
    r += p.r;
    g += p.g;
    b += p.b;
  }
  if (clear >= 3) {
    // already without a background
    return LogoResult(_finish(im, a.$2));
  }
  r /= 4;
  g /= 4;
  b /= 4;
  final white = r > 200 && g > 200 && b > 200;
  final black = r < 60 && g < 60 && b < 60;
  final green = g > 110 && g > r * 1.5 && g > b * 1.3;
  if (!white && !black && !green) return const LogoResult(null, 'bg');
  // the corners must be alike, else it is not a plain background
  for (final p in pts) {
    if ((p.r - r).abs() + (p.g - g).abs() + (p.b - b).abs() > 120) return const LogoResult(null, 'bg');
  }
  const near = 60.0, far = 150.0; // soft edge between the two
  for (final p in im) {
    final d = (p.r - r).abs() + (p.g - g).abs() + (p.b - b).abs();
    if (d <= near) {
      p.a = 0;
    } else if (d < far) {
      p.a = (p.a * (d - near) / (far - near)).round();
    }
  }
  return LogoResult(_finish(im, a.$2));
}

Uint8List _finish(img.Image im, int? tint) {
  if (tint != null) {
    final cr = (tint >> 16) & 0xFF, cg = (tint >> 8) & 0xFF, cb = tint & 0xFF;
    for (final p in im) {
      if (p.a == 0) continue;
      p
        ..r = cr
        ..g = cg
        ..b = cb;
    }
  }
  // trim the empty edges
  var x0 = im.width, y0 = im.height, x1 = -1, y1 = -1;
  for (final p in im) {
    if (p.a > 24) {
      if (p.x < x0) x0 = p.x;
      if (p.y < y0) y0 = p.y;
      if (p.x > x1) x1 = p.x;
      if (p.y > y1) y1 = p.y;
    }
  }
  final out = x1 < 0 ? im : img.copyCrop(im, x: x0, y: y0, width: x1 - x0 + 1, height: y1 - y0 + 1);
  return Uint8List.fromList(img.encodePng(out));
}
