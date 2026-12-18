import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/tr.dart';
import '../data/ledger.dart';
import '../services/perks.dart';
import '../services/plus.dart';
import 'perks_ui.dart';
import 'kit.dart';

/// Before a new line: true when he may write it; otherwise the subscription page opens.
Future<bool> mayWrite(BuildContext c) async {
  final p = Plus.I;
  if (p.canWrite) {
    await _tellOnce(c);
    return true;
  }
  await Navigator.of(c).push(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => PlusScreen(reason: tr('بلغتَ حدّ الدفتر المجاني ({0} قيد). اشترك ليستمر التسجيل، وقيودك السابقة باقية لك.', [Plus.freeLines]))));
  return p.canWrite;
}

const kDevTelegram = 'https://t.me/alhsaar4';

/// The two things he is told once without asking: the launch offer is about to end, and the free
/// lines are nearly spent.
Future<void> _tellOnce(BuildContext c) async {
  final p = Plus.I;
  if (!Plus.sold || p.subscribed) return;
  final sp = await SharedPreferences.getInstance();
  String? title, body;
  if (p.launch && p.launchLeft <= 3 && sp.getBool('told_launch') != true) {
    await sp.setBool('told_launch', true);
    title = tr('عرض الإطلاق ينتهي قريبًا');
    body = tr('بقي من عرض الإطلاق {0} أيام. بعده يبقى الدفتر المجاني لك دائمًا، وفيه {1} قيد.', [p.launchLeft, Plus.freeLines]);
  } else if (p.nearEnd && sp.getInt('told_near') != Plus.freeLines) {
    await sp.setInt('told_near', Plus.freeLines);
    title = tr('بقي لك {0} قيدًا مجانيًا', [p.linesLeft]);
    body = tr('اقتربتَ من حدّ الدفتر المجاني. اشترك لتكتب بلا حدّ، أو راسل المطوّر إن كان عندك ظرف أو اعتراض.');
  }
  if (title == null || !c.mounted) return;
  await showDialog<void>(
    context: c,
    builder: (d) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      title: Text(title!, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
      content: Text(body!, style: const TextStyle(height: 1.7, fontWeight: FontWeight.w500)),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actions: [
        TextButton(
          onPressed: () {
            Navigator.pop(d);
            launchUrl(Uri.parse(kDevTelegram), mode: LaunchMode.externalApplication);
          },
          child: Text(tr('راسل المطوّر')),
        ),
        TextButton(
          onPressed: () {
            Navigator.pop(d);
            showPlus(c);
          },
          child: Text(tr('الخطط')),
        ),
        TextButton(onPressed: () => Navigator.pop(d), child: Text(tr('حسنًا'))),
      ],
    ),
  );
}

/// Before a new person: true when he may add one; otherwise the subscription page opens.
Future<bool> mayAddPerson(BuildContext c) async {
  final p = Plus.I;
  if (p.canAdd) return true;
  await showPlus(c);
  return p.canAdd;
}

/// How many open reminders the free book keeps.
const kFreeReminders = 5;

/// Before a new reminder: true when he may set it (a member has no limit).
Future<bool> mayRemind(BuildContext c) async {
  final open = Ledger.I.reminders.where((r) => !r.done).length;
  if (Plus.I.member || open < kFreeReminders) return true;
  toast(c, tr('للدفتر المجاني {0} تنبيهات، وللأعضاء بلا حدّ', [kFreeReminders]), bad: true);
  await showPlus(c);
  return Plus.I.member;
}

Future<void> showPlus(BuildContext c) => Navigator.of(c).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const PlusScreen()));

/// «عضوية دفتر الحسابات»: the membership page, in the manner of the big apps: what members get,
/// a word about it, support of any size, and the two plans fixed at the bottom.
class PlusScreen extends StatefulWidget {
  /// Why the page opened, when it opened by itself (the free messages are spent, say).
  final String? reason;
  const PlusScreen({super.key, this.reason});
  @override
  State<PlusScreen> createState() => _PlusScreenState();
}

