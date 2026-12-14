import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/ledger.dart';
import '../l10n/tr.dart';
import 'kit.dart';

/// «سجل التغييرات»: every line written, changed or deleted in this account, newest first.
/// A deleted line can be brought back from here.
class HistoryScreen extends StatelessWidget {
  /// One account, or the whole book when null (who wrote, changed or deleted what, and when).
  final String? accId;

  /// Only what one worker of the shop did.
  final String? by;
  const HistoryScreen({super.key, this.accId, this.by});

  String _line(Map j) {
    final e = Entry.fromJson(Map<String, dynamic>.from(j));
    final w = e.dir > 0 ? tr('عنده لي') : tr('عندي له');
    return '$w ${money(e.amount)} ${curName(e.cur)}${e.note.isEmpty ? '' : ' • ${e.note}'}  (${dateText(DateTime.fromMillisecondsSinceEpoch(e.date))})';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Ledger.I,
      builder: (context, _) {
        final items = by != null ? History.items.reversed.where((m) => m['w'] == by).toList() : (accId == null ? History.items.reversed.toList() : History.of(accId!));
        return Scaffold(
          appBar: AppBar(title: Text(by != null ? tr('سجل {0}', [by!]) : (accId == null ? tr('سجل الدفتر كله') : tr('سجل التغييرات')))),
          body: items.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(30),
                    child: Text(tr('لا شيء بعد. من الآن يُسجَّل هنا كل قيد يُكتب أو يُعدَّل أو يُحذف.'),
                        textAlign: TextAlign.center, style: TextStyle(color: mutedOf(context), height: 1.8, fontSize: 15)),
                  ),
                )
              : ListView(
                  padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom + 20),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 6),
                      child: Text(accId == null ? tr('كل ما كُتب أو عُدّل أو حُذف في الدفتر، ولا يُمحى منه شيء. والمحذوف يبقى هنا ويمكن إرجاعه.') : tr('يُحفظ السجل في هذا الجوال، وفيه آخر ما جرى في الحساب.'), style: TextStyle(color: mutedOf(context), fontSize: 12.5)),
                    ),
                    GroupCard(children: [for (final m in items) _row(context, m)]),
                  ],
                ),
        );
      },
    );
  }

  Widget _row(BuildContext context, Map<String, dynamic> m) {
    final when = DateTime.fromMillisecondsSinceEpoch(m['t'] as int);
    final at = '${dateText(when)} ${timeText(when)}';
    final k = m['k'] as String;
    IconData icon = CupertinoIcons.plus_circle_fill;
    Color color = kGreen;
    String title = '';
    String sub = '';
    Widget? trailing;
    switch (k) {
      case 'add':
        title = tr('قيد جديد');
        sub = _line(m['e']);
        break;
      case 'edit':
        icon = CupertinoIcons.pencil_circle_fill;
        color = kGoldDeep;
        title = tr('عُدِّل قيد');
        sub = tr('كان: {0}\nصار: {1}', [_line(m['b']), _line(m['e'])]);
        break;
      case 'del':
        icon = CupertinoIcons.trash_circle_fill;
        color = kRed;
        title = tr('حُذف قيد');
        sub = _line(m['e']);
        final gone = !Ledger.I.entries.any((x) => x.id == (m['e'] as Map)['id']);
        if (gone) {
          trailing = TextButton(
            onPressed: () async {
              final ok = await confirm(context, tr('إرجاع القيد'), tr('يعود هذا القيد إلى الحساب كما كان:\n{0}', [_line(m['e'])]), yes: tr('أرجعه'));
              if (!ok || !context.mounted) return;
              final done = Ledger.I.bringBack(Map<String, dynamic>.from(m['e'] as Map));
              toast(context, done ? tr('عاد القيد') : tr('تعذّر إرجاعه'), bad: !done);
            },
            child: Text(tr('إرجاعه')),
          );
        }
        break;
      case 'back':
        icon = CupertinoIcons.arrow_uturn_left_circle_fill;
        color = kGreen;
        title = tr('أُرجع قيد محذوف');
        sub = _line(m['e']);
        break;
      case 'name':
        icon = CupertinoIcons.person_crop_circle_fill;
        color = kGoldDeep;
        title = tr('تغيّر الاسم');
        sub = '${m['x'] ?? ''}';
        break;
      case 'newacc':
        icon = CupertinoIcons.person_crop_circle_fill_badge_plus;
        color = kGreen;
        title = tr('زبون جديد');
        sub = '${m['x'] ?? ''}';
        break;
      case 'refused':
        icon = CupertinoIcons.hand_raised_fill;
        color = kRed;
        title = tr('مُنع');
        sub = '${m['x'] ?? ''}';
        break;
      case 'phone':
        icon = CupertinoIcons.phone_circle_fill;
        color = kGoldDeep;
        title = tr('تغيّر الرقم');
        sub = '${m['x'] ?? ''}';
        break;
      case 'merge':
        icon = Icons.merge_type_rounded;
        color = kGoldDeep;
        title = tr('دُمج فيه حساب');
        sub = '${m['x'] ?? ''}';
        break;
      case 'confirm':
        icon = Icons.verified_rounded;
        color = kGreen;
        title = tr('صادق على الرصيد');
        sub = '${m['x'] ?? ''}';
        break;
      default:
        // what went through the agreement links
        const links = <String, (String, int)>{
          'lsent': ('أُرسل رابط الإقرار', 0),
          'lpay': ('أُرسلت مطالبة بالسداد', 0),
          'lyes': ('أقرّ الزبون برصيده من الرابط', 1),
          'lno': ('اعترض الزبون من الرابط', 2),
          'lfix': ('رددتَ على اعتراض: صحّحتُه', 1),
          'lright': ('رددتَ على اعتراض: القيد صحيح', 0),
          'lpic': ('أرسل الزبون صورة سداد', 0),
          'lpaid': ('أكّدتَ صورة السداد', 1),
          'lrej': ('رفضتَ صورة السداد', 2),
        };
        final x = links[k];
        if (x != null) {
          icon = CupertinoIcons.link_circle_fill;
          color = x.$2 == 1 ? kGreen : (x.$2 == 2 ? kRed : kGoldDeep);
          title = tr(x.$1);
          sub = '${m['x'] ?? ''}';
        }
        break;
    }
    final who = accId == null ? Ledger.I.account('${m['a']}')?.name : null;
    final w = m['w'] == null ? '' : '${tr('بيد العامل {0}', ['${m['w']}'])}\n';
    return GroupTile(icon: icon, color: color, title: who == null ? title : '$title • $who', subtitle: '$w$sub\n$at', trailing: trailing);
  }
}

