import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/ledger.dart';
import '../l10n/tr.dart';
import '../services/export.dart';
import '../services/links.dart';
import 'entry.dart';
import 'kit.dart';
import 'statement.dart';

bool _signedIn(BuildContext c) {
  var ok = false;
  try {
    ok = FirebaseAuth.instance.currentUser != null;
  } catch (_) {}
  if (!ok) toast(c, tr('ادخل بحسابك أولًا من «حسابي» ليُرسل الرابط'), bad: true);
  return ok;
}

/// Where the made link goes: WhatsApp, a text message, or wherever he shares it.
Future<void> _sendOut(BuildContext c, Account a, String text) async {
  final v = await showModalBottomSheet<String>(
    context: c,
    showDragHandle: true,
    builder: (bc) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(tr('الرابط جاهز، أرسله إلى {0}', [a.name]), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          GroupCard(children: [
            GroupTile(icon: CupertinoIcons.chat_bubble_2_fill, color: const Color(0xFF25A35A), title: tr('واتساب'), onTap: () => Navigator.pop(bc, 'wa')),
            GroupTile(icon: CupertinoIcons.chat_bubble_text_fill, title: tr('رسالة نصية'), onTap: () => Navigator.pop(bc, 'sms')),
            GroupTile(icon: CupertinoIcons.share, title: tr('مشاركة'), onTap: () => Navigator.pop(bc, 'share')),
          ]),
        ]),
      ),
    ),
  );
  if (v == null) return;
  if (v == 'wa') {
    final ok = await sendWhatsApp(text, phone: a.phone);
    if (!ok && c.mounted) toast(c, tr('تعذّر فتح واتساب'), bad: true);
  } else if (v == 'sms') {
    await sendSms(text, phone: a.phone);
  } else {
    await shareText(text);
  }
}

/// «أرسل رابط الإقرار»: the customer opens it and agrees or objects, line by line.
Future<void> sendConfirmLink(BuildContext c, Account a) async {
  if (!_signedIn(c)) return;
  if (Ledger.I.entriesOf(a.id).isEmpty) {
    toast(c, tr('لا قيود في هذا الحساب بعد'), bad: true);
    return;
  }
  toast(c, tr('يُجهَّز الرابط…'));
  final url = await Links.I.create(a);
  if (!c.mounted) return;
  if (url == null) {
    toast(c, tr('تعذّر إنشاء الرابط، تحقق من الإنترنت'), bad: true);
    return;
  }
  final text = tr('السلام عليكم {0}، هذا طلب إقرار منك على رصيدك عند «{1}»: {2}.\nاضغط على الرابط للإقرار بالرصيد أو الاعتراض عليه:\n{3}', [a.name, Links.shop(), Links.balanceForHim(a), url]);
  await _sendOut(c, a, text);
}

/// «طالبه بالسداد»: a link on which he may send one picture of his payment.
Future<void> sendPayLink(BuildContext c, Account a) async {
  if (!_signedIn(c)) return;
  final b = Ledger.I.mainBalance(a);
  final amount = await askText(c, tr('كم تطالبه؟'), initial: b.$2 > 0 ? '${money(b.$2)} ${curName(b.$1)}' : '', hint: tr('مثل: 50 دولار'));
  if (amount == null || amount.trim().isEmpty || !c.mounted) return;
  toast(c, tr('يُجهَّز الرابط…'));
  final url = await Links.I.create(a, kind: 'p', amount: amount.trim());
  if (!c.mounted) return;
  if (url == null) {
    toast(c, tr('تعذّر إنشاء الرابط، تحقق من الإنترنت'), bad: true);
    return;
  }
  final text = tr('السلام عليكم {0}، نرجو سداد {1} عند «{2}».\nبعد السداد اضغط الرابط وأرسل صورة الحوالة أو الإيصال:\n{3}', [a.name, amount.trim(), Links.shop(), url]);
  await _sendOut(c, a, text);
}

String _when(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${dateText(d)} ${timeText(d)}';
}

