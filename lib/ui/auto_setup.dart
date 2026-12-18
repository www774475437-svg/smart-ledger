import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/dial_codes.dart';
import '../data/ledger.dart';
import '../l10n/tr.dart';
import '../services/plus.dart';
import '../services/sender.dart';
import 'kit.dart';
import 'perks_ui.dart';

/// The iPhone's sending by itself, set up once in steps that cannot be skipped: what it is, the
/// shortcut added, his own number, then a try. The step he reached is kept on this phone, so
/// leaving and coming back carries on from it.
class AutoSetupSteps extends StatefulWidget {
  const AutoSetupSteps({super.key});
  @override
  State<AutoSetupSteps> createState() => _AutoSetupStepsState();
}

const _kStep = 'sd_step', _kTried = 'sd_tried';
const _deep = Color(0xFF2C2C2E), _deeper = Color(0xFF0A0A0A), _goldSoft = Color(0xFFE5E5EA);

/// Forget the steps (on another phone, or after the shortcut was deleted): they start again.
Future<void> resetAutoSetup() async {
  final p = await SharedPreferences.getInstance();
  await p.remove(_kStep);
  await p.remove(_kTried);
  Sender.I.shortcutReady = false;
  await Sender.I.save();
}

class _AutoSetupStepsState extends State<AutoSetupSteps> with WidgetsBindingObserver {
  int _step = 0; // 0 what it is, 1 the shortcut, 2 his number, 3 the try
  bool _wentToAdd = false, _tried = false;
  late String _cc = _startCountry();
  final _num = TextEditingController();

  static String _startCountry() {
    final c = (PlatformDispatcher.instance.locale.countryCode ?? '').toUpperCase();
    return kDial.any((d) => d.$1 == c) ? c : 'YE';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SharedPreferences.getInstance().then((p) {
      if (!mounted) return;
      setState(() {
        _step = (p.getInt(_kStep) ?? 0).clamp(0, 3);
        _tried = p.getBool(_kTried) ?? false;
      });
      final t = Sender.I.testPhone;
      if (t.isNotEmpty) _fillFrom(t);
    });
  }

  void _fillFrom(String full) {
    final digits = full.replaceAll(RegExp(r'[^0-9]'), '');
    final hit = [...kDial]..sort((a, b) => b.$2.length.compareTo(a.$2.length));
    for (final d in hit) {
      if (digits.startsWith(d.$2)) {
        setState(() {
          _cc = d.$1 == 'US' && _cc == 'CA' ? 'CA' : d.$1;
          _num.text = digits.substring(d.$2.length);
        });
        return;
      }
    }
    _num.text = full;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _num.dispose();
    super.dispose();
  }