/// The picture with the balance agreed (his message, his signature): kept on this phone alone,
/// never in the account, so the book stays light.
class ConfirmPhoto {
  static String _k(String acc) => 'cfp_$acc';
  static Future<Uint8List?> get(String acc) async {
    try {
      final s = (await SharedPreferences.getInstance()).getString(_k(acc));
      return s == null ? null : base64Decode(s);
    } catch (_) {
      return null;
    }
  }

  static Future<void> put(String acc, Uint8List b) async => (await SharedPreferences.getInstance()).setString(_k(acc), base64Encode(b));
  static Future<void> remove(String acc) async => (await SharedPreferences.getInstance()).remove(_k(acc));
}

/// After «وافق»: a picture of the agreement from the photos, the files or the camera.
Future<void> addConfirmPhoto(BuildContext c, Account a) async {
  final v = await showModalBottomSheet<String>(
    context: c,
    showDragHandle: true,
    builder: (bc) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(tr('أضف صورة للمصادقة'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 6, 24, 4),
            child: Text(tr('مثل صورة رسالته أو توقيعه. تُحفظ في هذا الجوال فقط، فإن غيّرت الجوال أو حذفت التطبيق ذهبت الصورة وبقيت المصادقة وتاريخها.'),
                textAlign: TextAlign.center, style: TextStyle(color: mutedOf(bc), fontSize: 12.5, height: 1.6)),
          ),
          GroupCard(children: [
            GroupTile(icon: CupertinoIcons.photo_fill, title: tr('من الصور'), onTap: () => Navigator.pop(bc, 'gallery')),
            GroupTile(icon: CupertinoIcons.folder_fill, title: tr('من الملفات'), onTap: () => Navigator.pop(bc, 'file')),
            GroupTile(icon: CupertinoIcons.camera_fill, title: tr('التقط صورة'), onTap: () => Navigator.pop(bc, 'camera')),
            GroupTile(icon: CupertinoIcons.clock, title: tr('لاحقًا'), onTap: () => Navigator.pop(bc)),
          ]),
        ]),
      ),
    ),
  );
  if (v == null) return;
  Uint8List? bytes;
  try {
    if (v == 'file') {
      final r = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
      bytes = r?.files.single.bytes;
    } else {
      final f = await ImagePicker().pickImage(source: v == 'camera' ? ImageSource.camera : ImageSource.gallery, maxWidth: 1400, imageQuality: 70);
      bytes = await f?.readAsBytes();
    }
  } catch (_) {}
  if (bytes == null) return;
  await ConfirmPhoto.put(a.id, bytes);
  if (c.mounted) toast(c, tr('حُفظت الصورة في جوالك'));
}

/// The agreement: when, on what balance, and its picture if there is one.
Future<void> showConfirmation(BuildContext c, Account a) async {
  final pic = await ConfirmPhoto.get(a.id);
  if (!c.mounted) return;
  await showModalBottomSheet(
    context: c,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (bc) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.verified_rounded, color: kGreen, size: 40),
          const SizedBox(height: 6),
          Text(tr('صادق على الرصيد {0}', [dateText(DateTime.fromMillisecondsSinceEpoch(a.confirmedAt!))]), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          if ((a.confirmedText ?? '').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(a.confirmedText!, textAlign: TextAlign.center, style: TextStyle(color: mutedOf(bc)))),
          const SizedBox(height: 12),
          if (pic != null) ClipRRect(borderRadius: BorderRadius.circular(18), child: Image.memory(pic, fit: BoxFit.contain)),
          const SizedBox(height: 12),
          SoftButton(
            label: pic == null ? tr('أضف صورة') : tr('غيّر الصورة'),
            icon: CupertinoIcons.photo,
            height: 48,
            onTap: () async {
              Navigator.pop(bc);
              await addConfirmPhoto(c, a);
            },
          ),
        ]),
      ),
    ),
  );
}
