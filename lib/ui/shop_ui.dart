import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../data/ledger.dart';
import '../data/pay_data.dart';
import '../l10n/tr.dart';
import '../services/links.dart';
import '../services/logos.dart';
import '../services/perks.dart';
import '../services/plus.dart';
import 'kit.dart';
import 'links_ui.dart';
import 'perks_ui.dart';
import 'staff_ui.dart';
import '../services/staff.dart';

bool get _arNames => Ledger.I.lang == 'ar' || Ledger.I.lang == 'ur';

/// The mark of a bank or wallet: the picture the developer put for it (or the shop's own), and
/// when there is none, its colour and first letters.
class PayMark extends StatelessWidget {
  final String name;
  final int color;
  final double size;
  final String own;
  const PayMark(this.name, this.color, {super.key, this.size = 42, this.own = ''});
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Logos.I,
      builder: (context, _) {
        Uint8List? pic = Logos.I.of(name);
        if (pic == null && own.isNotEmpty) {
          try {
            pic = base64Decode(own);
          } catch (_) {}
        }
        if (pic != null) {
          return Container(
            width: size,
            height: size,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(size * 0.3), border: Border.all(color: Colors.black.withValues(alpha: 0.08))),
            child: Image.memory(pic, fit: BoxFit.contain, gaplessPlayback: true, errorBuilder: (_, __, ___) => const SizedBox()),
          );
        }
        final words = name.replaceAll(RegExp(r'^(بنك|مصرف|البنك)\s+'), '').trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
        final t = words.isEmpty ? '?' : (words.length == 1 ? words.first.characters.take(2).toString() : '${words[0].characters.first}${words[1].characters.first}');
        return Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: Color(color), borderRadius: BorderRadius.circular(size * 0.3)),
          child: Text(t.toUpperCase(), style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: size * 0.36, height: 1.1)),
        );
      },
    );
  }
}

/// Asked once: is the book for a shop or for himself? It only decides what shows.
Future<void> askMerchantOnce(BuildContext context) async {
  final l = Ledger.I;
  if (l.merchant != null) return;
  final v = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (d) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      title: Text(tr('لمن تستعمل الدفتر؟'), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 19)),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(tr('نرتّب لك الدفتر على ما يناسبك. وتغيّره متى شئت من الإعدادات.'), textAlign: TextAlign.center, style: TextStyle(color: mutedOf(d), height: 1.6, fontWeight: FontWeight.w500)),
        const SizedBox(height: 16),
        SoftButton(label: tr('لمحلّي أو تجارتي'), icon: CupertinoIcons.building_2_fill, onTap: () => Navigator.pop(d, true)),
        const SizedBox(height: 10),
        SoftButton(label: tr('لنفسي'), icon: CupertinoIcons.person_fill, soft: true, onTap: () => Navigator.pop(d, false)),
      ]),
    ),
  );
  l.setMerchant(v ?? false);
  if (v == true && context.mounted) {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ShopScreen(first: true)));
  }
}

/// «محلّي»: everything of the shop in one tidy place.
class ShopScreen extends StatelessWidget {
  final bool first;
  const ShopScreen({super.key, this.first = false});

  Future<void> _name(BuildContext context) async {
    final t = await askText(context, tr('اسم المحل'), initial: Perks.I.shopName, hint: tr('مثل: بقالة الأمانة'));
    if (t == null) return;
    Perks.I.shopName = t.trim();
    Perks.I.changed();
  }