  /// Back from «الاختصارات» after pressing «أضف الاختصار»: on to his number by itself.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed && _wentToAdd && _step == 1) {
      _wentToAdd = false;
      _go(2);
    }
  }

  Future<void> _go(int n) async {
    HapticFeedback.selectionClick();
    setState(() => _step = n);
    (await SharedPreferences.getInstance()).setInt(_kStep, n);
  }

  String get _dial => kDial.firstWhere((d) => d.$1 == _cc).$2;

  /// What he wrote, as a full number: «+…» or «00…» is taken as it is; else the country's code
  /// goes before it, without the first 0.
  String? get _full {
    final raw = _num.text.trim();
    if (raw.isEmpty) return null;
    final plus = raw.startsWith('+') || raw.startsWith('00');
    var d = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (raw.startsWith('00')) d = d.substring(2);
    if (!plus) {
      d = d.replaceFirst(RegExp(r'^0+'), '');
      if (d.startsWith(_dial) && d.length > _dial.length + 6) d = d.substring(_dial.length);
      d = '$_dial$d';
    }
    return d.length < 8 || d.length > 15 ? null : '+$d';
  }

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.only(bottom: 40), children: [
      _Progress(step: _step),
      AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        switchInCurve: Curves.easeOutCubic,
        transitionBuilder: (c, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, 0.04), end: Offset.zero).animate(a), child: c)),
        child: KeyedSubtree(key: ValueKey(_step), child: [_intro, _shortcut, _phone, _try][_step](context)),
      ),
    ]);
  }

  // ── 1. what it is
  Widget _intro(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Hero(
          icon: Icons.send_and_archive_rounded,
          title: tr('رسالة لزبونك وحدها'),
          body: tr('عند كل قيد جديد، أو تذكيرًا إذا تأخر، من جوالك نفسه فلا تدفع شيئًا. تختار لكل زبون من صفحته: رقمه، وواتساب أو رسالة نصية، ومتى يُرسل.'),
          foot: Plus.I.member ? null : (Plus.I.autoLeft == 0 ? tr('انتهت رسائلك التلقائية المجانية، اشترك ليستمر الإرسال') : tr('بقي لك {0} رسالة تلقائية مجانية من {1}', [Plus.I.autoLeft, Plus.freeAuto])),
        ),
        _Note(tr('بالاختصار تُرسل الرسائل النصية وحدها بلا ضغطة. أما واتساب فيفتح الرسالة جاهزة وتضغط «إرسال»، لأن واتساب لا يسمح لتطبيق أن يرسل عنك.')),
        GroupCard(children: [
          GuideVideo(asset: 'assets/videos/auto_send.mp4', title: tr('شاهد كيف يعمل'), subtitle: tr('تسجيل حقيقي: رقم الزبون، ثم القيد، ثم تصله الرسالة وحدها')),
        ]),
        _Next(label: tr('التالي'), onTap: () async {
          if (!await needAuto(context)) return;
          _go(1);
        }),
      ]);

  // ── 2. the shortcut: nothing goes on until it is added
  Widget _shortcut(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Hero(
          icon: CupertinoIcons.plus_app_fill,
          title: tr('أضف الاختصار'),
          body: tr('اضغط الزر في الأسفل، ثم «إضافة اختصار» في الصفحة التي تفتح، ثم ارجع إلى الدفتر فتنتقل إلى الخطوة التالية وحدها.'),
        ),
        _Warn(tr('أضفه مرة واحدة فقط. إن وجدت في «الاختصارات» اختصارين باسم «{0}» فاحذف واحدًا، لأن الإرسال لا يعمل مع اختصارين.', [Sender.shortcutName])),
        if (Plus.shortcutUrl.isEmpty)
          _Note(tr('رابط الاختصار لم يُجهَّز بعد. راسل المطوّر.'))
        else
          _Next(
            label: tr('أضف الاختصار'),
            icon: CupertinoIcons.plus_app_fill,
            onTap: () async {
              if (!await needAuto(context)) return;
              _wentToAdd = true;
              final ok = await launchUrl(Uri.parse(Plus.shortcutUrl), mode: LaunchMode.externalApplication);
              if (!ok) {
                _wentToAdd = false;
                if (context.mounted) toast(context, tr('تعذّر فتح الاختصارات'), bad: true);
              }
            },
          ),
        // for one who has it already (he put the book again on the same phone): no second shortcut
        Center(
          child: TextButton(
            onPressed: () => _go(2),
            child: Text(tr('الاختصار عندي من قبل على هذا الجوال'), style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w600, fontSize: 13, decoration: TextDecoration.underline)),
          ),
        ),
        _Back(onTap: () => _go(0)),
      ]);

  // ── 3. his own number, to try on: it must be written
  Widget _phone(BuildContext context) {
    final muted = mutedOf(context);
    final dark = isDark(context);
    final top = [...kDial.take(12)];
    if (!top.any((d) => d.$1 == _cc)) top.insert(0, kDial.firstWhere((d) => d.$1 == _cc));
    final ar = Ledger.I.lang == 'ar' || Ledger.I.lang == 'ur';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Hero(icon: CupertinoIcons.phone_fill, title: tr('رقمك للتجربة'), body: tr('اكتب رقم جوالك هذا، لتصلك عليه رسالة التجربة. اختر بلدك، أو اكتب الرقم كاملًا بـ + في أوله.')),
      // the countries, sliding sideways, clear like the other buttons
      SizedBox(
        height: 50,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          children: [
            for (final d in top)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: _Glass(
                  on: d.$1 == _cc,
                  onTap: () => setState(() => _cc = d.$1),
                  child: Text('${flagOf(d.$1)}  ${ar ? d.$3 : d.$4}  +${d.$2}', textDirection: TextDirection.ltr, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: _Glass(
                onTap: () async {
                  final c = await _pickCountry(context);
                  if (c != null) setState(() => _cc = c);
                },
                child: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.search_rounded, size: 18), const SizedBox(width: 4), Text(tr('كل الدول'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))]),
              ),
            ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Container(
            decoration: BoxDecoration(
              color: dark ? Colors.white.withValues(alpha: 0.06) : Colors.white,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: kGold.withValues(alpha: 0.45), width: 1.4),
            ),
            child: Row(children: [
              InkWell(
                borderRadius: const BorderRadius.horizontal(left: Radius.circular(22)),
                onTap: () async {
                  final c = await _pickCountry(context);
                  if (c != null) setState(() => _cc = c);
                },
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
                  child: Text('${flagOf(_cc)} +$_dial', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                ),
              ),
              Container(width: 1, height: 30, color: kGold.withValues(alpha: 0.35)),
              Expanded(
                child: TextField(
                  controller: _num,
                  keyboardType: TextInputType.phone,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: 0.5),
                  decoration: const InputDecoration(border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false, hintText: '777 123 456', contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 16)),
                ),
              ),
            ]),
          ),
        ),
      ),
      if (_full != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 4, 22, 0),
          child: Text(tr('يُرسل إلى: {0}', [_full!]), textDirection: TextDirection.rtl, style: TextStyle(color: muted, fontWeight: FontWeight.w600, fontSize: 13)),
        ),
      _Next(
        label: tr('التالي'),
        enabled: _full != null,
        onTap: () async {
          final f = _full;
          if (f == null) {
            toast(context, tr('اكتب رقمك كاملًا'), bad: true);
            return;
          }
          FocusScope.of(context).unfocus();
          await Sender.I.keepTestPhone(f);
          await Sender.I.save();
          _go(3);
        },
      ),
      _Back(onTap: () => _go(1)),
    ]);
  }

  Future<String?> _pickCountry(BuildContext context) => showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => const _CountrySheet(),
      );

  // ── 4. the try: «وصلتني الرسالة» shows only after it
  Widget _try(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Hero(
          icon: CupertinoIcons.paperplane_fill,
          title: tr('جرّب الإرسال'),
          body: tr('اضغط «جرّب» فتصلك رسالة تجربة على {0}. سيسألك الآيفون أول مرة: «السماح لـ دفتر الحسابات بإرسال…»، فاختر «السماح دومًا».', [Sender.I.testPhone]),
        ),
        _Next(
          label: _tried ? tr('جرّب مرة أخرى') : tr('جرّب'),
          icon: CupertinoIcons.paperplane,
          soft: _tried,
          onTap: () async {
            if (!await needAuto(context) || !context.mounted) return;
            final ok = await Sender.I.viaShortcut([(Sender.I.testPhone, tr('تجربة من دفتر الحسابات: وصلت الرسالة.'))]);
            if (!ok) {
              if (context.mounted) toast(context, tr('تعذّر فتح الاختصارات'), bad: true);
              return;
            }
            setState(() => _tried = true);
            (await SharedPreferences.getInstance()).setBool(_kTried, true);
          },
        ),
        if (_tried) ...[
          _Note(tr('إن وصلتك الرسالة فاضغط «وصلتني الرسالة». وإن لم تصلك فاضغط «لم تصلني».')),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Row(children: [
              Expanded(flex: 3, child: SoftButton(label: tr('وصلتني الرسالة'), icon: CupertinoIcons.checkmark_seal_fill, color: kGreen, height: 54, onTap: _done)),
              const SizedBox(width: 10),
              Expanded(flex: 2, child: SoftButton(label: tr('لم تصلني'), soft: true, height: 54, onTap: () => _notGot(context))),
            ]),
          ),
        ],
        _Back(onTap: () => _go(2)),
      ]);

  Future<void> _done() async {
    HapticFeedback.mediumImpact();
    final p = await SharedPreferences.getInstance();
    await p.setInt(_kStep, 4);
    Sender.I.shortcutReady = true;
    await Sender.I.save();
    if (mounted) toast(context, tr('الإرسال التلقائي يعمل الآن'));
  }

  Future<void> _notGot(BuildContext context) async {
    final v = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (bc) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('لم تصلك الرسالة؟'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            for (final t in [
              tr('تأكّد أنك اخترت «السماح دومًا» حين سألك الآيفون.'),
              tr('افتح «الاختصارات» وتأكّد أن فيها اختصار «{0}» مرة واحدة فقط.', [Sender.shortcutName]),
              tr('تأكّد من رقمك ورمز بلدك.'),
            ])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Padding(padding: EdgeInsets.only(top: 7), child: Icon(Icons.circle, size: 7, color: kGold)),
                  const SizedBox(width: 10),
                  Expanded(child: Text(t, style: const TextStyle(height: 1.6, fontWeight: FontWeight.w500))),
                ]),
              ),
            const SizedBox(height: 14),
            SoftButton(label: tr('غيّر رقمي'), icon: CupertinoIcons.phone, soft: true, height: 50, onTap: () => Navigator.pop(bc, 'phone')),
            const SizedBox(height: 10),
            SoftButton(label: tr('ارجع إلى إضافة الاختصار'), icon: CupertinoIcons.plus_app, soft: true, height: 50, onTap: () => Navigator.pop(bc, 'add')),
          ]),
        ),
      ),
    );
    if (v == 'phone') _go(2);
    if (v == 'add') _go(1);
  }
}