/// Under the account's name: where its agreement link stands.
class LinkStatus extends StatelessWidget {
  final Account a;
  const LinkStatus(this.a, {super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Links.I,
        builder: (context, _) {
          final l = Links.I.lastConfirm(a.id);
          final pay = Links.I.payOpen(a.id);
          if (l == null && pay == null) return const SizedBox.shrink();
          final rows = <(IconData, Color, String, VoidCallback?)>[];
          if (l != null) {
            if (l.waiting) {
              rows.add((CupertinoIcons.clock_fill, kGoldDeep, tr('أُرسل طلب الإقرار {0}، بانتظار الرد', [agoText(l.at)]), null));
            } else if (l.agreedAll) {
              rows.add((Icons.verified_rounded, kGreen, tr('أقرّ برصيده من الرابط: {0}', [_when(l.repliedAt)]), null));
            } else {
              final n = l.objected.length;
              rows.add((
                CupertinoIcons.exclamationmark_circle_fill,
                kRed,
                l.open.isEmpty ? tr('اعترض على {0} قيد ورددتَ عليه: {1}', [n, _when(l.repliedAt)]) : tr('اعترض على {0} قيد: {1}. اضغط لتردّ', [n, _when(l.repliedAt)]),
                l.open.isEmpty ? null : () => answerObjection(context, l, l.open.first)
              ));
            }
          }
          if (pay != null) {
            rows.add(pay.waiting
                ? (CupertinoIcons.clock_fill, kGoldDeep, tr('طالبتَه بسداد {0}، بانتظار الصورة', [pay.amount]), null)
                : (CupertinoIcons.photo_fill, kGreen, tr('أرسل صورة سداد {0}. اضغط لتراها', [pay.amount]), () => reviewPicture(context, pay)));
          }
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
            child: Column(children: [
              for (final r in rows)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Material(
                    color: r.$2.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(18),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: r.$4,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                        child: Row(children: [
                          Icon(r.$1, color: r.$2, size: 19),
                          const SizedBox(width: 8),
                          Expanded(child: Text(r.$3, style: TextStyle(color: r.$2, fontWeight: FontWeight.w800, fontSize: 13, height: 1.4))),
                        ]),
                      ),
                    ),
                  ),
                ),
            ]),
          );
        },
      );
}

/// Beside a line in the statement: what the customer said of it through the link.
class LinkMark extends StatelessWidget {
  final Entry e;
  const LinkMark(this.e, {super.key});
  @override
  Widget build(BuildContext context) {
    final m = Links.I.markOf(e);
    if (m == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 6),
      child: Icon(m == 'y' ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.xmark_circle_fill, size: 17, color: m == 'y' ? kGreen : kRed),
    );
  }
}

/// The shop answers an objection: it was put right, or the line stands.
Future<void> answerObjection(BuildContext c, Link l, String entry) async {
  final e = Links.I.line(entry);
  final his = l.notes[entry] ?? '';
  final v = await showModalBottomSheet<String>(
    context: c,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (bc) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Column(children: [
              Text(Links.I.lineText(entry), textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              if (his.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(tr('قال الزبون: {0}', [his]), textAlign: TextAlign.center, style: const TextStyle(color: kRed, fontWeight: FontWeight.w700, height: 1.5)),
              ],
            ]),
          ),
          const SizedBox(height: 8),
          GroupCard(children: [
            GroupTile(
                icon: CupertinoIcons.pencil_circle_fill,
                color: kGreen,
                title: tr('صحّحتُه'),
                subtitle: tr('عدّل القيد أو احذفه، فيتصحّح الرصيد عندك وعند الزبون'),
                onTap: () => Navigator.pop(bc, 'fixed')),
            GroupTile(icon: Icons.verified_rounded, color: kGoldDeep, title: tr('القيد صحيح'), subtitle: tr('اكتب له السبب فيراه تحت اعتراضه'), onTap: () => Navigator.pop(bc, 'right')),
          ]),
        ]),
      ),
    ),
  );
  if (v == null || !c.mounted) return;
  var word = '';
  if (v == 'fixed') {
    if (e != null) {
      await openEntry(c, edit: e);
      if (!c.mounted) return;
    }
    final ok = await confirm(c, tr('صحّحتَ القيد؟'), tr('يرى الزبون أنك صحّحته، ويرى القيود والرصيد كما هي الآن.'), yes: tr('نعم، صحّحتُه'));
    if (!ok) return;
  } else {
    final t = await askText(c, tr('لماذا القيد صحيح؟'), hint: tr('مثل: أخذتَ الماء يوم الخميس'));
    if (t == null) return;
    word = t.trim();
  }
  final sent = await Links.I.answer(l, entry, v, word);
  if (c.mounted) toast(c, sent ? tr('وصل ردّك إلى صفحة الزبون') : tr('حُفظ ردّك هنا، وتعذّر إرساله الآن'), bad: !sent);
}

