import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/tr.dart';
import '../services/plus.dart';
import 'kit.dart';

/// Before a new line: true when he may write it; otherwise the subscription page opens.
Future<bool> mayWrite(BuildContext c) async {
  final p = Plus.I;
  if (p.canWrite) return true;
  await showPlus(c);
  return p.canWrite;
}

/// Before a new person: true when he may add one; otherwise the subscription page opens.
Future<bool> mayAddPerson(BuildContext c) async {
  final p = Plus.I;
  if (p.canAdd) return true;
  await showPlus(c);
  return p.canAdd;
}

Future<void> showPlus(BuildContext c) => Navigator.of(c).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const PlusScreen()));

/// «عضوية دفتر الحسابات»: the membership page, in the manner of the big apps: what members get,
/// a word about it, support of any size, and the two plans fixed at the bottom.
class PlusScreen extends StatefulWidget {
  const PlusScreen({super.key});
  @override
  State<PlusScreen> createState() => _PlusScreenState();
}

class _PlusScreenState extends State<PlusScreen> {
  bool _wasSub = Plus.I.subscribed;

  @override
  Widget build(BuildContext context) {
    final muted = mutedOf(context);
    return ListenableBuilder(
      listenable: Plus.I,
      builder: (context, _) {
        final p = Plus.I;
        if (p.subscribed && !_wasSub) WidgetsBinding.instance.addPostFrameCallback((_) => _thanks());
        final month = p.products[Plus.monthly];
        final year = p.products[Plus.yearly];
        final tips = [for (final id in Plus.tips) if (p.products[id] != null) p.products[id]!];
        final ready = p.storeReady && (month != null || year != null);
        return Scaffold(
          body: SafeArea(
            bottom: false,
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
                child: Row(children: [
                  GlassCircle(CupertinoIcons.xmark, onTap: () => Navigator.pop(context)),
                  const Spacer(),
                ]),
              ),
              Expanded(
                child: ListView(padding: const EdgeInsets.fromLTRB(0, 4, 0, 20), children: [
                  Center(
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(26),
                        boxShadow: [BoxShadow(color: kGold.withValues(alpha: 0.28), blurRadius: 30, offset: const Offset(0, 10))],
                      ),
                      child: ClipRRect(borderRadius: BorderRadius.circular(26), child: Image.asset('assets/images/icon.png', width: 88, height: 88)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(tr('عضوية دفتر الحسابات'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 26),
                    child: Text(
                      p.subscribed
                          ? tr('أنت عضو، شكرًا لك. كل شيء في دفترك مفتوح بلا حدّ.')
                          : p.inFree
                              ? tr('دفترك مجاني حتى {0} شخصًا و{1} قيدًا. بقي لك {2} قيدًا. اشترك متى شئت لتكتب بلا حدّ.', [Plus.freePeople, Plus.freeLines, p.linesLeft])
                              : tr('انتهى الدفتر المجاني ({0} شخصًا و{1} قيدًا). اشترك لتكمل، وقيودك السابقة باقية لك تقرؤها وترسلها.', [Plus.freePeople, Plus.freeLines]),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14.5, height: 1.7, color: muted, fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(height: 10),
                  GroupCard(title: tr('ميزات العضوية'), children: [
                    _Feature(CupertinoIcons.infinite, tr('قيود بلا حدّ'), tr('اكتب ما شئت من القيود، بلا عدّ ولا انتظار.')),
                    _Feature(CupertinoIcons.person_3_fill, tr('أشخاص بلا حدّ'), tr('أضف كل من تتعامل معهم، زبائن ومورّدين وأهلًا.')),
                    _Feature(CupertinoIcons.person_2_fill, tr('الحساب المشترك والمراسلات'), tr('حين تُضاف: يرى صاحبك حسابكما ويؤكّد القيود.')),
                    _Feature(CupertinoIcons.waveform, tr('التعرّف القوي على صوتك'), tr('اكتب قيودك بصوتك، ولو بلهجتك، وبلا إنترنت.')),
                    _Feature(CupertinoIcons.doc_richtext, tr('كشوف وتقارير بلا حدّ'), tr('PDF وإكسل لكل حساب ولكل مجموعة وللدفتر كله.')),
                    _Feature(CupertinoIcons.heart_fill, tr('تدعم تطوير الدفتر'), tr('وبعضويتك يستمرّ العمل ويصلك كل جديد.')),
                  ]),
                  GroupCard(title: tr('حول'), children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        tr('عضوية دفتر الحسابات اشتراك اختياري. الدفتر مجاني حتى حدّ معيّن، ومن احتاج أكثر اشترك. ويُدار الاشتراك من متجر التطبيقات، ويتجدّد تلقائيًا حتى تلغيه من إعدادات حسابك في المتجر قبل نهاية المدة بيوم على الأقل.'),
                        style: const TextStyle(fontSize: 14.5, height: 1.8, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ]),
                  if (tips.isNotEmpty)
                    GroupCard(title: tr('ادعم الدفتر'), children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Text(tr('دعم مرة واحدة بالمبلغ الذي تختاره، بلا اشتراك.'), style: TextStyle(fontSize: 13.5, color: muted, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 10),
                          Wrap(spacing: 8, runSpacing: 8, children: [
                            for (final t in tips) _TipChip(price: t.price, onTap: p.busy ? null : () => p.tip(t.id)),
                          ]),
                        ]),
                      ),
                    ]),
                  if (!p.subscribed && !p.inFree)
                    GroupCard(children: [
                      GroupTile(
                        icon: CupertinoIcons.chat_bubble_text_fill,
                        color: kGoldDeep,
                        title: tr('اطلب مراجعة'),
                        subtitle: p.asked ? tr('وصلنا طلبك، وسنراجعه قريبًا إن شاء الله') : tr('اكتب لنا ظرفك، وقد نفتح لك المجاني من عندنا'),
                        onTap: p.asked ? null : () => _ask(context),
                      ),
                    ]),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    TextButton(onPressed: p.busy ? null : p.restore, child: Text(tr('استرجاع اشتراك سابق'))),
                    Text('·', style: TextStyle(color: muted)),
                    TextButton(onPressed: () => launchUrl(Uri.parse(Plus.termsUrl), mode: LaunchMode.externalApplication), child: Text(tr('شروط الاستخدام'))),
                    Text('·', style: TextStyle(color: muted)),
                    TextButton(onPressed: () => launchUrl(Uri.parse(Plus.privacyUrl), mode: LaunchMode.externalApplication), child: Text(tr('سياسة الخصوصية'))),
                  ]),
                  if (p.message == 'err')
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(tr('لم يكتمل الاشتراك. أعد المحاولة.'), textAlign: TextAlign.center, style: const TextStyle(color: kRed, fontWeight: FontWeight.w700)),
                    ),
                  if (p.message == 'tip')
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(tr('جزاك الله خيرًا على دعمك'), textAlign: TextAlign.center, style: const TextStyle(color: kGreen, fontWeight: FontWeight.w800)),
                    ),
                ]),
              ),
              // the two plans, always in reach
              if (!p.subscribed)
                Container(
                  padding: EdgeInsets.fromLTRB(18, 12, 18, 12 + MediaQuery.of(context).padding.bottom),
                  decoration: BoxDecoration(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 16, offset: const Offset(0, -4))],
                  ),
                  child: ready
                      ? Column(mainAxisSize: MainAxisSize.min, children: [
                          if (month != null)
                            _PlanButton(label: tr('{0} شهريًا', [month.price]), onTap: p.busy ? null : () => p.buy(Plus.monthly)),
                          if (month != null && year != null) const SizedBox(height: 10),
                          if (year != null)
                            _PlanButton(label: tr('{0} سنويًا', [year.price]), note: tr('أوفر'), onTap: p.busy ? null : () => p.buy(Plus.yearly)),
                        ])
                      : Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(tr('الاشتراك غير متاح الآن. تحقّق من الإنترنت ثم أعد المحاولة.'), textAlign: TextAlign.center, style: TextStyle(color: muted)),
                        ),
                ),
            ]),
          ),
        );
      },
    );
  }

  Future<void> _ask(BuildContext context) async {
    final v = await askText(context, tr('اطلب مراجعة'), hint: tr('اكتب لنا لماذا تحتاج المزيد مجانًا'));
    if (v == null || v.trim().isEmpty || !context.mounted) return;
    final ok = await Plus.I.askReview(v.trim());
    if (context.mounted) toast(context, ok ? tr('وصلنا طلبك، وسنراجعه قريبًا إن شاء الله') : tr('تعذّر الإرسال. تحقّق من الإنترنت.'), bad: !ok);
  }

  bool _thanked = false;
  void _thanks() {
    if (_thanked || !mounted) return;
    _thanked = true;
    _wasSub = true;
    HapticFeedback.mediumImpact();
    toast(context, tr('شكرًا لك، تمّ الاشتراك'));
    Navigator.pop(context);
  }
}