/// Four dots at the top: where he is among the steps.
class _Progress extends StatelessWidget {
  final int step;
  const _Progress({required this.step});
  @override
  Widget build(BuildContext context) {
    final names = [tr('الشرح'), tr('الاختصار'), tr('رقمك'), tr('التجربة')];
    final muted = mutedOf(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
      child: Row(children: [
        for (var i = 0; i < 4; i++) ...[
          Expanded(
            child: Column(children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: i <= step ? const LinearGradient(colors: [Color(0xFF48484A), Color(0xFF1C1C1E)]) : null,
                  color: i <= step ? null : muted.withValues(alpha: 0.14),
                  boxShadow: i == step ? [BoxShadow(color: kGold.withValues(alpha: 0.45), blurRadius: 12)] : null,
                ),
                child: i < step
                    ? const Icon(Icons.check_rounded, color: Colors.white, size: 19)
                    : Text('${i + 1}', style: TextStyle(color: i == step ? Colors.white : muted, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(height: 5),
              Text(names[i], style: TextStyle(fontSize: 11.5, fontWeight: i == step ? FontWeight.w700 : FontWeight.w500, color: i == step ? toneOf(context) : muted)),
            ]),
          ),
          if (i < 3)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: Container(height: 2.5, decoration: BoxDecoration(borderRadius: BorderRadius.circular(2), color: i < step ? kGold : muted.withValues(alpha: 0.18))),
              ),
            ),
        ],
      ]),
    );
  }
}

