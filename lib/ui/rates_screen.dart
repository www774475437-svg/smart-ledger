import 'package:flutter/material.dart';

import '../data/ledger.dart';
import '../services/rates.dart';
import '../l10n/tr.dart';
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
    final t = await askText(context, tr('سعر {0}', [cur]),
        initial: r.isManual(cur) && now != null ? _plain(now).replaceAll(',', '') : '',
        hint: tr('كم {0} يساوي دولارًا واحدًا؟ اتركه فارغًا ليؤخذ من الإنترنت', [cur]),
        type: const TextInputType.numberWithOptions(decimal: true));
    if (t == null) return;
    r.setManual(cur, double.tryParse(westDigits(t).replaceAll(',', '')));
  }

  @override
  Widget build(BuildContext context) {
    final l = Ledger.I;
    return Scaffold(
      appBar: AppBar(title: Text(tr('سعر صرف اليوم')), actions: [
        ListenableBuilder(
          listenable: Rates.I,
          builder: (_, __) => Rates.I.loading
              ? Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
              : IconButton(
                  tooltip: tr('تحديث'),
                  onPressed: () async {
                    final ok = await Rates.I.refresh();
                    if (context.mounted) toast(context, ok ? tr('حُدّثت الأسعار') : tr('تعذّر جلب الأسعار، تأكد من الإنترنت'), bad: !ok);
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
          return ListView(padding: EdgeInsets.only(top: 4, bottom: 40), children: [
            // the calculator
            GroupCard(title: tr('حاسبة التحويل'), children: [
              Padding(
                padding: EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  TextField(
                    controller: _amount,
                    textAlign: TextAlign.center,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: toneOf(context)),
                  ),
                  SizedBox(height: 10),
                  Text(tr('من'), style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w600)),
                  SizedBox(height: 6),
                  Pills<String>(values: l.currencies, selected: _from, label: curName, onChanged: (c) => setState(() => _from = c)),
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
                  Text(tr('إلى'), style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w600)),
                  SizedBox(height: 6),
                  Pills<String>(values: l.currencies, selected: _to, label: curName, onChanged: (c) => setState(() => _to = c)),
                  SizedBox(height: 14),
                  Container(
                    padding: EdgeInsets.all(14),
                    decoration: BoxDecoration(color: kGold.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(18)),
                    child: Text(
                      out == null ? tr('لا يُعرف سعر إحدى العملتين، اكتبه من القائمة في الأسفل') : '${money(v)} ${curName(_from)} = ${_plain(out)} ${curName(_to)}',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: out == null ? 14 : 19, fontWeight: FontWeight.w700),
                    ),
                  ),
                ]),
              ),
            ]),
            // the prices
            GroupCard(
              title: tr('كم يساوي الدولار الواحد'),
              children: [
                for (final c in l.currencies)
                  ListTile(
                    leading: IconSquare(Icons.payments_rounded, color: r.isManual(c) ? const Color(0xFFFF9500) : null),
                    title: Text(curName(c), style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      r.isManual(c) ? tr('سعر كتبته أنت') : (r.perDollar(c) == null ? tr('غير معروف، اضغط لتكتبه') : tr('من الإنترنت')),
                      style: TextStyle(fontSize: 12.5, color: r.isManual(c) ? kGoldDeep : mutedOf(context), fontWeight: FontWeight.w500),
                    ),
                    trailing: Text(r.perDollar(c) == null ? '—' : _plain(r.perDollar(c)!), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                    onTap: () => _edit(c),
                  ),
              ],
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(26, 0, 26, 0),
              child: Text(
                '${r.fetchedAt == 0 ? tr('لم تُجلب الأسعار بعد.') : tr('آخر تحديث من الإنترنت: {0} {1}.', [dateText(DateTime.fromMillisecondsSinceEpoch(r.fetchedAt)), timeText(DateTime.fromMillisecondsSinceEpoch(r.fetchedAt))])}' +
                    tr('\nالريال اليمني له سعر في صنعاء وآخر في عدن، فاكتب السعر الذي تتعامل به بالضغط عليه.') +
                    tr('\nهذه الأسعار للعرض فقط، ولا تغيّر شيئًا من حساباتك.'),
                style: TextStyle(color: mutedOf(context), height: 1.7, fontSize: 12.5),
              ),
            ),
          ]);
        },
      ),
    );
  }
}