/// The picture of payment he sent: the shop looks, then confirms (a payment is written) or refuses.
Future<void> reviewPicture(BuildContext c, Link l) async {
  final a = Ledger.I.account(l.acc);
  if (a == null) return;
  final img = await Links.I.picture(l);
  if (!c.mounted) return;
  final v = await showDialog<String>(
    context: c,
    builder: (d) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      title: Text(tr('صورة سداد من {0}', [a.name]), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(l.amount, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
        if (l.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(l.note, textAlign: TextAlign.center)),
        const SizedBox(height: 10),
        if (img != null)
          GestureDetector(
            onTap: () => showPhoto(c, img),
            child: ClipRRect(borderRadius: BorderRadius.circular(16), child: ConstrainedBox(constraints: const BoxConstraints(maxHeight: 320), child: Image.memory(img, fit: BoxFit.contain))),
          )
        else
          Text(tr('الصورة غير موجودة على هذا الجوال'), style: TextStyle(color: mutedOf(c))),
      ]),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, 'n'), child: Text(tr('رفض'), style: const TextStyle(color: kRed))),
        TextButton(onPressed: () => Navigator.pop(d), child: Text(tr('لاحقًا'))),
        TextButton(onPressed: () => Navigator.pop(d, 'y'), child: Text(tr('تأكيد'))),
      ],
    ),
  );
  if (v == null || !c.mounted) return;
  if (v == 'n') {
    final why = await askText(c, tr('سبب الرفض'), hint: tr('مثل: الصورة غير واضحة'));
    if (why == null) return;
    await Links.I.decide(l, false, why: why.trim());
    if (c.mounted) toast(c, tr('رُفضت الصورة، ويرى الزبون السبب'));
    return;
  }
  final digits = RegExp(r'[0-9]+([.,][0-9]+)?').firstMatch(westDigits(l.amount))?.group(0) ?? '';
  final t = await askText(c, tr('مبلغ السداد ({0})', [curName(a.cur)]), initial: digits.replaceAll(',', ''), type: const TextInputType.numberWithOptions(decimal: true));
  if (t == null || !c.mounted) return;
  final amount = double.tryParse(westDigits(t).replaceAll(',', ''));
  if (amount == null || amount <= 0) {
    toast(c, tr('اكتب المبلغ بالأرقام'), bad: true);
    return;
  }
  Ledger.I.addEntry(acc: a.id, amount: amount, dir: kIOwe, cur: a.cur, note: tr('سداد بصورة الحوالة'));
  await Links.I.decide(l, true);
  if (c.mounted) toast(c, tr('سُجّل السداد ونقص الرصيد'));
}

