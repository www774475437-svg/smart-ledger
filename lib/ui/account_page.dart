import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../data/ledger.dart' hide Account;
import '../l10n/tr.dart';
import '../services/account.dart';
import '../services/cloud.dart';
import '../services/plus.dart';
import 'links_ui.dart';
import 'kit.dart';
import 'plus_screen.dart';

/// The card at the top of the settings: his name, his number and the member badge. It opens his page.
class AccountSummary extends StatelessWidget {
  const AccountSummary({super.key});
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([Account.I, Plus.I]),
      builder: (context, _) {
        final a = Account.I;
        final on = Account.needed && a.complete;
        final gold = Plus.I.subscribed || !Plus.sold;
        final name = on ? a.name : tr('دفتر الحسابات الذكي');
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
          child: Material(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(26),
            child: InkWell(
              borderRadius: BorderRadius.circular(26),
              onTap: on ? () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AccountPage())) : null,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(color: gold ? kGold : const Color(0x14000000), width: gold ? 1.4 : 1),
                ),
                child: Row(children: [
                  _Face(name: name, size: 58),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 3),
                      Text(on ? tr('رقمك: {0}', [a.number]) : tr('{0} حساب • {1} قيد', [Ledger.I.accounts.length, Ledger.I.entries.length]),
                          style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w600)),
                    ]),
                  ),
                  if (gold) const MemberBadge(),
                  if (on) ...[
                    const SizedBox(width: 6),
                    Icon(uiRtl ? CupertinoIcons.chevron_left : CupertinoIcons.chevron_right, size: 18, color: mutedOf(context)),
                  ],
                ]),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The small gold «عضو» badge.
class MemberBadge extends StatelessWidget {
  const MemberBadge({super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), gradient: const LinearGradient(colors: [Color(0xFFE9CD7E), kGoldDeep])),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(CupertinoIcons.checkmark_seal_fill, size: 14, color: Colors.white),
          const SizedBox(width: 4),
          Text(tr('عضو'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5)),
        ]),
      );
}

class _Face extends StatelessWidget {
  final String name;
  final double size;
  const _Face({required this.name, this.size = 96});
  @override
  Widget build(BuildContext context) {
    final t = name.trim();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF2A2113), Color(0xFF0F0C07)]),
        border: Border.all(color: kGold, width: size > 70 ? 4 : 2),
      ),
      alignment: Alignment.center,
      child: Text(t.isEmpty ? '؟' : t.characters.first, style: TextStyle(color: const Color(0xFFE9C46A), fontSize: size * 0.42, fontWeight: FontWeight.w800)),
    );
  }
}

