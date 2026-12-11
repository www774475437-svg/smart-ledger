import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/ledger.dart' show dateText, money;
import '../services/account.dart' as acc;
import '../services/logos.dart';
import '../services/plus.dart';
import 'shop_ui.dart' show PickWay;
import 'kit.dart';

/// Fifteen taps in a row on the version line open «خانة المطوّر», for the developer's own account alone.
/// After that its row stays at the top of the settings while he is signed in with that account.
int _taps = 0;
DateTime _last = DateTime(2000);
final devShown = ValueNotifier<bool>(false);

Future<void> loadDevShown() async {
  try {
    final p = await SharedPreferences.getInstance();
    devShown.value = p.getBool('dev_shown') ?? false;
  } catch (_) {}
}

void openDev(BuildContext c) => Navigator.of(c).push(MaterialPageRoute(builder: (_) => const DevPanel()));

void versionTapped(BuildContext c) {
  final now = DateTime.now();
  if (now.difference(_last).inMilliseconds > 1500) _taps = 0;
  _last = now;
  _taps++;
  if (_taps < 15) return;
  _taps = 0;
  if (!acc.Account.I.isDev) return;
  HapticFeedback.mediumImpact();
  devShown.value = true;
  SharedPreferences.getInstance().then((p) => p.setBool('dev_shown', true));
  openDev(c);
}

/// The things a user's use is counted by (numbers only: nothing of what he wrote).
const kUses = <String, String>{
  'pdf': 'كشوف PDF',
  'excel': 'إكسل',
  'wa': 'واتساب',
  'sms': 'رسائل نصية',
  'auto': 'الإرسال التلقائي',
  'smart': 'اكتب كما تتكلم',
  'watch': 'ساعة أبل',
  'remind': 'تنبيهات',
  'photo': 'صور الإيصالات',
  'style': 'نماذج الكشوف',
  'logo': 'شعار المحل',
  'icon': 'أيقونة ملوّنة',
};

const _priceMonth = 1.99, _priceYear = 11.99;

/// «خانة المطوّر»: who joined, who subscribes and how, what it brings, how it grows, what is used,
/// the free limits, the requests, a word to everyone, and each user's own page.
class DevPanel extends StatefulWidget {
  const DevPanel({super.key});
  @override
  State<DevPanel> createState() => _DevPanelState();
}

