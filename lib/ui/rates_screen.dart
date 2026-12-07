import 'package:flutter/material.dart';

import '../data/ledger.dart';
import '../services/rates.dart';
import 'kit.dart';

/// «سعر صرف اليوم»: the price of each of his currencies against the dollar (from the internet or
/// written by hand), and a small calculator that turns an amount from one currency into another.
class RatesScreen extends StatefulWidget {
  const RatesScreen({super.key});
  @override
  State<RatesScreen> createState() => _RatesScreenState();
}

class _RatesScreenState extends State<RatesScreen> {
  final _amount = TextEditingController(text: '100');
  late String _from = Ledger.I.defaultCur;
  late String _to = Ledger.I.currencies.firstWhere((c) => c != Ledger.I.defaultCur, orElse: () => Ledger.I.defaultCur);

  @override
  void initState() {
    super.initState();
    _amount.addListener(() => setState(() {}));
    if (DateTime.now().millisecondsSinceEpoch - Rates.I.fetchedAt > 3600 * 1000) Rates.I.refresh();
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  String _plain(double v) {
    if (v >= 100) return money(v);
    return v.toStringAsFixed(v < 1 ? 4 : 2).replaceAll(RegExp(r'\.?0+$'), '');
  }

  Future<void> _edit(String cur) async {
    final r = Rates.I;
    final now = r.perDollar(cur);
    final t = await askText(context, 'سعر $cur',
        initial: r.isManual(cur) && now != null ? _plain(now).replaceAll(',', '') : '',
        hint: 'كم $cur يساوي دولارًا واحدًا؟ اتركه فارغًا ليؤخذ من الإنترنت',
        type: const TextInputType.numberWithOptions(decimal: true));
    if (t == null) return;
    r.setManual(cur, double.tryParse(westDigits(t).replaceAll(',', '')));
  }

  @override
  Widget build(BuildContext context) {
    final l = Ledger.I;
    return Scaffold(
      appBar: AppBar(title: const Text('سعر صرف اليوم'), actions: [
        ListenableBuilder(
          listenable: Rates.I,
          builder: (_, __) => Rates.I.loading
              ? const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
              : IconButton(
                  tooltip: 'تحديث',
                  onPressed: () async {
                    final ok = await Rates.I.refresh();
                    if (context.mounted) toast(context, ok ? 'حُدّثت الأسعار' : 'تعذّر جلب الأسعار، تأكد من الإنترنت', bad: !ok);
                  },
                  icon: const Icon(Icons.refresh_rounded)),
        ),
      ]),
      body: ListenableBuilder(
        listenable: Rates.I,
        builder: (context, _) {
          final r = Rates.I;
          final v = double.tryParse(westDigits(_amount.text).replaceAll(',', '')) ?? 0;
          final out = r.convert(v, _from, _to);
          return ListView(padding: const EdgeInsets.only(top: 4, bottom: 40), children: [
            // the calculator
            GroupCard(title: 'حاسبة التحويل', children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  TextField(
                    controller: _amount,
                    textAlign: TextAlign.center,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: toneOf(context)),
                  ),
                  const SizedBox(height: 10),
                  Text('من', style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Pills<String>(values: l.currencies, selected: _from, label: (c) => c, onChanged: (c) => setState(() => _from = c)),
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: GlassCircle(Icons.swap_vert_rounded, size: 40, onTap: () => setState(() {
                            final t = _from;
                            _from = _to;
                            _to = t;
                          })),
                    ),
                  ),
                  Text('إلى', style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Pills<String>(values: l.currencies, selected: _to, label: (c) => c, onChanged: (c) => setState(() => _to = c)),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: kGold.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(18)),
                    child: Text(
                      out == null ? 'لا يُعرف سعر إحدى العملتين، اكتبه من القائمة في الأسفل' : '${money(v)} $_from = ${_plain(out)} $_to',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: out == null ? 14 : 19, fontWeight: FontWeight.w800),
                    ),
                  ),
                ]),
              ),
            ]),
            // the prices
            GroupCard(
              title: 'كم يساوي الدولار الواحد',
              children: [
                for (final c in l.currencies)
                  ListTile(
                    leading: IconSquare(Icons.payments_rounded, color: r.isManual(c) ? kGoldDeep : null),
                    title: Text(c, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      r.isManual(c) ? 'سعر كتبته أنت' : (r.perDollar(c) == null ? 'غير معروف، اضغط لتكتبه' : 'من الإنترنت'),
                      style: TextStyle(fontSize: 12.5, color: r.isManual(c) ? kGoldDeep : mutedOf(context), fontWeight: FontWeight.w600),
                    ),
                    trailing: Text(r.perDollar(c) == null ? '—' : _plain(r.perDollar(c)!), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    onTap: () => _edit(c),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(26, 0, 26, 0),
              child: Text(
                '${r.fetchedAt == 0 ? 'لم تُجلب الأسعار بعد.' : 'آخر تحديث من الإنترنت: ${dateText(DateTime.fromMillisecondsSinceEpoch(r.fetchedAt))} ${timeText(DateTime.fromMillisecondsSinceEpoch(r.fetchedAt))}.'}'
                '\nالريال اليمني له سعر في صنعاء وآخر في عدن، فاكتب السعر الذي تتعامل به بالضغط عليه.'
                '\nهذه الأسعار للعرض فقط، ولا تغيّر شيئًا من حساباتك.',
                style: TextStyle(color: mutedOf(context), height: 1.7, fontSize: 12.5),
              ),
            ),
          ]);
        },
      ),
    );
  }
}