class _PlusScreenState extends State<PlusScreen> {
  bool _wasSub = Plus.I.subscribed;
  String _plan = Plus.yearly;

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
        final gold = p.subscribed;
        final dark = isDark(context);
        // a member's page is gold all through; before, the usual page
        final bg = gold ? (dark ? const Color(0xFF000000) : const Color(0xFFF2F2F7)) : Theme.of(context).scaffoldBackgroundColor;
        return Scaffold(
          backgroundColor: bg,
          body: Stack(children: [
            if (gold)
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: dark ? const [Color(0xFF2C2C2E), Color(0xFF000000)] : const [Color(0xFFFFFFFF), Color(0xFFF2F2F7)],
                      stops: const [0, 0.42],
                    ),
                  ),
                ),
              ),
            SafeArea(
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
                    // why the page opened by itself
                    if (widget.reason != null && !p.subscribed)
                      Container(
                        margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(color: kRed.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(20), border: Border.all(color: kRed.withValues(alpha: 0.35))),
                        child: Row(children: [
                          const Icon(CupertinoIcons.exclamationmark_circle_fill, color: kRed),
                          const SizedBox(width: 10),
                          Expanded(child: Text(widget.reason!, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, height: 1.5, color: kRed))),
                        ]),
                      ),
                    Center(
                      child: Container(
                        padding: EdgeInsets.all(gold ? 4 : 0),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(30),
                          gradient: gold ? const LinearGradient(colors: [Color(0xFF48484A), Color(0xFF1C1C1E)]) : null,
                          boxShadow: [BoxShadow(color: kGold.withValues(alpha: gold ? 0.45 : 0.28), blurRadius: 30, offset: const Offset(0, 10))],
                        ),
                        child: ClipRRect(borderRadius: BorderRadius.circular(26), child: Image.asset('assets/images/icon.png', width: 88, height: 88)),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(tr('عضوية دفتر الحسابات'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w700)),
                    if (gold) ...[
                      const SizedBox(height: 8),
                      Center(child: _MemberBadge(label: p.granted ? tr('عضو') : (p.plan == Plus.yearly ? tr('عضو سنوي') : tr('عضو شهري')))),
                    ],
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 26),
                      child: Text(
                        gold
                            ? (p.paidUntil != null && !p.granted
                                ? tr('شكرًا لك. كل شيء في دفترك مفتوح، ويتجدّد اشتراكك في {0}.', [dateText(p.paidUntil!.subtract(const Duration(days: 3)))])
                                : tr('شكرًا لك. كل شيء في دفترك مفتوح بلا حدّ.'))
                            : p.launch
                                ? tr('عرض الإطلاق: كل الميزات مفتوحة لك مجانًا، وبقي منه {0} يومًا. وبعده يبقى الدفتر المجاني لك دائمًا.', [p.launchLeft])
                                : p.inFree
                                    ? tr('الدفتر المجاني لك دائمًا، والعضوية اختيارية لمن يحتاج أكثر.')
                                    : tr('بلغتَ حدّ الدفتر المجاني. اشترك لتكمل، وقيودك السابقة باقية لك تقرؤها وترسلها.'),
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 14.5, height: 1.7, color: gold ? null : muted, fontWeight: FontWeight.w500),
                      ),
                    ),
                    // from the month to the year
                    if (gold && !p.granted && p.plan != Plus.yearly && year != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surface,
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: kGold.withValues(alpha: 0.6)),
                          ),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Row(children: [
                              Icon(CupertinoIcons.calendar_badge_plus, color: toneOf(context)),
                              const SizedBox(width: 8),
                              Expanded(child: Text(tr('انتقل إلى السنوي ووفّر'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
                            ]),
                            const SizedBox(height: 6),
                            Text(tr('سنة كاملة بـ{0}، أقل من ثمن اثني عشر شهرًا، وتبقى ميزاتك كما هي.', [year.price]),
                                style: TextStyle(color: muted, height: 1.6, fontWeight: FontWeight.w500, fontSize: 13.5)),
                            const SizedBox(height: 10),
                            _PlanButton(label: p.busy ? tr('لحظة…') : tr('انتقل إلى السنوي'), onTap: p.busy ? null : p.toYearly),
                          ]),
                        ),
                      ),
                    if (!gold) const _Plans(),
                    const SizedBox(height: 10),
                    GroupCard(title: tr('ميزات العضوية'), children: [
                      _Feature(CupertinoIcons.infinite, tr('قيود وأشخاص بلا حدّ'), tr('اكتب ما شئت من القيود، وأضف كل من تتعامل معهم.')),
                      _Feature(CupertinoIcons.doc_richtext, tr('نماذج الكشوف'), tr('ثمانية نماذج جاهزة، وصمّم نماذجك بألوانك وكلماتك.'),
                          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StylesScreen()))),
                      _Feature(CupertinoIcons.building_2_fill, tr('شعار محلّك في الكشف'), tr('ارفع شعارك، فيُزال ما خلفه ويظهر في الكشف كأنه مطبوع فيه.'),
                          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BrandScreen()))),
                      if (Perks.iconsOffered)
                        _Feature(CupertinoIcons.app_badge, tr('أيقونة بلونك'), tr('ثمانية ألوان لأيقونة الدفتر على شاشة جوالك.'),
                            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const IconsScreen()))),
                      _Feature(CupertinoIcons.paperplane_fill, tr('الإرسال التلقائي'), tr('رسالة لزبونك عند كل قيد، وتذكير إذا تأخر، من جوالك بلا تكلفة.'),
                          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AutoSendScreen()))),
                      if (Plus.aiOn)
                        _Feature(CupertinoIcons.lightbulb_fill, tr('الذكاء الاصطناعي بلا حدّ'), tr('يفهم جملتك كما تقولها، ويجيبك عن دفترك. والمجاني {0} جملة في الشهر و{1} أسئلة في اليوم.', [Plus.aiSmartFree, Plus.aiChatFree])),
                      _Feature(CupertinoIcons.alarm_fill, tr('تنبيهات بلا حدّ'), tr('ضع لكل دين موعده، والمجاني {0} تنبيهات.', [kFreeReminders])),
                      _Feature(CupertinoIcons.heart_fill, tr('تدعم تطوير الدفتر'), tr('وبعضويتك يستمرّ العمل ويصلك كل جديد.')),
                    ]),
                    GroupCard(title: tr('حول'), children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          tr('عضوية دفتر الحسابات اشتراك اختياري. الدفتر مجاني حتى حدّ معيّن، ومن احتاج أكثر اشترك. ويُدار الاشتراك من متجر التطبيقات، ويتجدّد تلقائيًا حتى تلغيه من إعدادات حسابك في المتجر قبل نهاية المدة بيوم على الأقل.'),
                          style: const TextStyle(fontSize: 14.5, height: 1.8, fontWeight: FontWeight.w500),
                        ),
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
                    // the store on this phone pays for another ledger account
                    if (p.otherOwns || p.message == 'other')
                      GroupCard(children: [
                        GroupTile(
                          icon: CupertinoIcons.person_crop_circle_badge_exclam,
                          color: kRed,
                          title: tr('هذا الاشتراك لحساب آخر في الدفتر'),
                          subtitle: tr('ادخل بذلك الحساب لتستعمله'),
                        ),
                      ]),
                    // a subscription from before they were tied to an account
                    if (!p.subscribed && !p.otherOwns && p.unbound != null)
                      GroupCard(children: [
                        GroupTile(
                          icon: CupertinoIcons.checkmark_seal_fill,
                          color: kGoldDeep,
                          title: tr('في هذا الجوال اشتراك قائم'),
                          subtitle: tr('اجعله لهذا الحساب، فيبقى له وحده'),
                          onTap: () => p.claim(p.unbound!),
                        ),
                      ]),
                    if (p.message == 'err')
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(tr('لم يكتمل الاشتراك. أعد المحاولة.'), textAlign: TextAlign.center, style: const TextStyle(color: kRed, fontWeight: FontWeight.w600)),
                      ),
                    if (p.message == 'tip')
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(tr('جزاك الله خيرًا على دعمك'), textAlign: TextAlign.center, style: const TextStyle(color: kGreen, fontWeight: FontWeight.w700)),
                      ),
                    // one small grey line: restore, terms, privacy
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        if (p.subscribed && !p.granted && Plus.sold) ...[
                          _Small(tr('إدارة الاشتراك'), () => launchUrl(Uri.parse(Plus.manageUrl), mode: LaunchMode.externalApplication)),
                          _Dot(),
                        ],
                        _Small(tr('استرجاع'), p.busy ? null : p.restore),
                        _Dot(),
                        _Small(tr('الشروط'), () => launchUrl(Uri.parse(Plus.termsUrl), mode: LaunchMode.externalApplication)),
                        _Dot(),
                        _Small(tr('الخصوصية'), () => launchUrl(Uri.parse(Plus.privacyUrl), mode: LaunchMode.externalApplication)),
                      ]),
                    ),
                  ]),
                ),
                // at the bottom, in the manner of «منتقيات الشعر»: the two plans side by side, one button,
                // and support of any size under them
                Container(
                  padding: EdgeInsets.fromLTRB(16, 12, 16, 10 + MediaQuery.of(context).padding.bottom),
                  decoration: BoxDecoration(
                    color: bg,
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 16, offset: const Offset(0, -4))],
                  ),
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (!p.subscribed && ready) ...[
                      Row(children: [
                        if (month != null) _PlanCard(on: _plan == Plus.monthly, name: tr('شهري'), price: month.price, per: tr('في الشهر'), onTap: () => setState(() => _plan = Plus.monthly)),
                        if (month != null && year != null) const SizedBox(width: 10),
                        if (year != null) _PlanCard(on: _plan == Plus.yearly, name: tr('سنوي'), price: year.price, per: tr('في السنة: أوفر'), onTap: () => setState(() => _plan = Plus.yearly)),
                      ]),
                      const SizedBox(height: 10),
                      _PlanButton(
                        label: p.busy ? tr('لحظة…') : tr('اشترك'),
                        onTap: p.busy ? null : () => p.buy(p.products.containsKey(_plan) ? _plan : (month ?? year)!.id),
                      ),
                    ],
                    if (!p.subscribed && !ready)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(tr('الاشتراك غير متاح الآن. تحقّق من الإنترنت ثم أعد المحاولة.'), textAlign: TextAlign.center, style: TextStyle(color: muted)),
                      ),
                    if (tips.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Row(children: [
                        Icon(CupertinoIcons.heart_fill, size: 15, color: toneOf(context)),
                        const SizedBox(width: 6),
                        Text(tr('ادعم الدفتر'), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                        const SizedBox(width: 6),
                        Expanded(child: Text(tr('مرة واحدة، بلا اشتراك'), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: muted))),
                      ]),
                      const SizedBox(height: 8),
                      Row(children: [
                        for (var i = 0; i < tips.length; i++) ...[
                          if (i > 0) const SizedBox(width: 8),
                          Expanded(child: _TipChip(price: tips[i].price, onTap: p.busy ? null : () => p.tip(tips[i].id))),
                        ],
                      ]),
                    ],
                  ]),
                ),
              ]),
            ),
          ]),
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
    setState(() {});
  }
}