/// One feature of the membership: an icon in a soft square, a title, a line under it.
class _Feature extends StatelessWidget {
  final IconData icon;
  final String title, body;
  const _Feature(this.icon, this.title, this.body);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          IconSquare(icon, color: toneOf(context)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 3),
              Text(body, style: TextStyle(fontSize: 13.5, height: 1.6, color: mutedOf(context), fontWeight: FontWeight.w600)),
            ]),
          ),
        ]),
      );
}

/// A plan's button at the bottom: gold, full width.
class _PlanButton extends StatelessWidget {
  final String label;
  final String? note;
  final VoidCallback? onTap;
  const _PlanButton({required this.label, this.note, this.onTap});
  @override
  Widget build(BuildContext context) => Opacity(
        opacity: onTap == null ? 0.55 : 1,
        child: Pulse(
          child: Material(
            color: Colors.transparent,
            child: Ink(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFD8B55E), kGoldDeep]),
                boxShadow: [BoxShadow(color: kGold.withValues(alpha: 0.3), blurRadius: 14, offset: const Offset(0, 5))],
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(28),
                onTap: onTap == null
                    ? null
                    : () {
                        HapticFeedback.mediumImpact();
                        onTap!();
                      },
                child: SizedBox(
                  height: 56,
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text(label, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                    if (note != null) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.22), borderRadius: BorderRadius.circular(10)),
                        child: Text(note!, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                      ),
                    ],
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
}