class _DevPanelState extends State<DevPanel> {
  final _db = FirebaseFirestore.instance;
  CollectionReference<Map<String, dynamic>> get _users => _db.collection('users');
  final Map<String, num?> _n = {};
  List<(String, int?)> _growth = [];
  Map<String, num> _useSum = {};
  List<Map<String, dynamic>> _top = [];
  List<Map<String, dynamic>> _asks = [];
  List<Map<String, dynamic>> _big = [];
  List<(String, int?)> _sizes = [];
  bool _loading = true;
  String _err = '';
  int _wasSubs = -1, _wasLapsed = -1;
  late final TextEditingController _people = TextEditingController(text: '${Plus.freePeople}');
  late final TextEditingController _lines = TextEditingController(text: '${Plus.freeLines}');
  late final TextEditingController _auto = TextEditingController(text: '${Plus.freeAuto}');
  int _tab = 0;
  late final TextEditingController _days = TextEditingController(text: '${Plus.launchDays}');
  late final TextEditingController _warn = TextEditingController(text: '${Plus.warnLeft}');

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _people.dispose();
    _auto.dispose();
    _days.dispose();
    _warn.dispose();
    _lines.dispose();
    super.dispose();
  }

  Future<int?> _count(Query<Map<String, dynamic>> q) async {
    try {
      return (await q.count().get()).count;
    } catch (_) {
      return null;
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _err = '';
    });
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final week = today.subtract(const Duration(days: 6));
    try {
      final keys = ['all', 'subs', 'm', 'y', 'g', 'lapsed', 'today', 'week', 'linesOut', 'peopleOut'];
      final r = await Future.wait([
        _count(_users),
        _count(_users.where('sub', isEqualTo: true)),
        _count(_users.where('plan', isEqualTo: 'm')),
        _count(_users.where('plan', isEqualTo: 'y')),
        _count(_users.where('plan', isEqualTo: 'g')),
        _count(_users.where('lapsed', isEqualTo: true)),
        _count(_users.where('at', isGreaterThanOrEqualTo: Timestamp.fromDate(today))),
        _count(_users.where('at', isGreaterThanOrEqualTo: Timestamp.fromDate(week))),
        _count(_users.where('w', isGreaterThanOrEqualTo: Plus.freeLines)),
        _count(_users.where('p', isGreaterThanOrEqualTo: Plus.freePeople)),
      ]);
      for (var i = 0; i < keys.length; i++) {
        _n[keys[i]] = r[i];
      }
      // what came in as support
      try {
        final t = await _users.aggregate(sum('tipSum'), sum('tips'), sum('kb')).get();
        _n['tipSum'] = t.getSum('tipSum');
        _n['tips'] = t.getSum('tips');
        _n['kb'] = t.getSum('kb');
        // how many books in each size (counted, not read: a thousand books cost one read)
        final b = await Future.wait([
          _count(_users.where('kb', isLessThan: 100)),
          _count(_users.where('kb', isGreaterThanOrEqualTo: 100).where('kb', isLessThan: 1024)),
          _count(_users.where('kb', isGreaterThanOrEqualTo: 1024).where('kb', isLessThan: 10240)),
          _count(_users.where('kb', isGreaterThanOrEqualTo: 10240)),
        ]);
        _sizes = [('أقل من 100 كيلوبايت', b[0]), ('من 100 كيلوبايت إلى 1 ميجا', b[1]), ('من 1 إلى 10 ميجا', b[2]), ('أكثر من 10 ميجا', b[3])];
      } catch (_) {}
      // how it grows: who joined in each of the last six months
      final months = <(String, int?)>[];
      for (var k = 5; k >= 0; k--) {
        final a = DateTime(now.year, now.month - k);
        final b = DateTime(now.year, now.month - k + 1);
        final c = await _count(_users.where('at', isGreaterThanOrEqualTo: Timestamp.fromDate(a)).where('at', isLessThan: Timestamp.fromDate(b)));
        months.add(('${a.month}/${a.year % 100}', c));
      }
      _growth = months;
      // what is used most, all told
      final sums = <String, num>{};
      final ks = kUses.keys.toList();
      for (var i = 0; i < ks.length; i += 3) {
        final part = ks.sublist(i, i + 3 > ks.length ? ks.length : i + 3);
        try {
          final q = await _users
              .aggregate(sum('u_${part[0]}'), part.length > 1 ? sum('u_${part[1]}') : null, part.length > 2 ? sum('u_${part[2]}') : null)
              .get();
          for (final k in part) {
            sums[k] = q.getSum('u_$k') ?? 0;
          }
        } catch (_) {}
      }
      _useSum = sums;
      final q = await _users.orderBy('w', descending: true).limit(40).get();
      _top = [for (final d in q.docs) {...d.data(), 'uid': d.id}];
      try {
        final bq = await _users.orderBy('kb', descending: true).limit(10).get();
        _big = [for (final d in bq.docs) {...d.data(), 'uid': d.id}];
      } catch (_) {}
      try {
        final a = await _db.collection('requests').where('open', isEqualTo: true).limit(50).get();
        _asks = [for (final d in a.docs) {...d.data(), 'uid': d.id}];
      } catch (_) {}
      // since the last visit: new members, and those who left
      final p = await SharedPreferences.getInstance();
      _wasSubs = p.getInt('dev_subs') ?? -1;
      _wasLapsed = p.getInt('dev_lapsed') ?? -1;
      if (_n['subs'] != null) await p.setInt('dev_subs', _n['subs']!.toInt());
      if (_n['lapsed'] != null) await p.setInt('dev_lapsed', _n['lapsed']!.toInt());
    } catch (e) {
      _err = 'تعذّر التحميل: $e';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _saveLimits() async {
    final p = int.tryParse(_people.text.trim());
    final l = int.tryParse(_lines.text.trim());
    final au = int.tryParse(_auto.text.trim());
    final dy = int.tryParse(_days.text.trim());
    final wn = int.tryParse(_warn.text.trim());
    if (p == null || l == null || au == null || dy == null || wn == null || p < 1 || l < 1 || au < 0 || dy < 0 || wn < 0) {
      toast(context, 'اكتب أرقامًا صحيحة', bad: true);
      return;
    }
    final ok = await Plus.I.setLimits(p, l, au, dy, wn);
    if (mounted) toast(context, ok ? 'حُفظ: يصل الحدّ الجديد إلى الجميع حين يفتحون التطبيق' : 'تعذّر الحفظ', bad: !ok);
    if (ok) _load();
  }

  Future<void> _grant(String uid, bool on, {bool fromAsk = false}) async {
    try {
      await _users.doc(uid).update({'grant': on});
      if (fromAsk) await _db.collection('requests').doc(uid).update({'open': false, 'granted': on});
      if (mounted) toast(context, on ? 'فُتح له المجاني' : 'أُغلق عنه');
      _load();
    } catch (e) {
      if (mounted) toast(context, 'تعذّر: $e', bad: true);
    }
  }

  Future<void> _close(String uid) async {
    try {
      await _db.collection('requests').doc(uid).update({'open': false});
      _load();
    } catch (_) {}
  }

  Future<void> _news() async {
    final t = TextEditingController();
    var to = 'all';
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('رسالة من المطوّر'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: t, maxLines: 5, minLines: 3, maxLength: 400, decoration: const InputDecoration(hintText: 'مثل: وصلت ميزة جديدة…')),
            Pills<String>(
              values: const ['all', 'subs', 'free'],
              selected: to,
              label: (v) => const {'all': 'للجميع', 'subs': 'للمشتركين', 'free': 'لغير المشتركين'}[v]!,
              onChanged: (v) => set(() => to = v),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('أرسل')),
          ],
        ),
      ),
    );
    final text = t.text.trim();
    t.dispose();
    if (go != true || text.isEmpty) return;
    final ok = await Plus.I.sendNews(text, to);
    if (mounted) toast(context, ok ? 'أُرسلت: تظهر لهم مرة حين يفتحون التطبيق' : 'تعذّر الإرسال', bad: !ok);
  }

  @override
  Widget build(BuildContext context) {
    final muted = mutedOf(context);
    String n(String k) => _n[k] == null ? '…' : '${_n[k]!.toInt()}';
    final all = (_n['all'] ?? 0).toInt(), subs = (_n['subs'] ?? 0).toInt();
    final m = (_n['m'] ?? 0).toInt(), y = (_n['y'] ?? 0).toInt();
    final monthIn = m * _priceMonth + y * _priceYear / 12;
    final yearIn = m * _priceMonth * 12 + y * _priceYear;
    final newSubs = _wasSubs < 0 ? 0 : subs - _wasSubs;
    final newLapsed = _wasLapsed < 0 ? 0 : (_n['lapsed'] ?? 0).toInt() - _wasLapsed;
    return Scaffold(
      appBar: AppBar(
        title: const Text('خانة المطوّر', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(tooltip: 'رسالة للجميع', onPressed: _news, icon: const Icon(CupertinoIcons.paperplane)),
          IconButton(onPressed: _load, icon: const Icon(CupertinoIcons.refresh)),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 30), children: [
          if (_err.isNotEmpty) Padding(padding: const EdgeInsets.all(8), child: Text(_err, style: const TextStyle(color: kRed))),
          if (!_loading && (newSubs > 0 || newLapsed > 0))
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: kGold.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(16)),
              child: Text('منذ آخر زيارة: ${newSubs > 0 ? '$newSubs اشترك' : ''}${newSubs > 0 && newLapsed > 0 ? '  •  ' : ''}${newLapsed > 0 ? '$newLapsed انتهى اشتراكه' : ''}',
                  style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: LensTabs(items: const ['الأرقام', 'التحكّم', 'الناس'], selected: _tab, onChanged: (i) => setState(() => _tab = i)),
          ),
          if (_tab == 0) ...[
          const _Usage(),
          const SizedBox(height: 8),
          Row(children: [
            _Stat('المسجّلون', n('all'), CupertinoIcons.person_3_fill),
            const SizedBox(width: 10),
            _Stat('المشتركون', n('subs'), CupertinoIcons.checkmark_seal_fill, color: kGreen),
            const SizedBox(width: 10),
            _Stat('غير المشتركين', _n['all'] == null ? '…' : '${all - subs}', CupertinoIcons.person_fill, color: muted),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            _Stat('شهري', n('m'), CupertinoIcons.calendar, color: kGoldDeep),
            const SizedBox(width: 10),
            _Stat('سنوي', n('y'), CupertinoIcons.calendar_badge_plus, color: kGoldDeep),
            const SizedBox(width: 10),
            _Stat('مفتوح مجانًا', n('g'), CupertinoIcons.gift_fill, color: kGreen),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            _Stat('جدد اليوم', n('today'), CupertinoIcons.sun_max_fill),
            const SizedBox(width: 10),
            _Stat('هذا الأسبوع', n('week'), CupertinoIcons.chart_bar_alt_fill),
            const SizedBox(width: 10),
            _Stat('انتهى اشتراكهم', n('lapsed'), CupertinoIcons.person_crop_circle_badge_xmark, color: kRed),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            _Stat('بلغوا حدّ القيود', n('linesOut'), CupertinoIcons.doc_text_fill, color: kRed),
            const SizedBox(width: 10),
            _Stat('بلغوا حدّ الأشخاص', n('peopleOut'), CupertinoIcons.person_2_fill, color: kRed),
          ]),
          const SizedBox(height: 16),
          GroupCard(title: 'الدخل (تقدير)', padding: EdgeInsets.zero, children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('في الشهر: \$${money(monthIn)}   •   في السنة: \$${money(yearIn)}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                const SizedBox(height: 4),
                Text('يصلك منه نحو 85% بعد عمولة المتجر: \$${money(monthIn * 0.85)} في الشهر', style: TextStyle(color: muted, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text('الدعم: ${(_n['tips'] ?? 0).toInt()} مرة، \$${money((_n['tipSum'] ?? 0).toDouble())}', style: TextStyle(color: muted, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Text('الرقم الدقيق بعد الضرائب في App Store Connect وGoogle Play Console.', style: TextStyle(color: muted, fontSize: 12)),
              ]),
            ),
          ]),
          const SizedBox(height: 8),
          GroupCard(title: 'المساحة في Firebase', padding: EdgeInsets.zero, children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('كل الدفاتر: ${_size((_n['kb'] ?? 0).toDouble())} من 1 جيجا مجانية', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: LinearProgressIndicator(
                      value: (((_n['kb'] ?? 0).toDouble()) / (1024 * 1024)).clamp(0, 1).toDouble(), minHeight: 9, color: kGold, backgroundColor: kGold.withValues(alpha: 0.12)),
                ),
                const SizedBox(height: 10),
                for (final z in _sizes)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(children: [
                      Expanded(child: Text(z.$1, style: const TextStyle(fontWeight: FontWeight.w700))),
                      Text(z.$2 == null ? '…' : '${z.$2} دفترًا', style: const TextStyle(fontWeight: FontWeight.w800)),
                    ]),
                  ),
                const SizedBox(height: 6),
                Text('حجم كل دفتر في صفحة صاحبه، والأكبر في قائمة «الأكبر حجمًا». ترى الحجم فقط، لا ما فيه.', style: TextStyle(color: muted, fontSize: 12)),
              ]),
            ),
          ]),
          const SizedBox(height: 8),
          GroupCard(title: 'الأكبر حجمًا', children: [
            for (final u in _big)
              GroupTile(
                icon: CupertinoIcons.archivebox_fill,
                color: kGoldDeep,
                title: '${u['name'] ?? ''}  •  ${u['num'] ?? ''}',
                subtitle: '${_size(((u['kb'] ?? 0) as num).toDouble())}  •  ${u['w'] ?? 0} قيدًا',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => _UserPage(u: u, grant: _grant))),
              ),
            if (!_loading && _big.isEmpty) Padding(padding: const EdgeInsets.all(14), child: Text('لا دفاتر محفوظة بعد', style: TextStyle(color: muted))),
          ]),
          const SizedBox(height: 8),
          GroupCard(title: 'من انضمّ في الأشهر الستة', padding: EdgeInsets.zero, children: [_Bars(_growth)]),
          const SizedBox(height: 8),
          GroupCard(title: 'أكثر الميزات استعمالًا (عند الجميع)', padding: EdgeInsets.zero, children: [
            if (_useSum.isEmpty) Padding(padding: const EdgeInsets.all(14), child: Text(_loading ? '…' : 'لا أرقام بعد', style: TextStyle(color: muted))),
            for (final e in (_useSum.entries.toList()..sort((a, b) => b.value.compareTo(a.value))))
              if (e.value > 0) _UseRow(kUses[e.key] ?? e.key, e.value.toInt(), _useSum.values.fold<num>(0, (a, b) => a > b ? a : b).toInt()),
          ]),
          const SizedBox(height: 8),
          ],
          if (_tab == 1) ...[
          GroupCard(title: 'أرقام الدفتر للزبائن (تعدّلها متى شئت)', children: [
            _Num(_lines, 'القيود المجانية', 'كم قيدًا يكتب غير المشترك قبل أن يُطلب منه الاشتراك.'),
            _Num(_people, 'الأشخاص المجانيون', 'كم حسابًا (زبونًا) يضيف غير المشترك.'),
            _Num(_auto, 'الرسائل التلقائية المجانية', 'كم رسالة تلقائية لغير المشترك، لكل حساباته معًا.'),
            _Num(_days, 'أيام عرض الإطلاق', 'كم يومًا تُفتح كل الميزات للتاجر الجديد. صفر يوقف العرض.'),
            _Num(_warn, 'تنبيه قرب الانتهاء', 'يظهر التنبيه مع «راسل المطوّر» حين يبقى له هذا العدد من القيود.'),
            Padding(padding: const EdgeInsets.only(top: 6, bottom: 4), child: SoftButton(label: 'حفظ الحدود للجميع', height: 48, onTap: _saveLimits)),
          ]),
          const SizedBox(height: 8),
          GroupCard(title: 'بنوك ومحافظ طرق الدفع', children: [
            GroupTile(
              icon: CupertinoIcons.creditcard_fill,
              title: 'أضف بنكًا أو محفظة للجميع',
              subtitle: Plus.extraPay.isEmpty ? 'يظهر في قائمة «طرق الدفع» عند كل التجار، بلا تحديث للتطبيق.' : 'المضاف: ${Plus.extraPay.join('، ')}',
              onTap: () async {
                final cc = await askText(context, 'رمز الدولة بحرفين', hint: 'مثل: YE لليمن، SA للسعودية، US لأمريكا');
                if (cc == null || cc.trim().length != 2 || !context.mounted) return;
                final n = await askText(context, 'اسم البنك أو المحفظة', hint: 'مثل: بنك كذا');
                if (n == null || n.trim().isEmpty) return;
                final ok = await Plus.I.addPay('${cc.trim().toUpperCase()}|${n.trim()}');
                if (!context.mounted) return;
                toast(context, ok ? 'أُضيف للجميع' : 'تعذّر الحفظ', bad: !ok);
                setState(() {});
              },
            ),
            GroupTile(
              icon: CupertinoIcons.photo_fill,
              title: 'صورة بنك أو محفظة للجميع',
              subtitle: 'اختر البنك ثم صورته من معرضك: تظهر عند كل التجار والزبائن بدل الحرف، بلا تحديث. ما لم تضع له صورة يبقى بحرفه. الموضوع الآن: ${Logos.I.count}',
              onTap: () async {
                final picked = await Navigator.of(context).push<(String, String)>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const PickWay(title: 'اختر البنك أو المحفظة')));
                if (picked == null || picked.$1.isEmpty || !context.mounted) return;
                final name = picked.$1;
                var act = 'put';
                if (Logos.I.has(name)) {
                  final a = await showModalBottomSheet<String>(
                    context: context,
                    showDragHandle: true,
                    builder: (bc) => SafeArea(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        ListTile(leading: const Icon(CupertinoIcons.photo), title: const Text('غيّر الصورة'), onTap: () => Navigator.pop(bc, 'put')),
                        ListTile(leading: const Icon(CupertinoIcons.delete, color: Colors.red), title: const Text('احذف الصورة (يرجع الحرف)'), onTap: () => Navigator.pop(bc, 'del')),
                        const SizedBox(height: 8),
                      ]),
                    ),
                  );
                  if (a == null || !context.mounted) return;
                  act = a;
                }
                String? b64;
                if (act == 'put') {
                  try {
                    final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1000);
                    if (f == null) return;
                    b64 = Logos.shrink(await f.readAsBytes());
                  } catch (_) {}
                  if (b64 == null) {
                    if (context.mounted) toast(context, 'تعذّر فتح الصورة', bad: true);
                    return;
                  }
                }
                final ok = await Logos.I.put(name, b64);
                if (!context.mounted) return;
                toast(context, ok ? (b64 == null ? 'حُذفت الصورة عند الجميع' : 'وُضعت الصورة: تصل للجميع عند فتحهم التطبيق') : 'تعذّر الحفظ', bad: !ok);
                setState(() {});
              },
            ),
          ]),
          const SizedBox(height: 8),
          GroupCard(title: 'اختصار الإرسال التلقائي', children: [
            GroupTile(
              icon: CupertinoIcons.link,
              title: Plus.shortcutUrl.isEmpty ? 'ضع رابط الاختصار' : 'رابط الاختصار موضوع',
              subtitle: Plus.shortcutUrl.isEmpty ? 'رابط iCloud الذي نسخته من تطبيق «الاختصارات»' : Plus.shortcutUrl,
              onTap: () async {
                final u = await askText(context, 'رابط الاختصار', hint: 'https://www.icloud.com/shortcuts/…', initial: Plus.shortcutUrl);
                if (u == null) return;
                if (u.trim().isNotEmpty && !u.trim().startsWith('https://www.icloud.com/shortcuts/')) {
                  if (mounted) toast(context, 'الرابط يبدأ بـ https://www.icloud.com/shortcuts/', bad: true);
                  return;
                }
                final ok = await Plus.I.setShortcut(u);
                if (mounted) toast(context, ok ? 'حُفظ: يظهر زر «أضف الاختصار» لكل المشتركين' : 'تعذّر الحفظ', bad: !ok);
                if (mounted) setState(() {});
              },
            ),
          ]),
          const SizedBox(height: 8),
          ],
          if (_tab == 2) ...[
          GroupCard(title: 'طلبات المراجعة (${_asks.length})', children: [
            if (!_loading && _asks.isEmpty) Padding(padding: const EdgeInsets.all(14), child: Text('لا طلبات الآن', style: TextStyle(color: muted))),
            for (final a in _asks)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('${a['name'] ?? ''}  •  ${a['num'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                  Text('${a['w'] ?? 0} قيدًا  •  ${a['p'] ?? 0} شخصًا', style: TextStyle(color: muted, fontSize: 12.5)),
                  const SizedBox(height: 6),
                  Text('${a['text'] ?? ''}', style: const TextStyle(height: 1.6)),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: SoftButton(label: 'افتح له مجانًا', height: 42, color: kGreen, onTap: () => _grant('${a['uid']}', true, fromAsk: true))),
                    const SizedBox(width: 10),
                    Expanded(child: SoftButton(label: 'أغلق الطلب', height: 42, soft: true, onTap: () => _close('${a['uid']}'))),
                  ]),
                ]),
              ),
          ]),
          const SizedBox(height: 8),
          GroupCard(title: 'المستخدمون (الأكثر قيودًا)', children: [
            if (_loading) const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator.adaptive())),
            if (!_loading && _top.isEmpty) Padding(padding: const EdgeInsets.all(14), child: Text('لا أحد بعد', style: TextStyle(color: muted))),
            for (final u in _top)
              GroupTile(
                icon: u['sub'] == true ? CupertinoIcons.checkmark_seal_fill : CupertinoIcons.person_fill,
                color: u['sub'] == true ? kGreen : null,
                title: '${u['name'] ?? ''}  •  ${u['num'] ?? ''}',
                subtitle: '${_planName(u)}  •  ${u['w'] ?? 0} قيدًا  •  ${u['p'] ?? 0} شخصًا',
                onTap: () async {
                  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => _UserPage(u: u, grant: _grant)));
                  _load();
                },
              ),
          ]),
          ],
        ]),
      ),
    );
  }
}