/// One feature of the membership: an icon in a soft square, a title, a line under it.
class _Feature extends StatelessWidget {
  final IconData icon;
  final String title, body;
  final VoidCallback? onTap;
  const _Feature(this.icon, this.title, this.body, {this.onTap});
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          IconSquare(icon, color: toneOf(context)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 3),
              Text(body, style: TextStyle(fontSize: 13.5, height: 1.6, color: mutedOf(context), fontWeight: FontWeight.w500)),
            ]),
          ),
          if (onTap != null) Padding(padding: const EdgeInsetsDirectional.only(start: 6, top: 8), child: Icon(uiRtl ? CupertinoIcons.chevron_left : CupertinoIcons.chevron_right, size: 16, color: mutedOf(context))),
        ]),
      ),
      );
}

/// The member's mark: a small gold seal with words.
class _MemberBadge extends StatelessWidget {
  final String label;
  const _MemberBadge({required this.label});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: const LinearGradient(colors: [Color(0xFF48484A), Color(0xFF1C1C1E)]),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(CupertinoIcons.checkmark_seal_fill, size: 15, color: Colors.white),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
        ]),
      );
}

class _Small extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  const _Small(this.label, this.onTap);
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Text(label, style: TextStyle(fontSize: 11.5, color: mutedOf(context), fontWeight: FontWeight.w500)),
        ),
      );
}

