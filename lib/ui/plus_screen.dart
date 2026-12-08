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

/// The subscription page: what he gets, the two plans, buy, restore, and the terms.
class PlusScreen extends StatefulWidget {
  const PlusScreen({super.key});
  @override
  State<PlusScreen> createState() => _PlusScreenState();
}

class _PlusScreenState extends State<PlusScreen> {
  String _pick = Plus.yearly;

  @override
  Widget build(BuildContext context) {
    final muted = mutedOf(context);
    return ListenableBuilder(
      listenable: Plus.I,
      builder: (context, _) {
        final p = Plus.I;
        if (p.subscribed) WidgetsBinding.instance.addPostFrameCallback((_) => _thanks());
        final month = p.products[Plus.monthly];
        final year = p.products[Plus.yearly];
        return Scaffold(
          appBar: AppBar(leading: IconButton(icon: const Icon(CupertinoIcons.xmark), onPressed: () => Navigator.pop(context))),
          body: SafeArea(
            top: false,
            child: ListView(padding: const EdgeInsets.fromLTRB(22, 0, 22, 24), children: [
              Center(
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: [BoxShadow(color: kGold.withValues(alpha: 0.25), blurRadius: 28, offset: const Offset(0, 10))],
                  ),
                  child: ClipRRect(borderRadius: BorderRadius.circular(28), child: Image.asset('assets/images/icon.png', width: 96, height: 96)),
                ),
              ),
              const SizedBox(height: 18),
              Text(tr('اشتراك الدفتر'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text(
                p.inFree
                    ? tr('دفترك مجاني حتى {0} شخصًا و{1} قيدًا. بقي لك {2} قيدًا. اشترك متى شئت لتكتب بلا حدّ.', [Plus.freePeople, Plus.freeLines, p.linesLeft])
                    : tr('انتهى الدفتر المجاني ({0} شخصًا و{1} قيدًا). اشترك لتكمل، وقيودك السابقة باقية لك تقرؤها وترسلها.', [Plus.freePeople, Plus.freeLines]),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14.5, height: 1.7, color: muted, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 18),
              GroupCard(children: [
                _Line(CupertinoIcons.infinite, tr('قيود وأشخاص بلا حدّ')),
                _Line(CupertinoIcons.person_2_fill, tr('الحساب المشترك والمراسلات حين تُضاف')),
                _Line(CupertinoIcons.waveform, tr('التعرّف القوي على صوتك')),
                _Line(CupertinoIcons.heart_fill, tr('وتدعم تطوير الدفتر')),
              ]),
              const SizedBox(height: 14),
              if (!p.storeReady || (month == null && year == null))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Text(tr('الاشتراك غير متاح الآن. تحقّق من الإنترنت ثم أعد المحاولة.'), textAlign: TextAlign.center, style: TextStyle(color: muted)),
                )
              else ...[
                if (year != null)
                  _Plan(
                    on: _pick == Plus.yearly,
                    title: tr('سنوي'),
                    price: year.price,
                    note: tr('أوفر: نصف سعر الشهري'),
                    onTap: () => setState(() => _pick = Plus.yearly),
                  ),
                const SizedBox(height: 10),
                if (month != null)
                  _Plan(
                    on: _pick == Plus.monthly,
                    title: tr('شهري'),
                    price: month.price,
                    onTap: () => setState(() => _pick = Plus.monthly),
                  ),
                const SizedBox(height: 18),
                SoftButton(
                  label: p.busy ? tr('لحظة…') : tr('اشترك'),
                  onTap: p.busy ? null : () => p.buy(p.products.containsKey(_pick) ? _pick : p.products.keys.first),
                ),
                if (p.message == 'err')
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(tr('لم يكتمل الاشتراك. أعد المحاولة.'), textAlign: TextAlign.center, style: const TextStyle(color: kRed, fontWeight: FontWeight.w700)),
                  ),
              ],
              const SizedBox(height: 8),
              TextButton(onPressed: p.busy ? null : p.restore, child: Text(tr('استرجاع اشتراك سابق'))),
              const SizedBox(height: 6),
              Text(tr('يتجدّد الاشتراك تلقائيًا حتى تلغيه من إعدادات حسابك في المتجر قبل نهاية المدة بيوم على الأقل.'),
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 12, height: 1.6, color: muted)),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                TextButton(onPressed: () => launchUrl(Uri.parse(Plus.termsUrl), mode: LaunchMode.externalApplication), child: Text(tr('شروط الاستخدام'))),
                Text('·', style: TextStyle(color: muted)),
                TextButton(onPressed: () => launchUrl(Uri.parse(Plus.privacyUrl), mode: LaunchMode.externalApplication), child: Text(tr('سياسة الخصوصية'))),
              ]),
            ]),
          ),
        );
      },
    );
  }

  bool _thanked = false;
  void _thanks() {
    if (_thanked || !mounted) return;
    _thanked = true;
    HapticFeedback.mediumImpact();
    toast(context, tr('شكرًا لك، تمّ الاشتراك'));
    Navigator.pop(context);
  }
}

class _Line extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Line(this.icon, this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(children: [
          Icon(icon, size: 21, color: toneOf(context)),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
        ]),
      );
}

/// One plan: a glass capsule with a gold edge when chosen.
class _Plan extends StatelessWidget {
  final bool on;
  final String title, price;
  final String? note;
  final VoidCallback onTap;
  const _Plan({required this.on, required this.title, required this.price, this.note, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final tone = toneOf(context);
    return Pulse(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            color: on ? kGold.withValues(alpha: 0.12) : Theme.of(context).cardColor,
            border: Border.all(color: on ? tone : mutedOf(context).withValues(alpha: 0.25), width: on ? 2 : 1),
          ),
          child: Row(children: [
            Icon(on ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.circle, color: on ? tone : mutedOf(context), size: 24),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                if (note != null) Text(note!, style: TextStyle(fontSize: 12.5, color: tone, fontWeight: FontWeight.w700)),
              ]),
            ),
            Text(price, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          ]),
        ),
      ),
    );
  }
}

/// The subscription's line in the settings.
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
            ? tr('مشترك، شكرًا لك')
            : (p.inFree ? tr('مجاني: {0} من {1} قيدًا، و{2} من {3} شخصًا', [p.written, Plus.freeLines, p.people, Plus.freePeople]) : tr('بلغت حدّ الدفتر المجاني'));
        return GroupCard(title: tr('الاشتراك'), children: [
          GroupTile(icon: CupertinoIcons.checkmark_seal_fill, color: kGoldDeep, title: tr('اشتراك الدفتر'), subtitle: sub, onTap: () => showPlus(context)),
        ]);
      },
    );
  }
}