  @override
  Widget build(BuildContext context) {
    final l = Ledger.I;
    return Scaffold(
      appBar: AppBar(title: Text(tr('محلّي'))),
      body: ListenableBuilder(
        listenable: Listenable.merge([l, Perks.I, Links.I]),
        builder: (context, _) {
          final name = Perks.I.shopName.trim();
          final muted = mutedOf(context);
          final waiting = Links.I.items.where((x) => x.kind == 'p' && x.waiting).length;
          return ListView(padding: const EdgeInsets.only(top: 6, bottom: 40), children: [
            // the shop's card
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF2C2C2E), Color(0xFF0A0A0A)]),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 18, offset: const Offset(0, 8))],
                ),
                child: Row(children: [
                  PayMark(name.isEmpty ? tr('محلّي') : name, 0xFF3A3A3C, size: 58),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(name.isEmpty ? tr('اكتب اسم محلّك') : name, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Row(children: [
                        Icon(Links.I.trusted ? Icons.verified_user_rounded : CupertinoIcons.person_2_fill, size: 15, color: kGoldLight),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            Links.I.trusted ? tr('تاجر موثوق') : tr('{0} زبونًا', [l.accounts.where((a) => !a.archived).length]),
                            style: const TextStyle(color: kGoldLight, fontWeight: FontWeight.w600, fontSize: 13),
                          ),
                        ),
                      ]),
                    ]),
                  ),
                  Material(
                    color: Colors.white.withValues(alpha: 0.14),
                    shape: StadiumBorder(side: BorderSide(color: Colors.white.withValues(alpha: 0.25))),
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: () => _name(context),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(CupertinoIcons.pencil, color: Colors.white, size: 17),
                          const SizedBox(width: 5),
                          Text(tr('تعديل'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13.5)),
                        ]),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
            if (first)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 2, 24, 6),
                child: Text(tr('جهّز محلّك في خطوات قصيرة: الاسم، ثم طرق الدفع. وتتخطّى ما تشاء.'), style: TextStyle(color: muted, height: 1.6, fontWeight: FontWeight.w500, fontSize: 13.5)),
              ),
            GroupCard(title: tr('العاملون معك'), children: [
              ListenableBuilder(
                listenable: Staff.I,
                builder: (context, _) => GroupTile(
                  icon: CupertinoIcons.person_3_fill,
                  color: const Color(0xFF5856D6),
                  title: tr('عمال المحل'),
                  subtitle: Staff.I.workers.isEmpty ? tr('يكتبون في دفتر المحل من جوالاتهم، وأنت تحدد ما يستطيعه كل واحد') : Staff.I.workers.map((w) => w.name).join(tr('، ')),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WorkersScreen())),
                ),
              ),
            ]),
            GroupCard(title: tr('الاستلام من الزبائن'), children: [
              GroupTile(
                icon: CupertinoIcons.creditcard_fill,
                color: kGreen,
                title: tr('طرق الدفع'),
                subtitle: l.pays.isEmpty ? tr('أضف بنكك أو محفظتك ليراها الزبون في رابطه') : l.pays.map((p) => p.name).join(tr('، ')),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PayWaysScreen())),
              ),
              GroupTile(
                icon: Icons.request_quote_rounded,
                color: kGoldDeep,
                title: tr('المطالبات'),
                subtitle: waiting == 0 ? tr('اطلب السداد من صفحة أي زبون: «ذكّره» ثم «طالبه بالسداد»') : tr('{0} مطالبة بانتظار صورة السداد', [waiting]),
              ),
            ]),
            GroupCard(title: tr('إشعارات الزبائن'), children: [
              GroupTile(
                icon: CupertinoIcons.paperplane_fill,
                title: tr('رسالة للزبون مع كل قيد جديد'),
                subtitle: tr('يعرف في وقتها ما سُجّل عليه ورصيده، فلا يختلف معك. تُرسل من جوالك بالإرسال التلقائي.'),
                trailing: Switch.adaptive(
                  value: l.noticeEach,
                  onChanged: (v) async {
                    if (v && !await needAuto(context)) return;
                    l.noticeEach = v;
                    l.savePrefs();
                  },
                ),
              ),
              GroupTile(
                icon: Icons.send_and_archive_rounded,
                title: tr('إعداد الإرسال التلقائي'),
                subtitle: tr('الاختصار، ونص الرسالة، ومن يُرسل إليهم'),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AutoSendScreen())),
              ),
            ]),
            GroupCard(title: tr('سمعة المحل'), children: const [TrustedBadge()]),
            const WeekCard(),
            if (Plus.I.launch)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 10, 24, 0),
                child: Text(tr('عرض الإطلاق: كل الميزات مفتوحة لك {0} يومًا', [Plus.I.launchLeft]), textAlign: TextAlign.center, style: TextStyle(color: toneOf(context), fontWeight: FontWeight.w700, fontSize: 13)),
              ),
          ]);
        },
      ),
    );
  }
}