/// One amount of support.
class _TipChip extends StatelessWidget {
  final String price;
  final VoidCallback? onTap;
  const _TipChip({required this.price, this.onTap});
  @override
  Widget build(BuildContext context) => Pulse(
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: toneOf(context).withValues(alpha: 0.6)),
              color: kGold.withValues(alpha: 0.08),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(CupertinoIcons.heart_fill, size: 15, color: toneOf(context)),
              const SizedBox(width: 6),
              Text(price, style: TextStyle(fontWeight: FontWeight.w800, color: toneOf(context))),
            ]),
          ),
        ),
      );
}

/// «عضوية دفتر الحسابات» at the top of the settings, as one row with a heart.
class PlusCard extends StatelessWidget {
  const PlusCard({super.key});
  @override
  Widget build(BuildContext context) {
    if (!Plus.sold) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: Plus.I,
      builder: (context, _) {
        final p = Plus.I;
        final sub = p.subscribed
            ? tr('أنت عضو، شكرًا لك')
            : (p.inFree ? tr('مجاني: {0} من {1} قيدًا، و{2} من {3} شخصًا', [p.written, Plus.freeLines, p.people, Plus.freePeople]) : tr('بلغت حدّ الدفتر المجاني'));
        return GroupCard(children: [
          GroupTile(icon: CupertinoIcons.heart_fill, color: kGoldDeep, title: tr('عضوية دفتر الحسابات'), subtitle: sub, onTap: () => showPlus(context)),
        ]);
      },
    );
  }
}
