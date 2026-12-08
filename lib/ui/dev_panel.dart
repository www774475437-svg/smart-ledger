import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/account.dart' as acc;
import '../services/plus.dart';
import 'kit.dart';

/// Five taps on the version number open «خانة المطوّر», for the developer's own account alone.
int _taps = 0;
DateTime _last = DateTime(2000);

void versionTapped(BuildContext c) {
  final now = DateTime.now();
  if (now.difference(_last).inSeconds > 3) _taps = 0;
  _last = now;
  _taps++;
  if (_taps < 5) return;
  _taps = 0;
  if (!acc.Account.I.isDev) return;
  HapticFeedback.mediumImpact();
  Navigator.of(c).push(MaterialPageRoute(builder: (_) => const DevPanel()));
}

/// «خانة المطوّر»: how many joined, how many subscribe, who is near or past the free limits,
/// and the free limits themselves, changed for everyone from here.
class DevPanel extends StatefulWidget {
  const DevPanel({super.key});
  @override
  State<DevPanel> createState() => _DevPanelState();
}

class _DevPanelState extends State<DevPanel> {
  final _db = FirebaseFirestore.instance;
  int? _all, _subs, _linesOut, _peopleOut;
  List<Map<String, dynamic>> _top = [];
  List<Map<String, dynamic>> _asks = [];
  bool _loading = true;
  String _err = '';
  late final TextEditingController _people = TextEditingController(text: '${Plus.freePeople}');
  late final TextEditingController _lines = TextEditingController(text: '${Plus.freeLines}');

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _people.dispose();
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
    final users = _db.collection('users');
    try {
      final r = await Future.wait([
        _count(users),
        _count(users.where('sub', isEqualTo: true)),
        _count(users.where('w', isGreaterThanOrEqualTo: Plus.freeLines)),
        _count(users.where('p', isGreaterThanOrEqualTo: Plus.freePeople)),
      ]);
      _all = r[0];
      _subs = r[1];
      _linesOut = r[2];
      _peopleOut = r[3];
      final q = await users.orderBy('w', descending: true).limit(30).get();
      _top = [for (final d in q.docs) {...d.data(), 'uid': d.id}];
      try {
        final a = await _db.collection('requests').where('open', isEqualTo: true).limit(50).get();
        _asks = [for (final d in a.docs) {...d.data(), 'uid': d.id}];
      } catch (_) {}
    } catch (e) {
      _err = 'تعذّر التحميل: $e';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _saveLimits() async {
    final p = int.tryParse(_people.text.trim());
    final l = int.tryParse(_lines.text.trim());
    if (p == null || l == null || p < 1 || l < 1) {
      toast(context, 'اكتب رقمين صحيحين', bad: true);
      return;
    }
    final ok = await Plus.I.setLimits(p, l);
    if (mounted) toast(context, ok ? 'حُفظ: يصل الحدّ الجديد إلى الجميع حين يفتحون التطبيق' : 'تعذّر الحفظ', bad: !ok);
    if (ok) _load();
  }

  /// Opens (or closes) everything for one person, free.
  Future<void> _grant(String uid, bool on, {bool fromAsk = false}) async {
    try {
      await _db.collection('users').doc(uid).update({'grant': on});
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

  @override
  Widget build(BuildContext context) {
    final muted = mutedOf(context);
    String n(int? v) => v == null ? '…' : '$v';
    final free = (_all ?? 0) - (_subs ?? 0);
    return Scaffold(
      appBar: AppBar(
        title: const Text('خانة المطوّر', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [IconButton(onPressed: _load, icon: const Icon(CupertinoIcons.refresh))],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 30), children: [
          if (_err.isNotEmpty) Padding(padding: const EdgeInsets.all(8), child: Text(_err, style: const TextStyle(color: kRed))),
          // the numbers at a glance
          Row(children: [
            _Stat('المسجّلون', n(_all), CupertinoIcons.person_3_fill),
            const SizedBox(width: 10),
            _Stat('المشتركون', n(_subs), CupertinoIcons.checkmark_seal_fill, color: kGreen),
            const SizedBox(width: 10),
            _Stat('غير المشتركين', _all == null ? '…' : '$free', CupertinoIcons.person_fill, color: muted),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            _Stat('بلغوا حدّ القيود', n(_linesOut), CupertinoIcons.doc_text_fill, color: kRed),
            const SizedBox(width: 10),
            _Stat('بلغوا حدّ الأشخاص', n(_peopleOut), CupertinoIcons.person_2_fill, color: kRed),
          ]),
          const SizedBox(height: 18),
          GroupCard(title: 'حدود الدفتر المجاني', children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                Expanded(
                  child: TextField(
                    controller: _people,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    decoration: const InputDecoration(labelText: 'عدد الأشخاص'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _lines,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    decoration: const InputDecoration(labelText: 'عدد القيود'),
                  ),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 4),
              child: SoftButton(label: 'حفظ الحدود للجميع', height: 48, onTap: _saveLimits),
            ),
          ]),
          const SizedBox(height: 8),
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
          GroupCard(title: 'الأكثر استخدامًا', children: [
            if (_loading) const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator.adaptive())),
            if (!_loading && _top.isEmpty) Padding(padding: const EdgeInsets.all(14), child: Text('لا أحد بعد', style: TextStyle(color: muted))),
            for (final u in _top)
              GroupTile(
                icon: u['sub'] == true ? CupertinoIcons.checkmark_seal_fill : CupertinoIcons.person_fill,
                color: u['sub'] == true ? kGreen : null,
                title: '${u['name'] ?? ''}  •  ${u['num'] ?? ''}',
                subtitle: '${u['w'] ?? 0} قيدًا  •  ${u['p'] ?? 0} شخصًا${u['grant'] == true ? '  •  مفتوح مجانًا' : (u['sub'] == true ? '  •  مشترك' : '')}',
                trailing: TextButton(
                  onPressed: () => _grant('${u['uid']}', u['grant'] != true),
                  child: Text(u['grant'] == true ? 'أغلق' : 'افتح مجانًا'),
                ),
              ),
          ]),
        ]),
      ),
    );
  }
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
