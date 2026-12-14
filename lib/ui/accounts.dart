import '../services/ai.dart';
import 'assistant.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/ledger.dart';
import '../data/smart.dart';
import 'entry.dart';
import '../services/rates.dart';
import '../l10n/tr.dart';
import 'kit.dart';
import 'nav_icons.dart';
import 'rates_screen.dart';
import 'statement.dart';
import 'extras.dart' show shareBookCsv;

/// «الحسابات»: the totals at the top, the groups under them, then every account with its balance.
class AccountsScreen extends StatefulWidget {
  const AccountsScreen({super.key});
  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> {
  String? _group; // null: all groups
  bool _archived = false;
  bool _searching = false;
  final _q = TextEditingController();

  Ledger get l => Ledger.I;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _more(BuildContext bc) async {
    final v = await showGlassMenuFrom<String>(bc, [
      MenuItem('new', tr('حساب جديد'), Icons.person_add_alt_1_rounded),
      MenuItem('transfer', tr('تحويل بين حسابين'), Icons.swap_horiz_rounded),
      MenuItem('groups', tr('المجموعات'), Icons.folder_copy_rounded),
      MenuItem('s0', tr('الترتيب: الأحدث حركة{0}', [l.sortMode == 0 ? '  ✓' : '']), Icons.history_rounded),
      MenuItem('s1', tr('الترتيب: الأكبر مبلغًا{0}', [l.sortMode == 1 ? '  ✓' : '']), Icons.trending_up_rounded),
      MenuItem('s2', tr('الترتيب: حسب الاسم{0}', [l.sortMode == 2 ? '  ✓' : '']), Icons.sort_by_alpha_rounded),
      MenuItem('s3', tr('الترتيب: الأكثر تأخرًا{0}', [l.sortMode == 3 ? '  ✓' : '']), Icons.hourglass_bottom_rounded),
      MenuItem('s4', tr('الترتيب: الأحسن سدادًا{0}', [l.sortMode == 4 ? '  ✓' : '']), Icons.thumb_up_alt_rounded),
      MenuItem('xls', tr('جدول إكسل للحسابات'), Icons.grid_on_rounded),
      MenuItem('zero', l.hideZero ? tr('إظهار الحسابات الخالصة') : tr('إخفاء الحسابات الخالصة'), Icons.filter_alt_rounded),
      MenuItem('arch', _archived ? tr('الحسابات المفتوحة') : tr('الحسابات المغلقة'), Icons.inventory_2_rounded),
    ]);
    if (!mounted || v == null) return;
    switch (v) {
      case 'new':
        await newAccount(context, groupId: _group);
        break;
      case 'transfer':
        await openTransfer(context);
        break;
      case 'groups':
        await manageGroups(context);
        break;
      case 's0':
      case 's1':
      case 's2':
      case 's3':
      case 's4':
        l.sortMode = int.parse(v.substring(1));
        l.savePrefs();
        break;
      case 'xls':
        await shareBookCsv();
        break;
      case 'zero':
        l.hideZero = !l.hideZero;
        l.savePrefs();
        break;
      case 'arch':
        setState(() => _archived = !_archived);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: l,
          builder: (context, _) {
            if (_group != null && l.group(_group!) == null) _group = null;
            final k = normName(_q.text);
            var list = l.accountsIn(_group, archived: _archived);
            if (k.isNotEmpty) {
              list = list.where((a) => normName(a.name).contains(k) || normName(a.note).contains(k) || a.phone.contains(k)).toList();
            }
            if (l.hideZero && k.isEmpty && !_archived) list = list.where((a) => !l.isSettled(a.id)).toList();
            final ins = (l.showInsights && _group == null && !_archived && k.isEmpty) ? insights(l) : const <Insight>[];
            return ListView(
              padding: EdgeInsets.only(bottom: barRoom(context)),
              children: [
                PageHead(title: _archived ? tr('الحسابات المغلقة') : tr('الحسابات'), actions: [
                  IconButton(
                      tooltip: tr('بحث'),
                      onPressed: () => setState(() {
                            _searching = !_searching;
                            if (!_searching) _q.clear();
                          }),
                      icon: Icon(_searching ? CupertinoIcons.xmark : CupertinoIcons.search)),
                  IconButton(tooltip: tr('اكتب كما تتكلم'), onPressed: () => openQuick(context), icon: const Icon(CupertinoIcons.lightbulb)),
                  if (Ai.I.on)
                    IconButton(
                        tooltip: tr('المساعد'),
                        onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AssistantScreen())),
                        icon: const Icon(CupertinoIcons.chat_bubble_text)),
                  Builder(builder: (bc) => IconButton(tooltip: tr('المزيد'), onPressed: () => _more(bc), icon: const Icon(CupertinoIcons.ellipsis_circle))),
                ]),
                AnimatedSize(
                  duration: Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  child: _searching
                      ? Padding(
                          padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
                          child: SearchPill(controller: _q, hint: tr('ابحث باسم الحساب أو رقمه'), onChanged: (_) => setState(() {})),
                        )
                      : const SizedBox(width: double.infinity),
                ),
                _groupsRow(),
                _TotalsCard(groupId: _group),
                if (!l.hints.contains('quick2'))
                  HintCard(
                    icon: Icons.lightbulb_rounded,
                    text: tr('زر الذهب في الأسفل يكتب قيدًا جديدًا، وزر المصباح في الأعلى بجانب البحث يكتب القيد كما تتكلم: «عند محمد علي قاسم المعزبي 50 دولار حق الباقة».'),
                    onClose: () => l.seeHint('quick2'),
                  ),
                if (ins.isNotEmpty) _Insights(ins),
                if (list.isEmpty)
                  _empty(k.isNotEmpty)
                else
                  GroupCard(
                    title: '${list.length} ${list.length == 1 ? tr('حساب') : (list.length <= 10 ? tr('حسابات') : tr('حسابًا'))}',
                    children: [for (final a in list) AccountRow(a)],
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _groupsRow() {
    final ids = <String?>[null, ...l.groups.map((g) => g.id)];
    return SizedBox(
      height: 50,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        children: [
          for (final id in ids)
            Padding(
              padding: EdgeInsetsDirectional.only(end: 8),
              child: _GroupPill(
                label: id == null ? tr('الكل') : l.group(id)!.name,
                count: id == null ? l.accounts.where((a) => !a.archived).length : l.accounts.where((a) => a.groupId == id && !a.archived).length,
                on: _group == id,
                onTap: () => setState(() => _group = id),
                onLong: id == null ? null : () => manageGroups(context),
              ),
            ),
          Pulse(
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () async {
                final n = await askText(context, tr('مجموعة جديدة'), hint: tr('مثل: موردين، عائلة، عمال'));
                if (n != null && n.isNotEmpty) {
                  final g = Group(newId(), n);
                  l.groups.add(g);
                  l.touch();
                  setState(() => _group = g.id);
                }
              },
              child: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: toneOf(context).withValues(alpha: 0.5), width: 1.2)),
                child: Icon(Icons.add_rounded, color: toneOf(context)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _empty(bool searched) {
    return Padding(
      padding: EdgeInsets.fromLTRB(30, 40, 30, 20),
      child: Column(children: [
        Container(
          width: 92,
          height: 92,
          decoration: BoxDecoration(shape: BoxShape.circle, color: kGold.withValues(alpha: 0.14)),
          child: Center(child: searched ? Icon(Icons.search_off_rounded, size: 46, color: toneOf(context)) : BooksIcon(size: 52, color: toneOf(context))),
        ),
        SizedBox(height: 16),
        Text(searched ? tr('لا يوجد حساب بهذا الاسم') : (_archived ? tr('لا توجد حسابات مغلقة') : tr('دفترك فارغ')),
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
        SizedBox(height: 8),
        if (!searched && !_archived)
          Text(tr('ابدأ بقيدك الأول من زر الذهب في الأسفل،\nأو أنشئ حسابًا من هنا.'),
              textAlign: TextAlign.center, style: TextStyle(color: mutedOf(context), height: 1.7)),
        if (!searched && !_archived) ...[
          SizedBox(height: 18),
          SizedBox(width: 220, child: SoftButton(label: tr('حساب جديد'), icon: Icons.person_add_alt_1_rounded, onTap: () => newAccount(context, groupId: _group))),
        ],
      ]),
    );
  }
}

class _GroupPill extends StatelessWidget {
  final String label;
  final int count;
  final bool on;
  final VoidCallback onTap;
  final VoidCallback? onLong;
  const _GroupPill({required this.label, required this.count, required this.on, required this.onTap, this.onLong});
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final tone = toneOf(context);
    return Pulse(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        onLongPress: onLong,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: on ? (dark ? Colors.white.withValues(alpha: 0.16) : Colors.white) : (dark ? Colors.white.withValues(alpha: 0.05) : Colors.white.withValues(alpha: 0.5)),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: on ? tone : (dark ? Colors.white12 : Colors.white), width: on ? 1.5 : 1.2),
            boxShadow: on ? [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 10, offset: const Offset(0, 3))] : null,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(label, style: TextStyle(color: on ? tone : inkOf(context), fontWeight: on ? FontWeight.w700 : FontWeight.w500, fontSize: 14.5)),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
              decoration: BoxDecoration(color: (on ? tone : mutedOf(context)).withValues(alpha: 0.14), borderRadius: BorderRadius.circular(10)),
              child: Text('$count', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: on ? tone : mutedOf(context))),
            ),
          ]),
        ),
      ),
    );
  }
}