/// «طرق الدفع»: the shop's banks and wallets, each with his number; the customer sees them in his link.
class PayWaysScreen extends StatelessWidget {
  const PayWaysScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = Ledger.I;
    return Scaffold(
      appBar: AppBar(title: Text(tr('طرق الدفع'))),
      body: ListenableBuilder(
        listenable: l,
        builder: (context, _) => ListView(padding: const EdgeInsets.only(top: 6, bottom: 40), children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 10),
            child: Text(tr('يراها زبونك في رابط الإقرار والمطالبة، فينسخ الرقم ويدفع لك مباشرة، ثم يرسل صورة الحوالة. المال يصلك أنت، ولا يمرّ بالتطبيق.'),
                style: TextStyle(color: mutedOf(context), height: 1.7, fontWeight: FontWeight.w500, fontSize: 13.5)),
          ),
          if (l.pays.isNotEmpty)
            GroupCard(children: [
              for (final p in l.pays)
                InkWell(
                  onTap: () => _edit(context, p),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Row(children: [
                      PayMark(p.name, p.color, own: p.img),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                          if (p.value.isNotEmpty) Text(p.value, textDirection: TextDirection.ltr, style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w600, fontSize: 13.5)),
                          if (p.url.isNotEmpty) Text(tr('معها رابط «ادفع الآن»'), style: const TextStyle(color: kGreen, fontWeight: FontWeight.w600, fontSize: 12.5)),
                        ]),
                      ),
                      Icon(CupertinoIcons.pencil, size: 18, color: mutedOf(context)),
                    ]),
                  ),
                ),
            ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: SoftButton(label: tr('أضف طريقة دفع'), icon: Icons.add_rounded, onTap: () => _add(context)),
          ),
        ]),
      ),
    );
  }

  static Future<void> _add(BuildContext context) async {
    final picked = await Navigator.of(context).push<(String, String)>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const PickWay()));
    if (picked == null || !context.mounted) return;
    var name = picked.$1;
    if (name.isEmpty) {
      final n = await askText(context, tr('اسم البنك أو المحفظة'), hint: tr('مثل: بنك كذا'));
      if (n == null || n.trim().isEmpty || !context.mounted) return;
      name = n.trim();
    }
    await _edit(context, PayWay(id: newId(), name: name, country: picked.$2, color: payColor(name)), isNew: true);
  }

  static Future<void> _edit(BuildContext context, PayWay p, {bool isNew = false}) async {
    final value = TextEditingController(text: p.value), url = TextEditingController(text: p.url);
    var img = p.img;
    final v = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (bc) => StatefulBuilder(
        builder: (bc, set) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(bc).viewInsets.bottom),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [PayMark(p.name, p.color, own: img), const SizedBox(width: 12), Expanded(child: Text(p.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)))]),
                const SizedBox(height: 14),
                TextField(
                  controller: value,
                  autofocus: isNew,
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(labelText: tr('رقم حسابك أو جوالك أو اسمك فيه'), hintText: '123456789'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: url,
                  keyboardType: TextInputType.url,
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(labelText: tr('رابط دفع (اختياري)'), hintText: 'https://', helperText: tr('مثل رابط PayPal أو Cash App أو رابط دفع Stripe: يظهر للزبون زر «ادفع الآن»'), helperMaxLines: 2),
                ),
                const SizedBox(height: 12),
                // his own picture: what the customer scans or knows the bank by
                if (img.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Center(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.memory(base64Decode(img), height: 150, fit: BoxFit.contain, gaplessPlayback: true, errorBuilder: (_, __, ___) => const SizedBox()),
                      ),
                    ),
                  ),
                Row(children: [
                  Expanded(
                    child: SoftButton(
                      label: img.isEmpty ? tr('أضف صورة (رمز QR أو صورة حسابك)') : tr('غيّر الصورة'),
                      icon: CupertinoIcons.photo,
                      height: 46,
                      soft: true,
                      onTap: () async {
                        try {
                          final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1200);
                          if (f == null) return;
                          final s = Logos.shrinkOwn(await f.readAsBytes());
                          if (s == null) {
                            if (bc.mounted) toast(bc, tr('تعذّر فتح الصورة'), bad: true);
                            return;
                          }
                          set(() => img = s);
                        } catch (_) {}
                      },
                    ),
                  ),
                  if (img.isNotEmpty) ...[
                    const SizedBox(width: 10),
                    SoftButton(label: tr('أزل الصورة'), color: kRed, height: 46, soft: true, onTap: () => set(() => img = '')),
                  ],
                ]),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
                  child: Text(tr('يراها زبونك مع رقم حسابك في الرابط.'), style: TextStyle(color: mutedOf(bc), fontSize: 12.5, fontWeight: FontWeight.w500)),
                ),
                const SizedBox(height: 14),
                Row(children: [
                  if (!isNew) ...[
                    Expanded(child: SoftButton(label: tr('حذف'), color: kRed, onTap: () => Navigator.pop(bc, 'del'))),
                    const SizedBox(width: 10),
                  ],
                  Expanded(flex: 2, child: SoftButton(label: tr('حفظ'), onTap: () => Navigator.pop(bc, 'save'))),
                ]),
              ]),
            ),
          ),
        ),
      ),
    );
    if (v == null || !context.mounted) return;
    final l = Ledger.I;
    if (v == 'del') {
      l.pays.removeWhere((x) => x.id == p.id);
      l.touch();
      return;
    }
    var u = url.text.trim();
    if (u.isNotEmpty && !u.startsWith('http')) u = 'https://$u';
    if (value.text.trim().isEmpty && u.isEmpty && img.isEmpty) {
      toast(context, tr('اكتب رقم حسابك أو رابط الدفع'), bad: true);
      return;
    }
    p
      ..value = value.text.trim()
      ..url = u
      ..img = img;
    if (!l.pays.any((x) => x.id == p.id)) l.pays.add(p);
    l.touch();
  }
}