class _Hero extends StatelessWidget {
  final IconData icon;
  final String title, body;
  final String? foot;
  const _Hero({required this.icon, required this.title, required this.body, this.foot});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [_deep, _deeper]),
          boxShadow: const [BoxShadow(color: Color(0x26000000), blurRadius: 20, offset: Offset(0, 8))],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(width: 48, height: 48, decoration: BoxDecoration(color: kGold.withValues(alpha: 0.18), shape: BoxShape.circle), child: Icon(icon, color: _goldSoft)),
            const SizedBox(width: 12),
            Expanded(child: Text(title, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700))),
          ]),
          const SizedBox(height: 12),
          Text(body, style: const TextStyle(color: Color(0xFFD1D1D6), height: 1.75, fontSize: 14, fontWeight: FontWeight.w500)),
          if (foot != null) ...[
            const SizedBox(height: 10),
            Text(foot!, style: const TextStyle(color: _goldSoft, fontWeight: FontWeight.w700, fontSize: 13)),
          ],
        ]),
      );
}

class _Note extends StatelessWidget {
  final String text;
  const _Note(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(22, 6, 22, 6),
        child: Text(text, style: TextStyle(color: mutedOf(context), height: 1.7, fontWeight: FontWeight.w500, fontSize: 13.5)),
      );
}