/// The golden card of totals: what he is owed, what he owes and what remains, in each currency.
class _TotalsCard extends StatelessWidget {
  final String? groupId;
  const _TotalsCard({this.groupId});
  @override
  Widget build(BuildContext context) {
    final l = Ledger.I;
    final dark = isDark(context);
    final t = l.totals(groupId: groupId);
    final curs = t.keys.toList()..sort((a, b) => a == l.defaultCur ? -1 : (b == l.defaultCur ? 1 : a.compareTo(b)));
    Widget col(String label, double v, Color c, IconData icon) => Expanded(
          child: Column(children: [
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, size: 16, color: c),
              const SizedBox(width: 4),
              Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: mutedOf(context))),
            ]),
            const SizedBox(height: 4),
            FittedBox(fit: BoxFit.scaleDown, child: Text(money(v), style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: c))),
          ]),
        );
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Container(
        padding: EdgeInsets.fromLTRB(14, 14, 14, 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          color: Theme.of(context).colorScheme.surface,
          border: Border.all(color: kGold.withValues(alpha: 0.45), width: 1),
        ),
        child: curs.isEmpty
            ? Row(children: [
                Icon(Icons.verified_rounded, color: toneOf(context)),
                SizedBox(width: 10),
                Expanded(child: Text(tr('لا مبالغ معلّقة، كل الحسابات خالصة'), style: TextStyle(fontWeight: FontWeight.w600))),
              ])
            : Column(children: [
                for (var i = 0; i < curs.length; i++) ...[
                  if (i > 0) Divider(height: 18, color: kGold.withValues(alpha: 0.25)),
                  Row(children: [
                    col(tr('عنده لي'), t[curs[i]]!.toMe, kGreen, CupertinoIcons.arrow_up),
                    Container(width: 1, height: 40, color: kGold.withValues(alpha: 0.3)),
                    col(tr('عندي له'), t[curs[i]]!.iOwe, kRed, CupertinoIcons.arrow_down),
                  ]),
                  SizedBox(height: 6),
                  Text(
                    tr('الصافي {0}: {1} {2}', [t[curs[i]]!.net >= 0 ? tr('لك') : tr('عليك'), money(t[curs[i]]!.net.abs()), curs[i]]),
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: toneOf(context)),
                  ),
                ],
                // everything written in one currency at today's price: only shown, nothing in the book changes
                ListenableBuilder(
                  listenable: Rates.I,
                  builder: (context, _) => _OneCurrency(groupId: groupId),
                ),
              ]),
      ),
    );
  }
}