String _planName(Map<String, dynamic> u) => switch (u['plan']) {
      'm' => 'شهري',
      'y' => 'سنوي',
      'g' => 'مفتوح مجانًا',
      _ => u['lapsed'] == true ? 'انتهى اشتراكه' : 'مجاني',
    };

/// A size in kilobytes, as people read it.
String _size(double kb) => kb >= 1024 * 1024
    ? '${(kb / 1024 / 1024).toStringAsFixed(2)} جيجا'
    : kb >= 1024
        ? '${(kb / 1024).toStringAsFixed(1)} ميجا'
        : '${kb.round()} كيلوبايت';

String _date(dynamic t) => t is Timestamp ? dateText(t.toDate()) : '—';

/// One user, as the developer sees him: how he subscribes and since when, and how much he used
/// each thing (never what he wrote).
class _UserPage extends StatelessWidget {
  final Map<String, dynamic> u;
  final Future<void> Function(String uid, bool on, {bool fromAsk}) grant;
  const _UserPage({required this.u, required this.grant});
  @override
  Widget build(BuildContext context) {
    final muted = mutedOf(context);
    final since = u['subSince'] is Timestamp ? (u['subSince'] as Timestamp).toDate() : null;
    final months = since == null ? null : ((DateTime.now().difference(since).inDays) / 30).floor() + 1;
    return Scaffold(
      appBar: AppBar(title: Text('${u['name'] ?? ''}')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 30), children: [
        GroupCard(children: [
          _Line('الرقم', '${u['num'] ?? ''}'),
          _Line('انضمّ', _date(u['at'])),
          _Line('من', const {'ios': 'آيفون', 'android': 'أندرويد', 'web': 'الموقع'}['${u['via']}'] ?? '—'),
          _Line('آخر دخول', _date(u['seen'])),
          _Line('الاشتراك', _planName(u)),
          if (months != null) _Line('مشترك منذ', '${_date(u['subSince'])}  ($months شهرًا تقريبًا)'),
          if (u['subUntil'] != null) _Line('مدفوع حتى', _date(u['subUntil'])),
          _Line('القيود والأشخاص', '${u['w'] ?? 0} قيدًا  •  ${u['p'] ?? 0} شخصًا'),
          _Line('حجم دفتره في Firebase', u['kb'] == null ? 'لم يُحفظ بعد' : _size(((u['kb'] ?? 0) as num).toDouble())),
          if ((u['tips'] ?? 0) != 0) _Line('الدعم', '${u['tips']} مرة  •  \$${u['tipSum'] ?? 0}'),
        ]),
        GroupCard(title: 'استعماله للميزات (أعداد فقط)', children: [
          for (final k in kUses.keys)
            if ((u['u_$k'] ?? 0) != 0) _Line(kUses[k]!, '${u['u_$k']}'),
          if (kUses.keys.every((k) => (u['u_$k'] ?? 0) == 0)) Padding(padding: const EdgeInsets.all(14), child: Text('لا أرقام بعد', style: TextStyle(color: muted))),
        ]),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SoftButton(
            label: u['grant'] == true ? 'أغلق المجاني عنه' : 'افتح له مجانًا',
            color: u['grant'] == true ? kRed : kGreen,
            onTap: () async {
              await grant('${u['uid']}', u['grant'] != true);
              if (context.mounted) Navigator.pop(context);
            },
          ),
        ),
      ]),
    );
  }
}