/// In «التنبيهات»: the objections (those waiting first, then the answered), the payment pictures,
/// and the links nobody answered for three days.
class LinksAlerts extends StatelessWidget {
  const LinksAlerts({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Links.I,
        builder: (context, _) {
          final ls = Links.I;
          final all = ls.objections.where((o) => Ledger.I.account(o.$1.acc) != null).toList();
          final fresh = all.where((o) => !o.$1.answers.containsKey(o.$2)).toList();
          final old = all.where((o) => o.$1.answers.containsKey(o.$2)).take(30).toList();
          final pics = ls.pictures.where((l) => Ledger.I.account(l.acc) != null).toList();
          final silent = ls.silent;
          if (all.isEmpty && pics.isEmpty && silent.isEmpty) return const SizedBox.shrink();
          Widget row((Link, String) o, {required bool open}) {
            final a = Ledger.I.account(o.$1.acc)!;
            final his = o.$1.notes[o.$2] ?? '';
            final ans = o.$1.answers[o.$2];
            final sub = [
              ls.lineText(o.$2),
              if (his.isNotEmpty) tr('قال: {0}', [his]),
              if (ans != null) (ans['k'] == 'fixed' ? tr('ردّك: صحّحتُه') : tr('ردّك: القيد صحيح{0}', ['${ans['t'] ?? ''}'.isEmpty ? '' : '، ${ans['t']}'])),
              _when(o.$1.repliedAt),
            ].join('\n');
            return GroupTile(
              icon: open ? CupertinoIcons.exclamationmark_circle_fill : CupertinoIcons.checkmark_circle_fill,
              color: open ? kRed : kGreen,
              title: tr('اعترض {0}', [a.name]),
              subtitle: sub,
              onTap: open ? () => answerObjection(context, o.$1, o.$2) : () => openStatement(context, a),
            );
          }

          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (pics.isNotEmpty)
              GroupCard(title: tr('صور السداد'), children: [
                for (final l in pics)
                  GroupTile(
                    icon: CupertinoIcons.photo_fill,
                    color: kGreen,
                    title: tr('{0} أرسل صورة سداد {1}', [Ledger.I.account(l.acc)!.name, l.amount]),
                    subtitle: _when(l.repliedAt),
                    onTap: () => reviewPicture(context, l),
                  ),
              ]),
            if (fresh.isNotEmpty) GroupCard(title: tr('الاعتراضات الجديدة'), children: [for (final o in fresh) row(o, open: true)]),
            if (silent.isNotEmpty)
              GroupCard(title: tr('لم يردّوا منذ ثلاثة أيام'), children: [
                for (final l in silent)
                  GroupTile(
                    icon: CupertinoIcons.clock_fill,
                    color: kGoldDeep,
                    title: Ledger.I.account(l.acc)!.name,
                    subtitle: l.kind == 'c' ? tr('أُرسل طلب الإقرار {0}. اضغط لتعيد الإرسال', [agoText(l.at)]) : tr('طالبتَه بالسداد {0}. اضغط لتعيد الإرسال', [agoText(l.at)]),
                    onTap: () async {
                      final a = Ledger.I.account(l.acc)!;
                      await Links.I.cancel(l);
                      if (!context.mounted) return;
                      if (l.kind == 'c') {
                        await sendConfirmLink(context, a);
                      } else {
                        await sendPayLink(context, a);
                      }
                    },
                  ),
              ]),
            if (old.isNotEmpty) GroupCard(title: tr('الاعتراضات السابقة'), children: [for (final o in old) row(o, open: false)]),
          ]);
        },
      );
}

/// Says once, on whatever page is open, what just arrived through a link.
class LinkSays extends StatefulWidget {
  final Widget child;
  const LinkSays({super.key, required this.child});
  @override
  State<LinkSays> createState() => _LinkSaysState();
}

class _LinkSaysState extends State<LinkSays> {
  @override
  void initState() {
    super.initState();
    Links.I.said.addListener(_say);
  }

  @override
  void dispose() {
    Links.I.said.removeListener(_say);
    super.dispose();
  }