/// The totals shown in one currency at today's price. A tap on the small mark turns it on;
/// a tap on the line changes the currency. It writes nothing in the book.
class _OneCurrency extends StatelessWidget {
  final String? groupId;
  const _OneCurrency({this.groupId});
  @override
  Widget build(BuildContext context) {
    final l = Ledger.I;
    final to = l.showIn;
    final tone = toneOf(context);
    if (to == null) {
      return Align(
        alignment: AlignmentDirectional.centerEnd,
        child: TextButton.icon(
          onPressed: () {
            l.showIn = l.defaultCur;
            l.savePrefs();
            Rates.I.refresh();
          },
          icon: Icon(Icons.currency_exchange_rounded, size: 18, color: tone),
          label: Text(tr('المجموع بعملة واحدة'), style: TextStyle(fontSize: 12.5, color: tone)),
        ),
      );
    }
    final r = Rates.I.totalIn(to, groupId: groupId);
    final net = r.toMe - r.iOwe;
    return Container(
      margin: EdgeInsets.only(top: 10),
      padding: EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: isDark(context) ? 0.06 : 0.55), borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        Icon(Icons.currency_exchange_rounded, size: 20, color: tone),
        SizedBox(width: 8),
        Expanded(
          child: Builder(
            builder: (bc) => InkWell(
              onTap: () async {
                final v = await showGlassMenuFrom<String>(bc, [for (final c in l.currencies) MenuItem(c, curName(c), c == to ? Icons.check_rounded : null)]);
                if (v != null) {
                  l.showIn = v;
                  l.savePrefs();
                }
              },
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('الكل بـ{0}: لك {1} • عليك {2}', [to, money(r.toMe), money(r.iOwe)]), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                Text(
                  tr('الصافي {0} {1} {2} • بسعر صرف اليوم{3}', [net >= 0 ? tr('لك') : tr('عليك'), money(net.abs()), to, r.missing.isEmpty ? '' : tr(' (بدون: {0})', [r.missing.map(curName).join(tr('، '))])]),
                  style: TextStyle(fontSize: 11.5, color: mutedOf(context), fontWeight: FontWeight.w500),
                ),
              ]),
            ),
          ),
        ),
        IconButton(
          tooltip: tr('سعر صرف اليوم'),
          visualDensity: VisualDensity.compact,
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RatesScreen())),
          icon: Icon(Icons.tune_rounded, size: 20, color: mutedOf(context)),
        ),
        IconButton(
          tooltip: tr('إخفاء'),
          visualDensity: VisualDensity.compact,
          onPressed: () {
            l.showIn = null;
            l.savePrefs();
          },
          icon: Icon(Icons.close_rounded, size: 18, color: mutedOf(context)),
        ),
      ]),
    );
  }
}