class _Line extends StatelessWidget {
  final String k, v;
  const _Line(this.k, this.v);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(children: [
          Text(k, style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w700)),
          const SizedBox(width: 12),
          Expanded(child: Text(v, textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w800))),
        ]),
      );
}

/// Bars of who joined each month.
class _Bars extends StatelessWidget {
  final List<(String, int?)> data;
  const _Bars(this.data);
  @override
  Widget build(BuildContext context) {
    final top = data.fold<int>(1, (a, b) => (b.$2 ?? 0) > a ? b.$2! : a);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
      child: SizedBox(
        height: 150,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final d in data)
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Text('${d.$2 ?? '…'}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                  const SizedBox(height: 4),
                  Container(
                    height: 100 * ((d.$2 ?? 0) / top),
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(color: kGold, borderRadius: BorderRadius.circular(6)),
                  ),
                  const SizedBox(height: 6),
                  Text(d.$1, style: TextStyle(fontSize: 11, color: mutedOf(context))),
                ]),
              ),
          ]),
        ),
      ),
    );
  }
}

class _UseRow extends StatelessWidget {
  final String name;
  final int v, top;
  const _UseRow(this.name, this.v, this.top);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(children: [
          SizedBox(width: 120, child: Text(name, style: const TextStyle(fontWeight: FontWeight.w700))),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: LinearProgressIndicator(value: top == 0 ? 0 : v / top, minHeight: 9, color: kGold, backgroundColor: kGold.withValues(alpha: 0.12)),
            ),
          ),
          const SizedBox(width: 10),
          Text('$v', style: const TextStyle(fontWeight: FontWeight.w800)),
        ]),
      );
}