/// Choosing a bank or wallet: he writes his country (or the bank's name) and sees what it has.
class PickWay extends StatefulWidget {
  /// For the developer's panel: the title to show, and no «طريقة أخرى».
  final String? title;
  const PickWay({super.key, this.title});
  @override
  State<PickWay> createState() => _PickWayState();
}

class _PickWayState extends State<PickWay> {
  final _q = TextEditingController();
  String? _open;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final k = normName(_q.text.trim());
    // what the developer added from his panel: «CC|name»
    final extra = <String, List<String>>{};
    for (final e in Plus.extraPay) {
      final i = e.indexOf('|');
      if (i > 0) extra.putIfAbsent(e.substring(0, i).trim().toUpperCase(), () => []).add(e.substring(i + 1).trim());
    }
    List<String> waysOf(PayCountry c) => [for (final w in c.ways) _arNames ? w.$1 : w.$2, ...?extra[c.code]];
    bool hit(String s) => k.isEmpty || normName(s).contains(k);
    final rows = <Widget>[];
    for (final c in kPayCountries) {
      final cname = _arNames ? c.ar : c.en;
      final byCountry = hit(c.ar) || hit(c.en);
      final ways = waysOf(c).where((w) => byCountry || hit(w)).toList();
      if (ways.isEmpty) continue;
      final open = k.isNotEmpty || _open == c.code;
      rows.add(GroupCard(children: [
        InkWell(
          onTap: () => setState(() => _open = _open == c.code ? null : c.code),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(children: [
              Expanded(child: Text(cname, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16.5))),
              Text('${ways.length}', style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w700)),
              const SizedBox(width: 6),
              Icon(open ? CupertinoIcons.chevron_up : CupertinoIcons.chevron_down, size: 16, color: mutedOf(context)),
            ]),
          ),
        ),
        if (open)
          for (final w in ways)
            InkWell(
              onTap: () => Navigator.pop(context, (w, c.code)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                child: Row(children: [PayMark(w, payColor(w), size: 36), const SizedBox(width: 12), Expanded(child: Text(w, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)))]),
              ),
            ),
      ]));
    }
    return Scaffold(
      appBar: AppBar(title: Text(widget.title ?? tr('أضف طريقة دفع'))),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
          child: TextField(
            controller: _q,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(hintText: tr('اكتب اسم دولتك أو بنكك'), prefixIcon: const Icon(Icons.search_rounded)),
          ),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.only(bottom: 40), children: [
            ...rows,
            if (widget.title == null) GroupCard(children: [
              GroupTile(
                icon: Icons.add_rounded,
                title: tr('طريقة أخرى'),
                subtitle: tr('لم تجد بنكك أو محفظتك؟ اكتب اسمها بنفسك'),
                onTap: () {
                  HapticFeedback.selectionClick();
                  Navigator.pop(context, ('', ''));
                },
              ),
            ]),
          ]),
        ),
      ]),
    );
  }
}