class _Warn extends StatelessWidget {
  final String text;
  const _Warn(this.text);
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(16, 2, 16, 6),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(color: kRed.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(18), border: Border.all(color: kRed.withValues(alpha: 0.25))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(CupertinoIcons.exclamationmark_triangle_fill, color: kRed, size: 18),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(color: kRed, height: 1.6, fontWeight: FontWeight.w600, fontSize: 13))),
        ]),
      );
}

class _Next extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback onTap;
  final bool enabled, soft;
  const _Next({required this.label, required this.onTap, this.icon, this.enabled = true, this.soft = false});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: enabled ? 1 : 0.45,
          child: SoftButton(label: label, icon: icon ?? (uiRtl ? CupertinoIcons.arrow_left : CupertinoIcons.arrow_right), soft: soft, height: 56, onTap: enabled ? onTap : null),
        ),
      );
}

class _Back extends StatelessWidget {
  final VoidCallback onTap;
  const _Back({required this.onTap});
  @override
  Widget build(BuildContext context) => Center(
        child: TextButton.icon(
          onPressed: onTap,
          icon: Icon(uiRtl ? CupertinoIcons.chevron_right : CupertinoIcons.chevron_left, size: 15, color: mutedOf(context)),
          label: Text(tr('رجوع'), style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w600)),
        ),
      );
}

/// A clear rounded button, lit when chosen.
class _Glass extends StatelessWidget {
  final Widget child;
  final bool on;
  final VoidCallback onTap;
  const _Glass({required this.child, required this.onTap, this.on = false});
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            color: on ? kGold.withValues(alpha: dark ? 0.28 : 0.2) : (dark ? Colors.white.withValues(alpha: 0.06) : Colors.white.withValues(alpha: 0.75)),
            border: Border.all(color: on ? kGold : (dark ? Colors.white24 : Colors.black12), width: on ? 1.6 : 1),
          ),
          child: DefaultTextStyle.merge(style: TextStyle(color: inkOf(context)), child: child),
        ),
      ),
    );
  }
}

class _CountrySheet extends StatefulWidget {
  const _CountrySheet();
  @override
  State<_CountrySheet> createState() => _CountrySheetState();
}

class _CountrySheetState extends State<_CountrySheet> {
  String _q = '';
  @override
  Widget build(BuildContext context) {
    final ar = Ledger.I.lang == 'ar' || Ledger.I.lang == 'ur';
    final q = normName(_q.trim());
    final list = kDial.where((d) => q.isEmpty || normName(d.$3).contains(q) || normName(d.$4).contains(q) || d.$2.startsWith(q.replaceAll('+', ''))).toList();
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.75,
      child: Column(children: [
        Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 8 + MediaQuery.of(context).viewInsets.bottom * 0),
          child: TextField(autofocus: true, onChanged: (v) => setState(() => _q = v), decoration: InputDecoration(hintText: tr('اكتب اسم بلدك أو رمزه'), prefixIcon: const Icon(Icons.search_rounded))),
        ),
        Expanded(
          child: ListView(children: [
            for (final d in list)
              ListTile(
                leading: Text(flagOf(d.$1), style: const TextStyle(fontSize: 26)),
                title: Text(ar ? d.$3 : d.$4, style: const TextStyle(fontWeight: FontWeight.w600)),
                trailing: Text('+${d.$2}', textDirection: TextDirection.ltr, style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w700)),
                onTap: () => Navigator.pop(context, d.$1),
              ),
          ]),
        ),
      ]),
    );
  }
}