/// «حسابك»: who he is, what is in his book, his membership, then leaving and deleting at the end.
class AccountPage extends StatelessWidget {
  const AccountPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('حسابك'))),
      body: ListenableBuilder(
        listenable: Listenable.merge([Account.I, Plus.I, Ledger.I, Cloud.I]),
        builder: (context, _) {
          final a = Account.I;
          final l = Ledger.I;
          final p = Plus.I;
          final muted = mutedOf(context);
          final t = l.totals()[l.defaultCur];
          final until = p.paidUntil;
          return ListView(padding: const EdgeInsets.only(bottom: 40), children: [
            const SizedBox(height: 12),
            Center(child: _Face(name: a.name)),
            const SizedBox(height: 12),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Flexible(child: Text(a.name, textAlign: TextAlign.center, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800))),
              if (p.subscribed) ...[const SizedBox(width: 8), const Icon(CupertinoIcons.checkmark_seal_fill, color: kGold, size: 24)],
            ]),
            const SizedBox(height: 4),
            Text('#${a.number}', textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 16, fontWeight: FontWeight.w700)),
            Text(a.email, textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 13)),
            const SizedBox(height: 14),
            Center(
              child: SoftButton(
                label: tr('غيّر اسمك'),
                icon: CupertinoIcons.pencil,
                height: 46,
                onTap: () async {
                  final v = await askText(context, tr('اسمك'), initial: a.name);
                  if (v == null || !context.mounted) return;
                  final e = await a.rename(v);
                  if (context.mounted) toast(context, e ?? tr('حُفظ'), bad: e != null);
                },
              ),
            ),
            // his book in numbers
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
                decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(26), border: Border.all(color: const Color(0x14000000))),
                child: Row(children: [
                  _stat(context, '${l.accounts.length}', tr('الحسابات')),
                  _stat(context, '${l.entries.length}', tr('القيود')),
                  _stat(context, money(t?.toMe ?? 0), tr('عندهم لي'), color: kGreen),
                  _stat(context, money(t?.iOwe ?? 0), tr('عندي لهم'), color: kRed),
                ]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(26, 2, 26, 6),
              child: Text(tr('المبالغ بـ{0}', [curName(l.defaultCur)]), style: TextStyle(color: muted, fontSize: 12)),
            ),
            GroupCard(title: tr('عضويتك'), children: [
              GroupTile(
                icon: CupertinoIcons.checkmark_seal_fill,
                color: kGoldDeep,
                title: p.subscribed ? (p.granted ? tr('عضوية مجانية من المطوّر') : (p.plan == Plus.yearly ? tr('عضو سنوي') : tr('عضو شهري'))) : (p.launch ? tr('عرض الإطلاق') : tr('الدفتر المجاني')),
                subtitle: p.subscribed
                    ? (until == null ? null : tr('يتجدد في {0}', [dateText(until)]))
                    : (p.launch ? tr('كل الميزات مفتوحة لك، وبقي {0} يومًا', [p.launchLeft]) : tr('العضوية اختيارية لمن يحتاج أكثر')),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PlusScreen())),
              ),
            ]),
            GroupCard(children: [
              if (Ledger.I.shop) const TrustedBadge(),
              GroupTile(
                icon: CupertinoIcons.building_2_fill,
                title: tr('أرصدتي عند المحلات'),
                subtitle: tr('ما وصلك من إقرارات ومطالبات وأنت زبون'),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MyShopsScreen())),
              ),
            ]),
            GroupCard(title: tr('دفترك في حسابك'), children: [
              GroupTile(
                icon: CupertinoIcons.checkmark_shield_fill,
                color: kGreen,
                title: tr('كل شيء محفوظ في حسابك'),
                subtitle: Cloud.I.last == 0
                    ? tr('الحسابات والقيود وصور الإيصالات تُحفظ وحدها، وترجع حين تدخل من أي جوال')
                    : tr('آخر حفظ {0} {1}', [dateText(DateTime.fromMillisecondsSinceEpoch(Cloud.I.last)), timeText(DateTime.fromMillisecondsSinceEpoch(Cloud.I.last))]),
              ),
            ]),
            const SizedBox(height: 16),
            // leaving: big; wiping and deleting: small, at the very end
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(58),
                  shape: const StadiumBorder(),
                  side: BorderSide(color: muted),
                  foregroundColor: toneOf(context),
                ),
                icon: const Icon(CupertinoIcons.square_arrow_right),
                label: Text(tr('تسجيل الخروج'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                onPressed: () async {
                  if (await confirm(context, tr('تسجيل الخروج'), tr('تبقى قيودك في جوالك، وتدخل بعدها بحسابك من جديد.'), yes: tr('خروج'), danger: true)) {
                    await a.signOut();
                    if (context.mounted) Navigator.of(context).maybePop();
                  }
                },
              ),
            ),
            const SizedBox(height: 18),
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: kRed),
              icon: const Icon(CupertinoIcons.trash, size: 16),
              label: Text(tr('مسح كل البيانات من هذا الجوال'), style: const TextStyle(fontSize: 13.5)),
              onPressed: () async {
                final ok = await confirm(context, tr('مسح كل البيانات'), tr('تُحذف كل الحسابات والقيود من هذا الجهاز. احفظ نسخة احتياطية قبل ذلك.'), yes: tr('امسح'), danger: true);
                if (!ok || !context.mounted) return;
                final sure = await confirm(context, tr('متأكد؟'), tr('لا يمكن التراجع عن هذا.'), yes: tr('نعم، امسح الكل'), danger: true);
                if (sure) {
                  l.wipe();
                  if (context.mounted) toast(context, tr('مُسح الدفتر'));
                }
              },
            ),
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: kRed),
              icon: const Icon(CupertinoIcons.delete, size: 16),
              label: Text(tr('احذف حسابي'), style: const TextStyle(fontSize: 13.5)),
              onPressed: () async {
                if (!await confirm(context, tr('حذف حسابي نهائيًا'),
                    tr('سيُحذف حسابك واسمك ورقمك {0} ودفترك المحفوظ في حسابك من خوادمنا نهائيًا، ولا يمكن استرجاعه. وتبقى قيود هذا الجوال فيه حتى تمسحها من الإعدادات.', [a.number]),
                    yes: tr('احذف نهائيًا'), danger: true)) {
                  return;
                }
                final e = await a.deleteForever();
                if (context.mounted && e != null && e.isNotEmpty) toast(context, e, bad: true);
                if (context.mounted && (e == null || e.isEmpty)) Navigator.of(context).maybePop();
              },
            ),
          ]);
        },
      ),
    );
  }

  Widget _stat(BuildContext c, String v, String label, {Color? color}) => Expanded(
        child: Column(children: [
          FittedBox(child: Text(v, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: color))),
          const SizedBox(height: 4),
          Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: mutedOf(c))),
        ]),
      );
}