class _Dot extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Text('·', style: TextStyle(fontSize: 11.5, color: mutedOf(context)));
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
                gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF48484A), Color(0xFF1C1C1E)]),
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
                    Text(label, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
                    if (note != null) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.22), borderRadius: BorderRadius.circular(10)),
                        child: Text(note!, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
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

/// One plan: a card that is chosen by a tap, gold-edged when chosen.
class _PlanCard extends StatelessWidget {
  final bool on;
  final String name, price, per;
  final VoidCallback onTap;
  const _PlanCard({required this.on, required this.name, required this.price, required this.per, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final tone = toneOf(context);
    final muted = mutedOf(context);
    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: on ? kGold.withValues(alpha: 0.12) : Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: on ? tone : muted.withValues(alpha: 0.25), width: on ? 2 : 1),
          ),
          child: Row(children: [
            Icon(on ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.circle, size: 21, color: on ? tone : muted),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(price, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: on ? tone : null)),
                ),
                Text(per, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: muted, fontWeight: FontWeight.w500)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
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
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: toneOf(context).withValues(alpha: 0.6)),
              color: kGold.withValues(alpha: 0.08),
            ),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(price, style: TextStyle(fontWeight: FontWeight.w700, color: toneOf(context))),
              ),
            ),
          ),
        ),
      );
}