  void _say() {
    final t = Links.I.said.value;
    if (t.isEmpty || !mounted) return;
    toast(context, t);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// «تاجر موثوق»: shown once enough customers agreed their balances through the links.
class TrustedBadge extends StatelessWidget {
  const TrustedBadge({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Links.I,
        builder: (context, _) {
          final n = Links.I.agreed.length;
          final on = Links.I.trusted;
          return GroupTile(
            icon: Icons.verified_user_rounded,
            color: on ? kGreen : kGoldDeep,
            title: on ? tr('تاجر موثوق') : tr('علامة «تاجر موثوق»'),
            subtitle: on
                ? tr('أقرّ {0} من زبائنك بأرصدتهم، وتظهر العلامة لهم في صفحة الإقرار', [n])
                : tr('تنالها حين يقرّ {0} من زبائنك بأرصدتهم من الرابط. أقرّ حتى الآن: {1}', [Links.trustAt, n]),
          );
        },
      );
}


/// «ملخّص الأسبوع»: what was lent and paid in the last seven days, what is owed to him in all, and
/// the three who have owed the longest. Counted on the phone from his own book.
class WeekCard extends StatelessWidget {
  const WeekCard({super.key});
  @override
  Widget build(BuildContext context) {
    final l = Ledger.I;
    final now = DateTime.now().millisecondsSinceEpoch;
    final from = now - 7 * 86400000;
    final lent = <String, double>{}, paid = <String, double>{};
    for (final e in l.entries) {
      if (e.date < from || e.date > now || e.link != null) continue;
      final m = e.dir > 0 ? lent : paid;
      m[e.cur] = (m[e.cur] ?? 0) + e.amount;
    }
    if (lent.isEmpty && paid.isEmpty) return const SizedBox.shrink();
    final owed = <String, double>{};
    for (final a in l.accounts) {
      if (a.archived) continue;
      l.balances(a.id).forEach((c, v) {
        if (v > 0) owed[c] = (owed[c] ?? 0) + v;
      });
    }
    final lateOnes = l.accounts.where((a) => !a.archived && l.mainBalance(a).$2 > 0).toList()..sort((a, b) => l.lastMove(a.id).compareTo(l.lastMove(b.id)));
    String sum(Map<String, double> m) => m.isEmpty ? tr('لا شيء') : m.entries.map((e) => '${money(e.value)} ${curName(e.key)}').join(tr('، '));
    final muted = mutedOf(context);
    Widget line(String k, String v, Color c) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 118, child: Text(k, style: TextStyle(color: muted, fontWeight: FontWeight.w700, fontSize: 13))),
            Expanded(child: Text(v, style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: 14, height: 1.4))),
          ]),
        );
    return GroupCard(title: tr('ملخّص أسبوعك'), children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          line(tr('ديون جديدة'), sum(lent), kRed),
          line(tr('سدّدوا لك'), sum(paid), kGreen),
          line(tr('لك عند الناس'), sum(owed), toneOf(context)),
          if (lateOnes.isNotEmpty) line(tr('الأكثر تأخرًا'), lateOnes.take(3).map((a) => a.name).join(tr('، ')), muted),
        ]),
      ),
    ]);
  }
}


/// «أرصدتي عند المحلات»: what reached him as a customer from every shop, kept with his account when he
/// signed in on a link's page. One read when the page opens.
class MyShopsScreen extends StatefulWidget {
  const MyShopsScreen({super.key});
  @override
  State<MyShopsScreen> createState() => _MyShopsScreenState();
}

class _MyShopsScreenState extends State<MyShopsScreen> {
  late Future<List<Map<String, dynamic>>> _f = _get();

  Future<List<Map<String, dynamic>>> _get() async {
    try {
      return await Links.I.mine();
    } catch (_) {
      return [
        {'err': 1}
      ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = mutedOf(context);
    return Scaffold(
      appBar: AppBar(title: Text(tr('أرصدتي عند المحلات'))),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _f,
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator.adaptive());
          final list = snap.data!;
          final failed = list.length == 1 && list.first['err'] == 1;
          return RefreshIndicator(
            onRefresh: () async {
              setState(() => _f = _get());
              await _f;
            },
            child: ListView(padding: const EdgeInsets.only(top: 6, bottom: 40), children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 10),
                child: Text(
                  failed
                      ? tr('تعذّر التحميل، تحقق من الإنترنت')
                      : tr('حين يرسل لك محل رابط إقرار، افتحه واضغط «سجّل دخولك» بالحساب نفسه، فيظهر هنا رصيدك عنده. والقيود الجديدة تصل خلال ساعة من تسجيلها.'),
                  style: TextStyle(color: muted, height: 1.7, fontWeight: FontWeight.w600, fontSize: 13.5),
                ),
              ),
              if (!failed && list.isNotEmpty)
                GroupCard(children: [
                  for (final m in list)
                    GroupTile(
                      icon: m['k'] == 'p' ? Icons.request_quote_rounded : CupertinoIcons.building_2_fill,
                      color: ((m['s'] as num?) ?? 0) > 0 ? kGreen : kGoldDeep,
                      title: '${m['shop'] ?? ''}',
                      subtitle: '${m['k'] == 'p' ? (m['am'] ?? '') : (m['b'] ?? '')}\n${((m['s'] as num?) ?? 0) > 0 ? tr('أجبتَ') : tr('بانتظار ردّك')} • ${_when(((m['at'] as num?) ?? 0).toInt())}',
                      onTap: () => launchUrl(Uri.parse('${Links.page}?i=${m['id']}'), mode: LaunchMode.inAppBrowserView),
                    ),
                ]),
            ]),
          );
        },
      ),
    );
  }
}
