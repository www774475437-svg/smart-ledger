import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../data/ledger.dart';
import 'export.dart';

/// The book's copy kept in his own Google Drive, once a day by itself when he turned it on: one
/// file the app made (it can see no other file of his), replaced by each new copy.
class Drive extends ChangeNotifier {
  Drive._();
  static final Drive I = Drive._();

  static const _scope = 'https://www.googleapis.com/auth/drive.file';
  static const _iosClient = '99904779770-ne47kim2l8hklo3f4v2l0p5enejf7fvi.apps.googleusercontent.com';
  static const _webClient = '99904779770-6gn7ot57ev0j4l4dhd4migj5djlm31ca.apps.googleusercontent.com';
  static const _name = 'smart-ledger-backup.json';

  static bool get offered => !kIsWeb && (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android);

  bool on = false, busy = false;
  int last = 0;
  String email = '';
  bool _loaded = false;

  GoogleSignIn get _g => GoogleSignIn(
      clientId: defaultTargetPlatform == TargetPlatform.iOS ? _iosClient : null, serverClientId: _webClient, scopes: const ['email', _scope]);

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    final p = await SharedPreferences.getInstance();
    on = p.getBool('dr_on') ?? false;
    last = p.getInt('dr_last') ?? 0;
    email = p.getString('dr_email') ?? '';
    notifyListeners();
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setBool('dr_on', on);
    await p.setInt('dr_last', last);
    await p.setString('dr_email', email);
    notifyListeners();
  }

  Future<Map<String, String>?> _headers({bool ask = false}) async {
    try {
      final g = _g;
      var u = await g.signInSilently();
      if (u == null && ask) u = await g.signIn();
      if (u == null) return null;
      if (ask && !await g.canAccessScopes(const [_scope])) {
        if (!await g.requestScopes(const [_scope])) return null;
      }
      email = u.email;
      return await u.authHeaders;
    } catch (_) {
      return null;
    }
  }

  /// Turns the daily copy on (he chooses his Google account and allows it once) or off.
  Future<String?> turn(bool v) async {
    if (!v) {
      on = false;
      await _save();
      return null;
    }
    final h = await _headers(ask: true);
    if (h == null) return 'no';
    on = true;
    await _save();
    return await backup(h) ? null : 'fail';
  }

  Future<String?> _find(Map<String, String> h) async {
    final r = await http.get(Uri.parse("https://www.googleapis.com/drive/v3/files?q=name%3D'$_name'%20and%20trashed%3Dfalse&fields=files(id)&spaces=drive"), headers: h);
    if (r.statusCode != 200) return null;
    final f = (jsonDecode(r.body)['files'] as List?) ?? const [];
    return f.isEmpty ? null : '${f.first['id']}';
  }

  /// Writes the copy now.
  Future<bool> backup([Map<String, String>? given]) async {
    busy = true;
    notifyListeners();
    try {
      final h = given ?? await _headers();
      if (h == null) return false;
      final j = Ledger.I.toJson();
      j['photos'] = await Photos.all();
      final body = utf8.encode(jsonEncode(j));
      final id = await _find(h);
      final meta = jsonEncode({'name': _name, if (id == null) 'description': 'دفتر الحسابات الذكي'});
      const b = 'ledgerpart';
      final data = <int>[
        ...utf8.encode('--$b\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n$meta\r\n--$b\r\nContent-Type: application/json\r\n\r\n'),
        ...body,
        ...utf8.encode('\r\n--$b--'),
      ];
      final u = id == null
          ? Uri.parse('https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart')
          : Uri.parse('https://www.googleapis.com/upload/drive/v3/files/$id?uploadType=multipart');
      final req = http.Request(id == null ? 'POST' : 'PATCH', u)
        ..headers.addAll(h)
        ..headers['Content-Type'] = 'multipart/related; boundary=$b'
        ..bodyBytes = data;
      final r = await http.Response.fromStream(await req.send());
      if (r.statusCode >= 300) return false;
      last = DateTime.now().millisecondsSinceEpoch;
      await _save();
      return true;
    } catch (_) {
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// The copy from Drive, to bring the book back; null when there is none.
  Future<String?> fetch() async {
    final h = await _headers(ask: true);
    if (h == null) return null;
    final id = await _find(h);
    if (id == null) return null;
    final r = await http.get(Uri.parse('https://www.googleapis.com/drive/v3/files/$id?alt=media'), headers: h);
    return r.statusCode == 200 ? utf8.decode(r.bodyBytes) : null;
  }

  /// When the book opens: the day's copy, if it is on and a day has passed.
  Future<void> daily() async {
    await load();
    if (!on || !offered) return;
    if (DateTime.now().millisecondsSinceEpoch - last < 22 * 3600000) return;
    await backup();
  }
}