/// «عضوية دفتر الحسابات» first in the settings, the full width: green and gold to call him before he
/// subscribes, all gold after.
class PlusCard extends StatelessWidget {
  const PlusCard({super.key});
  @override
  Widget build(BuildContext context) {
    if (!Plus.sold) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: Plus.I,
      builder: (context, _) {
        final p = Plus.I;
        final gold = p.subscribed;
        final sub = gold
            ? (p.granted ? tr('أنت عضو، شكرًا لك') : (p.plan == Plus.yearly ? tr('عضو سنوي، شكرًا لك') : tr('عضو شهري، شكرًا لك')))
            : p.launch
                ? tr('عرض الإطلاق: كل الميزات مفتوحة لك {0} يومًا', [p.launchLeft])
                : (p.inFree ? tr('ميزات أكثر لمحلّك، وادعم الدفتر') : tr('بلغت حدّ الدفتر المجاني'));
        final ink = gold ? const Color(0xFFFFFFFF) : Colors.white;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
          child: Pulse(
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(26),
                onTap: () {
                  HapticFeedback.selectionClick();
                  showPlus(context);
                },
                child: Ink(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(26),
                    gradient: LinearGradient(
                      begin: AlignmentDirectional.topStart,
                      end: AlignmentDirectional.bottomEnd,
                      colors: gold ? const [Color(0xFF3A3A3C), Color(0xFF1C1C1E), Color(0xFF0A0A0A)] : const [Color(0xFF3A3A3C), Color(0xFF1C1C1E), Color(0xFF0A0A0A)],
                    ),
                    boxShadow: [BoxShadow(color: (gold ? kGold : const Color(0xFF000000)).withValues(alpha: 0.35), blurRadius: 18, offset: const Offset(0, 6))],
                  ),
                  child: Row(children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: gold ? Colors.white.withValues(alpha: 0.35) : kGold.withValues(alpha: 0.18),
                        border: Border.all(color: gold ? Colors.white.withValues(alpha: 0.7) : kGoldLight, width: 1.4),
                      ),
                      child: Icon(gold ? CupertinoIcons.checkmark_seal_fill : CupertinoIcons.heart_fill, color: gold ? const Color(0xFFFFFFFF) : kGoldLight, size: 26),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(tr('عضوية دفتر الحسابات'), style: TextStyle(fontSize: 17.5, fontWeight: FontWeight.w700, color: gold ? ink : kGoldLight)),
                        const SizedBox(height: 3),
                        Text(sub, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: ink.withValues(alpha: 0.85))),
                      ]),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(color: gold ? Colors.white.withValues(alpha: 0.4) : kGold, borderRadius: BorderRadius.circular(16)),
                      child: Text(gold ? tr('ميزاتك') : tr('اشترك'), style: TextStyle(color: gold ? ink : Colors.black, fontWeight: FontWeight.w700, fontSize: 13)),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}