class _Insights extends StatelessWidget {
  final List<Insight> items;
  const _Insights(this.items);
  @override
  Widget build(BuildContext context) {
    final l = Ledger.I;
    IconData icon(int k) => const [
          Icons.trending_up_rounded,
          Icons.trending_down_rounded,
          Icons.hourglass_bottom_rounded,
          Icons.warning_amber_rounded,
          Icons.notifications_active_rounded,
        ][k];
    Color color(int k) => [kGreen, kRed, kGoldDeep, kRed, kGoldDeep][k];
    return SizedBox(
      height: 76,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final it = items[i];
          return Pulse(
            child: Material(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(20),
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () {
                  final a = it.acc == null ? null : l.account(it.acc!);
                  if (a != null) openStatement(context, a);
                },
                child: Container(
                  width: 250,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(children: [
                    IconSquare(icon(it.kind), color: color(it.kind), size: 36),
                    const SizedBox(width: 10),
                    Expanded(child: Text(it.text, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, height: 1.45))),
                  ]),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// One account in the list: its circle, its name, how many lines and when it last moved, and its balance.
class AccountRow extends StatelessWidget {
  final Account a;
  const AccountRow(this.a, {super.key});

  Future<void> _menu(BuildContext context) async {
    final l = Ledger.I;
    final v = await showGlassMenuFrom<String>(context, [
      MenuItem('add', tr('قيد جديد'), Icons.add_circle_outline_rounded),
      MenuItem('open', tr('كشف الحساب'), Icons.receipt_long_rounded),
      MenuItem('edit', tr('تعديل الحساب'), Icons.edit_rounded),
      MenuItem('pin', a.pinned ? tr('إلغاء التثبيت') : tr('تثبيت في الأعلى'), Icons.push_pin_rounded),
      MenuItem('arch', a.archived ? tr('إعادة فتح الحساب') : tr('إغلاق الحساب (أرشفة)'), Icons.inventory_2_rounded),
      MenuItem('del', tr('حذف الحساب'), Icons.delete_outline_rounded, kRed),
    ]);
    if (v == null || !context.mounted) return;
    switch (v) {
      case 'add':
        openEntry(context, acc: a);
        break;
      case 'open':
        openStatement(context, a);
        break;
      case 'edit':
        editAccount(context, a);
        break;
      case 'pin':
        a.pinned = !a.pinned;
        l.touch();
        break;
      case 'arch':
        a.archived = !a.archived;
        l.touch();
        toast(context, a.archived ? tr('أُغلق الحساب، تجده في «الحسابات المغلقة»') : tr('أُعيد فتح الحساب'));
        break;
      case 'del':
        deleteAccountAsk(context, a);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = Ledger.I;
    final b = l.balances(a.id);
    final main = l.mainBalance(a);
    final others = b.entries.where((e) => e.key != main.$1 && e.value != 0).toList();
    final n = l.countOf(a.id);
    final v = main.$2;
    final c = v > 0 ? kGreen : (v < 0 ? kRed : mutedOf(context));
    return InkWell(
      onTap: () => openStatement(context, a),
      onLongPress: () {
        HapticFeedback.mediumImpact();
        _menu(context);
      },
      child: Padding(
        padding: EdgeInsets.fromLTRB(12, 11, 14, 11),
        child: Row(children: [
          NameCircle(a.name),
          SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700))),
                if (a.pinned) ...[const SizedBox(width: 4), Icon(Icons.push_pin_rounded, size: 14, color: toneOf(context))],
                if (a.confirmedAt != null) ...[const SizedBox(width: 4), const Icon(Icons.verified_rounded, size: 15, color: kGreen)],
              ]),
              SizedBox(height: 2),
              Text(n == 0 ? tr('لا حركات بعد') : '${n} ${n == 1 ? tr('قيد') : (n <= 10 ? tr('قيود') : tr('قيدًا'))} • ${agoText(l.lastMove(a.id))}',
                  style: TextStyle(fontSize: 12.5, color: mutedOf(context), fontWeight: FontWeight.w500)),
            ]),
          ),
          SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              if (v != 0) Icon(v > 0 ? Icons.arrow_drop_up_rounded : Icons.arrow_drop_down_rounded, color: c, size: 26),
              Text(v == 0 ? tr('خالص') : money(v.abs()), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: c)),
            ]),
            if (v != 0) Text(curName(main.$1), style: TextStyle(fontSize: 11.5, color: mutedOf(context), fontWeight: FontWeight.w500)),
            for (final o in others.take(2))
              Text('${money(o.value.abs())} ${curName(o.key)}', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: o.value > 0 ? kGreen : kRed)),
          ]),
          const SizedBox(width: 6),
          Pulse(
            low: 0.85,
            child: Material(
              color: toneOf(context).withValues(alpha: 0.12),
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () {
                  HapticFeedback.selectionClick();
                  openEntry(context, acc: a);
                },
                child: SizedBox(width: 36, height: 36, child: Icon(Icons.add_rounded, size: 22, color: toneOf(context))),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