class _Stat extends StatelessWidget {
  final String label, value;
  final IconData icon;
  final Color? color;
  const _Stat(this.label, this.value, this.icon, {this.color});
  @override
  Widget build(BuildContext context) {
    final c = color ?? toneOf(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(color: Theme.of(context).cardColor, borderRadius: BorderRadius.circular(18)),
        child: Column(children: [
          Icon(icon, color: c, size: 22),
          const SizedBox(height: 6),
          Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: c)),
          const SizedBox(height: 2),
          Text(label, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: mutedOf(context), fontWeight: FontWeight.w700)),
        ]),
      ),
    );
  }
}


/// One number the developer sets, with a word on what it does.
class _Num extends StatelessWidget {
  final TextEditingController c;
  final String title, about;
  const _Num(this.c, this.title, this.about);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              const SizedBox(height: 2),
              Text(about, style: TextStyle(color: mutedOf(context), fontSize: 12.5, height: 1.5, fontWeight: FontWeight.w600)),
            ]),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 92,
            child: TextField(controller: c, keyboardType: TextInputType.number, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
          ),
        ]),
      );
}


/// What the server's part counted (customers' answers and notices sent), day by day; and the way to
/// Firebase's own page of reads and writes, which only Google can count.
class _Usage extends StatelessWidget {
  const _Usage();
  @override
  Widget build(BuildContext context) => FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        future: FirebaseFirestore.instance.collection('meta').doc('usage').get(),
        builder: (context, snap) {
          final m = snap.data?.data() ?? const {};
          final day = DateTime.now().toUtc().toIso8601String().substring(0, 10);
          int sum(String k, bool today) {
            var n = 0;
            m.forEach((d, v) {
              if (v is Map && (!today || d == day) && d.startsWith(day.substring(0, 7))) n += ((v[k] as num?) ?? 0).toInt();
            });
            return n;
          }

          return GroupCard(title: 'استهلاك Firebase', children: [
            GroupTile(
              icon: CupertinoIcons.bell_fill,
              title: 'الإشعارات المرسلة: اليوم ${sum('pushes', true)}، هذا الشهر ${sum('pushes', false)}',
              subtitle: m.isEmpty ? 'تبدأ الأرقام بعد تفعيل خطة Blaze ورفع جزء الخادم. الإشعارات نفسها مجانية بلا حد.' : 'ردود الزبائن هذا الشهر: ${sum('answers', false)}. المجاني للخادم: مليونا تشغيل في الشهر.',
            ),
            GroupTile(
              icon: CupertinoIcons.chart_bar_alt_fill,
              title: 'القراءات والكتابات',
              subtitle: 'يعدّها جوجل وحده: المجاني 50 ألف قراءة و20 ألف كتابة في اليوم. اضغط لتفتح صفحة الاستهلاك.',
              onTap: () => launchUrl(Uri.parse('https://console.firebase.google.com/project/smart-ledger-2635a/firestore/usage'), mode: LaunchMode.externalApplication),
            ),
          ]);
        },
      );
}