/// The free book and the membership side by side, so he sees what each gives before he chooses.
class _Plans extends StatelessWidget {
  const _Plans();
  @override
  Widget build(BuildContext context) {
    final p = Plus.I;
    final muted = mutedOf(context);
    final m = p.monthsLeft;
    Widget col(String name, String tag, List<(String, bool)> rows, {required bool plus}) => Expanded(
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              color: plus ? null : Theme.of(context).colorScheme.surface,
              gradient: plus ? const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF2C2C2E), Color(0xFF0A0A0A)]) : null,
              border: Border.all(color: plus ? kGold : muted.withValues(alpha: 0.25), width: plus ? 1.6 : 1),
              boxShadow: plus ? [BoxShadow(color: kGold.withValues(alpha: 0.25), blurRadius: 18, offset: const Offset(0, 6))] : null,
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: plus ? kGoldLight : null)),
              const SizedBox(height: 2),
              Text(tag, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: plus ? Colors.white70 : muted)),
              const SizedBox(height: 10),
              for (final r in rows)
                Padding(
                  padding: const EdgeInsets.only(bottom: 7),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(r.$2 ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.minus_circle,
                          size: 16, color: r.$2 ? (plus ? kGoldLight : toneOf(context)) : muted.withValues(alpha: 0.6)),
                    ),
                    const SizedBox(width: 6),
                    Expanded(child: Text(r.$1, style: TextStyle(fontSize: 12.5, height: 1.45, fontWeight: FontWeight.w500, color: plus ? Colors.white : (r.$2 ? null : muted)))),
                  ]),
                ),
            ]),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            col(tr('المجاني'), tr('لك دائمًا'), [
              (tr('{0} قيد', [Plus.freeLines]), true),
              (tr('الكشف وPDF وواتساب'), true),
              (tr('رابط الإقرار للزبون'), true),
              (tr('{0} رسالة تلقائية', [Plus.freeAuto]), true),
              (tr('{0} تنبيهات', [kFreeReminders]), true),
              (tr('نماذج الكشوف وشعار المحل'), false),
            ], plus: false),
            const SizedBox(width: 10),
            col(tr('بلس'), tr('لمن يحتاج أكثر'), [
              (tr('قيود وأشخاص بلا حدّ'), true),
              (tr('الكشف وPDF وواتساب'), true),
              (tr('رابط الإقرار للزبون'), true),
              (tr('إرسال تلقائي بلا حدّ'), true),
              (tr('تنبيهات بلا حدّ'), true),
              (tr('نماذج الكشوف وشعار المحل'), true),
            ], plus: true),
          ]),
        ),
        const SizedBox(height: 10),
        Text(
          tr('{0} قيد مجانًا، قد تكفي التاجر العادي من نصف سنة إلى سنة، وتكفي الشخص العادي فترة أطول.', [Plus.freeLines]),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, height: 1.6, color: muted, fontWeight: FontWeight.w500),
        ),
        if (m != null) ...[
          const SizedBox(height: 4),
          Text(tr('بمعدّل استخدامك تكفيك قيودك نحو {0} شهرًا.', [m]), textAlign: TextAlign.center, style: TextStyle(fontSize: 13, height: 1.6, color: toneOf(context), fontWeight: FontWeight.w700)),
        ],
      ]),
    );
  }
}
