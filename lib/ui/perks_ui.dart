import 'dart:typed_data';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../data/ledger.dart';
import '../l10n/tr.dart';
import '../services/perks.dart';
import '../services/plus.dart';
import '../services/sender.dart';
import 'kit.dart';
import 'plus_screen.dart';

/// Before a member's thing is used: true when he is a member; else the membership page opens.
Future<bool> needMember(BuildContext c) async {
  if (Plus.I.member) return true;
  HapticFeedback.selectionClick();
  await showPlus(c);
  return Plus.I.member;
}

/// Before the sending by itself: a non-member has his free messages; when they are spent the
/// membership page opens with a word on it.
Future<bool> needAuto(BuildContext c) async {
  if (Plus.I.autoOk) return true;
  HapticFeedback.selectionClick();
  await Navigator.of(c).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => PlusScreen(reason: tr('انتهت رسائلك التلقائية المجانية ({0})، اشترك ليستمر الإرسال', [Plus.freeAuto]))));
  return Plus.I.autoOk;
}

/// The strip at the top of a member's page while he is not one: he sees it all as a preview.
class PreviewBanner extends StatelessWidget {
  const PreviewBanner({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Plus.I,
        builder: (context, _) {
          if (Plus.I.member) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => showPlus(context),
                child: Ink(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    gradient: const LinearGradient(colors: [Color(0xFF14302A), Color(0xFF1F4A3F)]),
                  ),
                  child: Row(children: [
                    const Icon(CupertinoIcons.lock_fill, color: kGoldLight, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(tr('من ميزات العضوية: تراها الآن معاينة، وتستعملها حين تشترك.'),
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13.5, height: 1.5)),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(color: kGold, borderRadius: BorderRadius.circular(14)),
                      child: Text(tr('اشترك'), style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w800, fontSize: 13)),
                    ),
                  ]),
                ),
              ),
            ),
          );
        },
      );
}

/// A small lock beside what is for members only.
Widget lockMark(BuildContext c) => Plus.I.member ? const SizedBox.shrink() : Icon(CupertinoIcons.lock_fill, size: 15, color: mutedOf(c));

// ─────────────────────────────── the app's icon

/// «أيقونة التطبيق»: the gold icon, or one of its other colours.
class IconsScreen extends StatelessWidget {
  const IconsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final p = Perks.I;
    return Scaffold(
      appBar: AppBar(title: Text(tr('أيقونة التطبيق'))),
      body: ListenableBuilder(
        listenable: Listenable.merge([p, Plus.I]),
        builder: (context, _) => ListView(padding: const EdgeInsets.only(bottom: 40), children: [
          const PreviewBanner(),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 8, 22, 6),
            child: Text(tr('اختر لون أيقونة الدفتر على شاشة جوالك.'), style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w600, height: 1.6)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: GridView.count(
              crossAxisCount: 4,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 14,
              crossAxisSpacing: 10,
              childAspectRatio: 0.72,
              children: [for (final k in Perks.icons) _IconChoice(k)],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 0),
            child: Text(tr('يُظهر الآيفون رسالة صغيرة حين تتغيّر الأيقونة، وهذا من الجوال نفسه.'),
                style: TextStyle(color: mutedOf(context), fontSize: 12.5, height: 1.6)),
          ),
        ]),
      ),
    );
  }
}

class _IconChoice extends StatelessWidget {
  final String k;
  const _IconChoice(this.k);
  @override
  Widget build(BuildContext context) {
    final on = Perks.I.icon == k;
    return GestureDetector(
      onTap: () async {
        HapticFeedback.selectionClick();
        if (k != 'gold' && !await needMember(context)) return;
        if (!Perks.iconsOffered) {
          if (context.mounted) toast(context, tr('تغيير الأيقونة على الجوال فقط'), bad: true);
          return;
        }
        final ok = await Perks.I.setIcon(k);
        if (context.mounted && !ok) toast(context, tr('تعذّر تغيير الأيقونة'), bad: true);
      },
      child: Column(children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: on ? toneOf(context) : Colors.transparent, width: 2.4),
          ),
          child: Stack(children: [
            ClipRRect(borderRadius: BorderRadius.circular(18), child: Image.asset('assets/images/icons/$k.png', fit: BoxFit.cover)),
            if (k != 'gold' && !Plus.I.member)
              PositionedDirectional(
                end: 4,
                top: 4,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.55), shape: BoxShape.circle),
                  child: const Icon(CupertinoIcons.lock_fill, size: 11, color: Colors.white),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 6),
        Text(Perks.iconName(k), maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, fontWeight: on ? FontWeight.w800 : FontWeight.w600, color: on ? toneOf(context) : null)),
      ]),
    );
  }
}

// ─────────────────────────────── the statement's looks

/// A small picture of how the statement will look: the head, a few rows and the balance.
class StylePreview extends StatelessWidget {
  final StatementStyle s;
  final double scale;
  const StylePreview(this.s, {super.key, this.scale = 1});
  @override
  Widget build(BuildContext context) {
    if (s.printed) return _PrintedPreview(s, scale: scale);
    final p = Perks.I;
    final c = Color(s.color);
    final soft = Color.alphaBlend(c.withValues(alpha: 0.12), Colors.white);
    final logo = p.logo;
    final shop = p.shopName.trim().isNotEmpty ? p.shopName.trim() : Ledger.I.ownerName.trim();
    final line = p.shopLine.trim();
    double f(double v) => v * scale;
    TextStyle ts(double size, {bool bold = false, Color? color}) =>
        TextStyle(fontSize: f(size), fontWeight: bold ? FontWeight.w800 : FontWeight.w600, color: color ?? const Color(0xFF222222), height: 1.35);
    final band = s.head == 1;
    Widget brand() {
      final hasText = shop.isNotEmpty || line.isNotEmpty;
      final txt = Column(
        crossAxisAlignment: s.logoAt == 1 ? CrossAxisAlignment.center : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (shop.isNotEmpty) Text(shop, style: ts(10.5, bold: true, color: band ? Colors.white : c)),
          if (line.isNotEmpty) Text(line, style: ts(7.5, color: band ? Colors.white70 : Colors.black54)),
        ],
      );
      final lg = logo == null ? null : Image.memory(logo, height: f(s.logoAt == 1 ? 30 : 26), fit: BoxFit.contain);
      if (s.logoAt == 1) {
        return Column(children: [if (lg != null) lg, if (hasText) Padding(padding: EdgeInsets.only(top: f(3)), child: txt)]);
      }
      final parts = <Widget>[if (lg != null) lg, if (lg != null && hasText) SizedBox(width: f(8)), if (hasText) Flexible(child: txt)];
      return Row(mainAxisAlignment: s.logoAt == 2 ? MainAxisAlignment.end : MainAxisAlignment.start, children: s.logoAt == 2 ? parts.reversed.toList() : parts);
    }

    final hasBrand = logo != null || shop.isNotEmpty || line.isNotEmpty;
    final title = Column(children: [
      Text('${s.titleOrUsual}: ${tr('محمد علي')}', textAlign: TextAlign.center, style: ts(12.5, bold: true, color: band ? Colors.white : c)),
      Text(tr('كل الحركات'), style: ts(8, color: band ? Colors.white70 : Colors.black45)),
    ]);
    Widget head;
    switch (s.head) {
      case 1:
        head = Container(
          padding: EdgeInsets.all(f(9)),
          decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(f(7))),
          child: Column(children: [if (hasBrand) brand(), if (hasBrand) SizedBox(height: f(6)), title]),
        );
      case 2:
        head = Container(
          padding: EdgeInsets.only(bottom: f(6)),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c, width: f(1.6)))),
          child: Column(children: [if (hasBrand) brand(), if (hasBrand) SizedBox(height: f(6)), title]),
        );
      case 3:
        head = Column(children: [
          if (logo != null) Image.memory(logo, height: f(40), fit: BoxFit.contain),
          if (shop.isNotEmpty) Text(shop, style: ts(11, bold: true, color: c)),
          if (line.isNotEmpty) Text(line, style: ts(7.5, color: Colors.black54)),
          Container(margin: EdgeInsets.symmetric(vertical: f(5)), height: f(1.2), width: f(80), color: c),
          title,
        ]);
      default:
        head = Container(
          padding: EdgeInsets.all(f(8)),
          decoration: BoxDecoration(border: Border.all(color: c), borderRadius: BorderRadius.circular(f(7))),
          child: Column(children: [if (hasBrand) brand(), if (hasBrand) SizedBox(height: f(6)), title]),
        );
    }
    final rows = [
      ('03/12', tr('بضاعة'), '250', '', '250'),
      ('05/12', tr('دفعة'), '', '100', '150'),
      ('07/12', tr('بضاعة'), '80', '', '230'),
    ];
    final lineC = Color.alphaBlend(c.withValues(alpha: 0.35), Colors.white);
    Widget cell(String t, {bool bold = false, Color? color, int flex = 2}) => Expanded(
          flex: flex,
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: f(4), horizontal: f(3)),
            child: Text(t, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(8, bold: bold, color: color)),
          ),
        );
    BoxDecoration rowDec(int i, {bool headRow = false}) => BoxDecoration(
          color: headRow ? (s.id == 'classic' ? const Color(0xFFF3ECDC) : soft) : (s.zebra && i.isOdd ? Color.alphaBlend(c.withValues(alpha: 0.05), Colors.white) : null),
          border: s.grid ? Border.all(color: lineC, width: 0.5) : Border(bottom: BorderSide(color: lineC, width: 0.5)),
        );
    return Container(
      padding: EdgeInsets.all(f(12)),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(f(10)),
        boxShadow: const [BoxShadow(color: Color(0x1F000000), blurRadius: 10, offset: Offset(0, 3))],
      ),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        head,
        SizedBox(height: f(8)),
        Container(
          decoration: rowDec(0, headRow: true),
          child: Row(children: [
            cell(s.col('date'), bold: true, color: s.id == 'classic' ? null : c),
            cell(s.col('note'), bold: true, color: s.id == 'classic' ? null : c, flex: 3),
            cell(s.col('toMe'), bold: true, color: s.id == 'classic' ? null : c),
            cell(s.col('iOwe'), bold: true, color: s.id == 'classic' ? null : c),
            cell(s.col('run'), bold: true, color: s.id == 'classic' ? null : c),
          ]),
        ),
        for (var i = 0; i < rows.length; i++)
          Container(
            decoration: rowDec(i),
            child: Row(children: [
              cell(rows[i].$1),
              cell(rows[i].$2, flex: 3),
              cell(rows[i].$3, color: kGreen),
              cell(rows[i].$4, color: kRed),
              cell(rows[i].$5, bold: true),
            ]),
          ),
        if (s.words)
          Container(
            margin: EdgeInsets.only(top: f(7)),
            padding: EdgeInsets.symmetric(vertical: f(5)),
            decoration: BoxDecoration(color: const Color(0xFFE8F4EE), borderRadius: BorderRadius.circular(f(5))),
            child: Text(tr('الرصيد: {0} {1} {2}', [tr('عنده لي'), '230', tr('دولار')]), textAlign: TextAlign.center, style: ts(9, bold: true, color: kGreen)),
          ),
        if (s.footer.trim().isNotEmpty) Padding(padding: EdgeInsets.only(top: f(7)), child: Text(s.footer.trim(), textAlign: TextAlign.center, style: ts(7.5, color: c))),
      ]),
    );
  }
}

/// «نماذج الكشوف»: the ready looks and his own; he picks the one his statements go out in.
class StylesScreen extends StatelessWidget {
  const StylesScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final p = Perks.I;
    return Scaffold(
      appBar: AppBar(title: Text(tr('نماذج الكشوف'))),
      body: ListenableBuilder(
        listenable: Listenable.merge([p, Plus.I]),
        builder: (context, _) => ListView(padding: const EdgeInsets.only(bottom: 40), children: [
          const PreviewBanner(),
          GroupCard(children: [
            GroupTile(
              icon: CupertinoIcons.building_2_fill,
              color: kGoldDeep,
              title: tr('شعار محلّك واسمه'),
              subtitle: p.logo == null && p.shopName.isEmpty ? tr('يظهر في أعلى كل كشف كأنه مطبوع فيه') : (p.shopName.isEmpty ? tr('الشعار جاهز') : p.shopName),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [lockMark(context), const SizedBox(width: 4), Icon(uiRtl ? CupertinoIcons.chevron_left : CupertinoIcons.chevron_right, size: 18, color: mutedOf(context))]),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BrandScreen())),
            ),
          ]),
          // first the looks of a printed paper, then those of colour
          _section(context, tr('نماذج مطبوعة'), Perks.printedLooks),
          _section(context, tr('نماذج ملوّنة'), Perks.builtIn),
          if (p.own.isNotEmpty) _section(context, tr('نماذجك'), p.own),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: SoftButton(
              label: tr('صمّم نموذجًا جديدًا'),
              icon: Icons.add_rounded,
              soft: true,
              onTap: () async {
                if (!await needMember(context) || !context.mounted) return;
                final s = Perks.I.makeOwn(Perks.I.current);
                Navigator.of(context).push(MaterialPageRoute(builder: (_) => StyleEditor(style: s)));
              },
            ),
          ),
        ]),
      ),
    );
  }

  Widget _section(BuildContext context, String title, List<StatementStyle> list) {
    final p = Perks.I;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
          child: Text(title, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: mutedOf(context))),
        ),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.0,
          children: [
            for (final s in list)
              _StyleCard(
                s: s,
                on: (Plus.I.member ? p.selected : 'classic') == s.id,
                onTap: () => _open(context, s),
              ),
          ],
        ),
      ]),
    );
  }

  Future<void> _open(BuildContext context, StatementStyle s) async {
    final v = await showGlassMenuFrom<String>(context, [
      MenuItem('use', tr('استعمله في كشوفي'), CupertinoIcons.checkmark_circle),
      MenuItem('see', tr('معاينة'), CupertinoIcons.eye),
      MenuItem('edit', s.builtIn ? tr('عدّل نسخة منه') : tr('تعديل'), CupertinoIcons.paintbrush),
      if (!s.builtIn) MenuItem('del', tr('حذف'), Icons.delete_outline_rounded, kRed),
    ]);
    if (v == null || !context.mounted) return;
    switch (v) {
      case 'see':
        await showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (_) => Padding(
            padding: EdgeInsets.fromLTRB(16, 60, 16, 30 + MediaQuery.of(context).padding.bottom),
            child: Column(mainAxisSize: MainAxisSize.min, children: [StylePreview(s, scale: 1.25)]),
          ),
        );
      case 'use':
        if (s.id != 'classic' && !await needMember(context)) return;
        Perks.I.choose(s.id);
        if (context.mounted) toast(context, tr('تُرسل كشوفك الآن بنموذج «{0}»', [tr(s.name)]));
      case 'edit':
        if (!await needMember(context) || !context.mounted) return;
        final e = s.builtIn ? Perks.I.makeOwn(s) : s;
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => StyleEditor(style: e)));
      case 'del':
        if (await confirm(context, tr('حذف النموذج'), tr('يُحذف «{0}» من نماذجك.', [s.name]), yes: tr('احذف'), danger: true)) Perks.I.remove(s);
    }
  }
}

/// A printed look in small: black on white, the framed title, the full grid, the totals and the balance.
class _PrintedPreview extends StatelessWidget {
  final StatementStyle s;
  final double scale;
  const _PrintedPreview(this.s, {this.scale = 1});
  @override
  Widget build(BuildContext context) {
    final k = s.prt;
    double f(double v) => v * scale;
    final fs = f(k == 2 ? 7.4 : 8.4);
    final shop = Perks.I.shopName.trim().isNotEmpty ? Perks.I.shopName.trim() : Ledger.I.ownerName.trim();
    const grey = Color(0xFFE6E6E6);
    TextStyle st({bool b = false}) => TextStyle(color: Colors.black, fontSize: fs, fontWeight: b ? FontWeight.w800 : FontWeight.w500, height: 1.2);
    Widget cell(String t, {bool b = false, Color? bg}) => Container(
          color: bg,
          padding: EdgeInsets.symmetric(horizontal: f(3), vertical: f(k == 2 ? 2 : 3.5)),
          child: Text(t, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.clip, style: st(b: b)),
        );
    final heads = [if (k == 4) '#', tr('التاريخ'), tr('التفاصيل'), if (k == 5) tr('المبلغ') else ...[tr('عندي له'), tr('عنده لي')], tr('الرصيد')];
    final sample = [
      ('06-11-2024', tr('بضاعة'), 0.0, 2500.0, 2500.0),
      ('12-11-2024', tr('دفعة'), 1000.0, 0.0, 1500.0),
      ('20-11-2024', tr('بضاعة'), 0.0, 740.5, 2240.5),
      if (k == 2) ('27-11-2024', tr('دفعة'), 500.0, 0.0, 1740.5),
    ];
    final rows = <TableRow>[
      TableRow(decoration: const BoxDecoration(color: grey), children: [for (final h in heads) cell(h, b: true)]),
      for (final (i, r) in sample.indexed)
        TableRow(children: [
          if (k == 4) cell('${i + 1}'),
          cell(r.$1),
          cell(r.$2),
          if (k == 5)
            cell(r.$3 > 0 ? '−${money(r.$3)}' : '+${money(r.$4)}')
          else ...[
            cell(r.$3 > 0 ? money(r.$3) : ''),
            cell(r.$4 > 0 ? money(r.$4) : ''),
          ],
          cell(money(r.$5)),
        ]),
      TableRow(children: [
        if (k == 4) cell('', bg: grey),
        cell('', bg: grey),
        cell(tr('إجمالي العمليات'), b: true, bg: grey),
        if (k == 5) cell(money(sample.last.$5), b: true, bg: grey) else ...[
          cell(money(sample.fold(0.0, (a, r) => a + r.$3)), b: true, bg: grey),
          cell(money(sample.fold(0.0, (a, r) => a + r.$4)), b: true, bg: grey),
        ],
        cell('', bg: grey),
      ]),
    ];
    final total = tr('الإجمالي - {0} {1} {2}', [tr('عنده لي'), money(sample.last.$5), curName('USD')]);
    return Container(
      color: Colors.white,
      padding: EdgeInsets.all(f(10)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (k == 3)
          Container(
            margin: EdgeInsets.only(bottom: f(6)),
            padding: EdgeInsets.only(bottom: f(4)),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Colors.black, width: f(1.4)))),
            child: Row(children: [
              if (Perks.I.logo != null) Padding(padding: EdgeInsetsDirectional.only(end: f(6)), child: Image.memory(Perks.I.logo!, height: f(22))),
              Expanded(child: Text(shop.isEmpty ? tr('اسم محلك') : shop, style: st(b: true).copyWith(fontSize: f(10.5)))),
            ]),
          ),
        Container(
          padding: EdgeInsets.symmetric(vertical: f(5)),
          decoration: BoxDecoration(border: Border.all(color: Colors.black, width: f(0.9))),
          child: Text(tr('كشف الحساب # {0}', [tr('محمد')]), textAlign: TextAlign.center, style: st(b: true).copyWith(fontSize: f(10.5))),
        ),
        SizedBox(height: f(6)),
        Table(
          border: TableBorder.all(color: Colors.black, width: f(0.7)),
          columnWidths: {if (k == 4) 0: const FlexColumnWidth(0.5), (k == 4 ? 2 : 1): const FlexColumnWidth(1.6)},
          defaultColumnWidth: const FlexColumnWidth(1.25),
          children: rows,
        ),
        Container(
          margin: EdgeInsets.only(top: f(5)),
          padding: EdgeInsets.symmetric(vertical: f(4), horizontal: f(6)),
          decoration: BoxDecoration(border: Border.all(color: Colors.black, width: f(k == 4 ? 1.4 : 0.7))),
          child: Text(total, textAlign: k == 4 ? TextAlign.center : TextAlign.start, style: st(b: true)),
        ),
        SizedBox(height: f(5)),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('1 / 1', style: st().copyWith(color: Colors.black54)),
          Text(dateText(DateTime.now()), style: st().copyWith(color: Colors.black54)),
        ]),
      ]),
    );
  }
}

class _StyleCard extends StatelessWidget {
  final StatementStyle s;
  final bool on;
  final VoidCallback onTap;
  const _StyleCard({required this.s, required this.on, required this.onTap});
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: on ? toneOf(context) : Colors.transparent, width: 2),
          ),
          child: Column(children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: FittedBox(fit: BoxFit.fitWidth, alignment: Alignment.topCenter, child: SizedBox(width: 260, child: StylePreview(s))),
              ),
            ),
            const SizedBox(height: 6),
            Row(children: [
              if (s.printed)
                Icon(CupertinoIcons.printer, size: 14, color: mutedOf(context))
              else
                Container(width: 12, height: 12, decoration: BoxDecoration(color: Color(s.color), shape: BoxShape.circle)),
              const SizedBox(width: 6),
              Expanded(child: Text(tr(s.name), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5))),
              if (on) Icon(CupertinoIcons.checkmark_circle_fill, size: 18, color: toneOf(context)) else if (s.id != 'classic') lockMark(context),
            ]),
          ]),
        ),
      );
}

/// Designing one look: its name, colour, head, the logo's place, the table, and every word in it.
class StyleEditor extends StatefulWidget {
  final StatementStyle style;
  const StyleEditor({super.key, required this.style});
  @override
  State<StyleEditor> createState() => _StyleEditorState();
}

class _StyleEditorState extends State<StyleEditor> {
  StatementStyle get s => widget.style;
  late final _name = TextEditingController(text: s.name);
  late final _title = TextEditingController(text: s.title);
  late final _footer = TextEditingController(text: s.footer);
  late final Map<String, TextEditingController> _cols = {for (final k in ['date', 'note', 'toMe', 'iOwe', 'run']) k: TextEditingController(text: s.cols[k] ?? '')};

  @override
  void dispose() {
    _name.dispose();
    _title.dispose();
    _footer.dispose();
    for (final c in _cols.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _set(VoidCallback f) {
    setState(f);
    Perks.I.changed();
  }

  Widget _field(TextEditingController c, String hint, void Function(String) on, {IconData? icon}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: TextField(
          controller: c,
          maxLength: 60,
          decoration: InputDecoration(hintText: hint, counterText: '', prefixIcon: icon == null ? null : Icon(icon)),
          onChanged: (v) => _set(() => on(v)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final muted = mutedOf(context);
    Widget label(String t) => Padding(padding: const EdgeInsets.fromLTRB(4, 14, 4, 8), child: Text(t, style: TextStyle(color: muted, fontWeight: FontWeight.w700)));
    return Scaffold(
      appBar: AppBar(title: Text(tr('تصميم النموذج'))),
      body: Column(children: [
        // the preview stays in sight while he changes things
        Container(
          height: 250,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
          child: FittedBox(fit: BoxFit.contain, child: SizedBox(width: 340, child: StylePreview(s))),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 40), children: [
            _field(_name, tr('اسم النموذج'), (v) => s.name = v.trim().isEmpty ? tr('نموذجي') : v.trim(), icon: CupertinoIcons.tag),
            label(tr('اللون')),
            Wrap(spacing: 10, runSpacing: 10, children: [
              for (final c in kStyleColors)
                GestureDetector(
                  onTap: () => _set(() => s.color = c),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: Color(c),
                      shape: BoxShape.circle,
                      border: Border.all(color: s.color == c ? toneOf(context) : Colors.transparent, width: 3),
                    ),
                    child: s.color == c ? const Icon(Icons.check_rounded, color: Colors.white, size: 18) : null,
                  ),
                ),
            ]),
            label(tr('أعلى الكشف')),
            Pills<int>(
                values: const [0, 1, 2, 3],
                selected: s.head,
                scroll: true,
                label: (v) => [tr('إطار'), tr('شريط ملوّن'), tr('خط هادئ'), tr('الشعار في الوسط')][v],
                onChanged: (v) => _set(() => s.head = v)),
            label(tr('مكان الشعار')),
            Pills<int>(
                values: const [0, 1, 2], selected: s.logoAt, label: (v) => [tr('في البداية'), tr('في الوسط'), tr('في النهاية')][v], onChanged: (v) => _set(() => s.logoAt = v)),
            label(tr('الجدول')),
            GroupCard(padding: EdgeInsets.zero, children: [
              GroupTile(icon: CupertinoIcons.square_grid_3x2, title: tr('خطوط الجدول كاملة'), trailing: Switch(value: s.grid, onChanged: (v) => _set(() => s.grid = v))),
              GroupTile(icon: CupertinoIcons.line_horizontal_3, title: tr('تلوين صف وترك صف'), trailing: Switch(value: s.zebra, onChanged: (v) => _set(() => s.zebra = v))),
              GroupTile(icon: CupertinoIcons.text_badge_checkmark, title: tr('الرصيد في مربع تحت الجدول'), trailing: Switch(value: s.words, onChanged: (v) => _set(() => s.words = v))),
            ]),
            label(tr('الكلمات')),
            _field(_title, tr('عنوان الكشف (كشف حساب)'), (v) => s.title = v, icon: CupertinoIcons.textformat),
            _field(_cols['date']!, tr('اسم عمود التاريخ'), (v) => s.cols['date'] = v),
            _field(_cols['note']!, tr('اسم عمود التفاصيل'), (v) => s.cols['note'] = v),
            _field(_cols['toMe']!, tr('اسم عمود «عنده لي»'), (v) => s.cols['toMe'] = v),
            _field(_cols['iOwe']!, tr('اسم عمود «عندي له»'), (v) => s.cols['iOwe'] = v),
            _field(_cols['run']!, tr('اسم عمود الرصيد'), (v) => s.cols['run'] = v),
            _field(_footer, tr('سطر في أسفل الكشف (مثل: شكرًا لتعاملكم معنا)'), (v) => s.footer = v, icon: CupertinoIcons.text_append),
            const SizedBox(height: 14),
            SoftButton(
              label: tr('استعمله في كشوفي'),
              icon: CupertinoIcons.checkmark_circle,
              onTap: () {
                Perks.I.choose(s.id);
                toast(context, tr('تُرسل كشوفك الآن بنموذج «{0}»', [s.name]));
                Navigator.pop(context);
              },
            ),
          ]),
        ),
      ]),
    );
  }
}

// ─────────────────────────────── the shop's logo and name

/// «شعار محلّك واسمه»: the logo (its plain background taken away), the shop's name and a line under it.
class BrandScreen extends StatefulWidget {
  const BrandScreen({super.key});
  @override
  State<BrandScreen> createState() => _BrandScreenState();
}

class _BrandScreenState extends State<BrandScreen> {
  final p = Perks.I;
  late final _shop = TextEditingController(text: p.shopName.isEmpty ? Ledger.I.ownerName : p.shopName);
  late final _line = TextEditingController(text: p.shopLine);
  bool _busy = false;

  @override
  void dispose() {
    _shop.dispose();
    _line.dispose();
    super.dispose();
  }

  int? get _tintColor => switch (p.logoTint) { 1 => p.byId(p.selected).color, 2 => 0xFF111111, _ => null };

  Future<void> _pick() async {
    if (!await needMember(context)) return;
    final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600);
    if (f == null) return;
    final bytes = await f.readAsBytes();
    await _make(bytes);
  }

  Future<void> _make(Uint8List src) async {
    setState(() => _busy = true);
    final r = await prepareLogo(src, tint: _tintColor);
    if (!mounted) return;
    setState(() => _busy = false);
    if (r.png == null) {
      await showDialog(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(tr('لم يُقبل الشعار')),
          content: Text(r.why == 'bg'
              ? tr('ارفع الشعار على خلفية واحدة: بيضاء أو سوداء أو خضراء، بلا صور ولا ألوان أخرى خلفه، ليُزيل التطبيق الخلفية فيظهر الشعار مطبوعًا في الكشف.')
              : tr('تعذّر فتح الصورة. جرّب صورة أخرى.')),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('حسنًا')))],
        ),
      );
      return;
    }
    await p.setLogo(r.png, src: src);
    if (mounted) toast(context, tr('جهز الشعار'));
  }

  @override
  Widget build(BuildContext context) {
    final muted = mutedOf(context);
    return Scaffold(
      appBar: AppBar(title: Text(tr('شعار محلّك واسمه'))),
      body: ListenableBuilder(
        listenable: Listenable.merge([p, Plus.I]),
        builder: (context, _) => ListView(padding: const EdgeInsets.only(bottom: 40), children: [
          const PreviewBanner(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Container(
              height: 170,
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: muted.withValues(alpha: 0.25))),
              alignment: Alignment.center,
              child: _busy
                  ? const CircularProgressIndicator.adaptive()
                  : p.logo == null
                      ? Column(mainAxisSize: MainAxisSize.min, children: [
                          Icon(CupertinoIcons.photo_on_rectangle, size: 40, color: muted),
                          const SizedBox(height: 8),
                          Text(tr('لا شعار بعد'), style: TextStyle(color: muted, fontWeight: FontWeight.w700)),
                        ])
                      : Padding(padding: const EdgeInsets.all(18), child: Image.memory(p.logo!, fit: BoxFit.contain)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 10, 22, 4),
            child: Text(tr('ارفع صورة شعارك على خلفية بيضاء أو سوداء أو خضراء، فيُزيل التطبيق الخلفية وحده، ويظهر الشعار في الكشف كأنه مطبوع فيه.'),
                style: TextStyle(color: muted, fontSize: 13, height: 1.7, fontWeight: FontWeight.w600)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(children: [
              Expanded(child: SoftButton(label: p.logo == null ? tr('اختر الشعار') : tr('غيّر الشعار'), icon: CupertinoIcons.photo, height: 50, onTap: _busy ? null : _pick)),
              if (p.logo != null) ...[
                const SizedBox(width: 10),
                Expanded(child: SoftButton(label: tr('أزل الشعار'), icon: CupertinoIcons.trash, height: 50, color: kRed, onTap: () => p.setLogo(null))),
              ],
            ]),
          ),
          if (p.logo != null) ...[
            Padding(padding: const EdgeInsets.fromLTRB(22, 16, 22, 8), child: Text(tr('لون الشعار'), style: TextStyle(color: muted, fontWeight: FontWeight.w700))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Pills<int>(
                values: const [0, 1, 2],
                selected: p.logoTint,
                label: (v) => [tr('ألوانه كما هي'), tr('بلون الكشف'), tr('أسود')][v],
                onChanged: (v) async {
                  if (!await needMember(context)) return;
                  p.logoTint = v;
                  if (p.logoSrc != null) await _make(p.logoSrc!);
                },
              ),
            ),
          ],
          GroupCard(title: tr('اسم المحل'), children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
              child: TextField(
                controller: _shop,
                maxLength: 50,
                decoration: InputDecoration(hintText: tr('اسم محلّك أو اسمك'), counterText: '', prefixIcon: const Icon(CupertinoIcons.building_2_fill)),
                onChanged: (v) {
                  p.shopName = v;
                  p.changed();
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              child: TextField(
                controller: _line,
                maxLength: 80,
                decoration: InputDecoration(hintText: tr('سطر تحته: الجوال أو العنوان'), counterText: '', prefixIcon: const Icon(CupertinoIcons.phone)),
                onChanged: (v) {
                  p.shopLine = v;
                  p.changed();
                },
              ),
            ),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: FittedBox(fit: BoxFit.contain, child: SizedBox(width: 340, child: StylePreview(p.byId(p.selected)))),
          ),
        ]),
      ),
    );
  }
}

// ─────────────────────────────── sending by itself

/// «الإرسال التلقائي»: how it goes, the iPhone shortcut added once and tried, the words of the two
/// messages, and who it is turned on for.
class AutoSendScreen extends StatelessWidget {
  const AutoSendScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = Sender.I;
    s.load();
    final muted = mutedOf(context);
    return Scaffold(
      appBar: AppBar(title: Text(tr('الإرسال التلقائي'))),
      body: ListenableBuilder(
        listenable: Listenable.merge([s, Plus.I, Ledger.I]),
        builder: (context, _) {
          final on = [for (final a in Ledger.I.accounts) if (a.autoEach || a.autoEvery > 0) a];
          return ListView(padding: const EdgeInsets.only(bottom: 40), children: [
            // what it is, in one card: and for a non-member, how many free messages remain
            Container(
              margin: const EdgeInsets.fromLTRB(16, 6, 16, 6),
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF173B2C), Color(0xFF0F271D)]),
                boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 18, offset: Offset(0, 6))],
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(color: kGold.withValues(alpha: 0.18), shape: BoxShape.circle),
                    child: const Icon(Icons.send_and_archive_rounded, color: Color(0xFFF0CF78)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(tr('رسالة لزبونك وحدها'), style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800))),
                ]),
                const SizedBox(height: 10),
                Text(
                  tr('عند كل قيد جديد، أو تذكيرًا إذا تأخر، من جوالك نفسه فلا تدفع شيئًا. تختار لكل زبون من صفحته: رقمه، وواتساب أو رسالة نصية، ومتى يُرسل.'),
                  style: const TextStyle(color: Color(0xFFE8E2D2), height: 1.7, fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
                if (!Plus.I.member) ...[
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: Plus.freeAuto == 0 ? 1 : (Plus.I.autoUsed / Plus.freeAuto).clamp(0.0, 1.0),
                      minHeight: 7,
                      backgroundColor: Colors.white.withValues(alpha: 0.15),
                      color: Plus.I.autoLeft == 0 ? kRed : const Color(0xFFF0CF78),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    Plus.I.autoLeft == 0
                        ? tr('انتهت رسائلك التلقائية المجانية، اشترك ليستمر الإرسال')
                        : tr('بقي لك {0} رسالة تلقائية مجانية من {1}', [Plus.I.autoLeft, Plus.freeAuto]),
                    style: TextStyle(color: Plus.I.autoLeft == 0 ? const Color(0xFFFF9B8F) : const Color(0xFFF0CF78), fontWeight: FontWeight.w800, fontSize: 13),
                  ),
                ],
              ]),
            ),
            if (Sender.iPhone)
              GroupCard(children: [
                GuideVideo(asset: 'assets/videos/auto_send.mp4', title: tr('شاهد كيف يعمل'), subtitle: tr('تسجيل حقيقي: رقم الزبون، ثم القيد، ثم تصله الرسالة وحدها')),
              ]),
            if (Sender.iPhone)
              GroupCard(title: tr('١. اختصار الآيفون (مرة واحدة)'), children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                  child: Text(
                      tr('بالاختصار تُرسل الرسائل النصية وحدها بلا ضغطة. أما واتساب فيفتح الرسالة جاهزة وتضغط «إرسال»، لأن واتساب لا يسمح لتطبيق أن يرسل عنك.'),
                      style: const TextStyle(height: 1.7, fontWeight: FontWeight.w600, fontSize: 13.5)),
                ),
                // ready made: one press adds it to «الاختصارات»
                if (Plus.shortcutUrl.isNotEmpty)
                  GroupTile(
                    icon: CupertinoIcons.plus_app_fill,
                    color: kGreen,
                    title: tr('أضف الاختصار'),
                    subtitle: tr('اضغط «إضافة اختصار» في الصفحة التي تفتح، ثم ارجع واضغط «جرّب»'),
                    onTap: () async {
                      if (!await needAuto(context)) return;
                      await launchUrl(Uri.parse(Plus.shortcutUrl), mode: LaunchMode.externalApplication);
                    },
                  ),
                Theme(
                  data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    initiallyExpanded: Plus.shortcutUrl.isEmpty,
                    title: Text(Plus.shortcutUrl.isEmpty ? tr('خطوات صنع الاختصار') : tr('إضافة يدوية'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    children: [
                      for (final (i, t) in [
                        tr('افتح تطبيق «الاختصارات» واضغط ＋، وسمِّ الاختصار «{0}» بالضبط.', [Sender.shortcutName]),
                        tr('أضف إجراء «الحصول على قيمة القاموس»، واجعل المفتاح m، والقاموس «مُدخل الاختصار».'),
                        tr('أضف «تكرار مع كل عنصر» على «قيمة القاموس».'),
                        tr('داخل التكرار: «الحصول على قيمة القاموس» بالمفتاح p من «عنصر التكرار»، ثم مرة ثانية بالمفتاح t من «عنصر التكرار».'),
                        tr('أضف «إرسال رسالة»: الرسالة قيمة t، والمستلم قيمة p، وأطفئ «إظهار عند التشغيل».'),
                        tr('ارجع إلى هنا واضغط «جرّب» لتصلك رسالة تجربة.'),
                      ].indexed)
                              ListTile(
                          dense: true,
                          leading: CircleAvatar(radius: 13, backgroundColor: kGold.withValues(alpha: 0.18), child: Text('${i + 1}', style: TextStyle(color: toneOf(context), fontWeight: FontWeight.w800, fontSize: 12.5))),
                          title: Text(t, style: const TextStyle(fontSize: 13.5, height: 1.6, fontWeight: FontWeight.w600)),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
                  child: Row(children: [
                    Expanded(
                      child: SoftButton(
                        label: tr('جرّب'),
                        icon: CupertinoIcons.paperplane,
                        height: 48,
                        onTap: () async {
                          if (!await needAuto(context) || !context.mounted) return;
                          // his number is asked the first time only
                          var n = s.testPhone;
                          if (n.isEmpty) {
                            final got = await askText(context, tr('رقم جوالك'), hint: tr('مثل: 0123456789+'), type: TextInputType.phone);
                            if (got == null || got.trim().isEmpty) return;
                            n = got.trim();
                            await s.keepTestPhone(n);
                          }
                          final ok = await s.viaShortcut([(n, tr('تجربة من دفتر الحسابات: وصلت الرسالة.'))]);
                          if (!ok && context.mounted) toast(context, tr('تعذّر فتح الاختصارات'), bad: true);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SoftButton(
                        label: s.shortcutReady ? tr('مفعّل') : tr('وصلتني الرسالة'),
                        icon: s.shortcutReady ? CupertinoIcons.checkmark_seal_fill : CupertinoIcons.checkmark_alt,
                        height: 48,
                        color: kGreen,
                        onTap: () async {
                          if (!await needAuto(context)) return;
                          s.shortcutReady = !s.shortcutReady;
                          s.save();
                        },
                      ),
                    ),
                  ]),
                ),
                if (s.testPhone.isNotEmpty)
                  GroupTile(
                    icon: CupertinoIcons.phone,
                    title: tr('رقمك للتجربة'),
                    subtitle: s.testPhone,
                    onTap: () async {
                      final n = await askText(context, tr('رقم جوالك'), hint: tr('مثل: 0123456789+'), type: TextInputType.phone, initial: s.testPhone);
                      if (n != null && n.trim().isNotEmpty) {
                        await s.keepTestPhone(n);
                        s.save();
                      }
                    },
                  ),
              ]),
            // shown once the shortcut works
            if (Sender.iPhone && s.shortcutReady)
              GroupCard(title: tr('٢. الإرسال كل يوم والدفتر مغلق (اختياري)'), children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                  child: Text(
                      tr('هذه خطوة اختيارية، وننصح بها. يرسل الآيفون كل يوم في ساعة تختارها تذكيرات من حان موعدهم بالرسائل النصية، كل 5 أيام أو كل شهر كما حددت في صفحة كل زبون، دون أن تفتح الدفتر.'),
                      style: const TextStyle(height: 1.7, fontWeight: FontWeight.w600, fontSize: 13.5)),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
                  child: Text(
                      tr('بدونها لا تُرسل التذكيرات إلا حين تفتح الدفتر، وإن كان الجوال مطفأً في موعدها فقد تتأخر بعض التنبيهات أو تفوتك. ومعها لا يضيع تذكير: يُرسل في أول مرة تعمل فيها الأتمتة، ولا يُرسل شيء مرتين، ولا يظهر أمامك شيء.'),
                      style: const TextStyle(height: 1.7, fontWeight: FontWeight.w800, fontSize: 13.5, color: kRed)),
                ),
                GuideVideo(asset: 'assets/videos/automation.mp4', title: tr('شاهد الخطوات بالفيديو'), subtitle: tr('تسجيل حقيقي، أقل من 30 ثانية')),
                Theme(
                  data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    title: Text(tr('خطوات الأتمتة'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    children: [
                      for (final (i, t) in [
                        tr('افتح «الاختصارات» واضغط «الأتمتة» في الأسفل، ثم ＋.'),
                        tr('اختر «الوقت من اليوم»، مثل 9:00 صباحًا و«يوميًا»، واختر «تشغيل فورًا»، ثم «التالي».'),
                        tr('اضغط «أتمتة فارغة جديدة»، وابحث عن «تشغيل الاختصار»، واختر فيه اختصار «{0}».', [Sender.shortcutName]),
                        tr('اضغط «تم». يرسل كل يوم وحده، ولا يرسل شيئًا إن لم يحن موعد أحد.'),
                        tr('وإن شئت، اصنع أتمتة ثانية بالخطوات نفسها، واختر فيها «الشاحن» بدل الوقت: كلما وصلت الشاحن أُرسل ما فات موعده، ولا يُرسل شيء مرتين.'),
                      ].indexed)
                        ListTile(
                          dense: true,
                          leading: CircleAvatar(radius: 13, backgroundColor: kGold.withValues(alpha: 0.18), child: Text('${i + 1}', style: TextStyle(color: toneOf(context), fontWeight: FontWeight.w800, fontSize: 12.5))),
                          title: Text(t, style: const TextStyle(fontSize: 13.5, height: 1.6, fontWeight: FontWeight.w600)),
                        ),
                    ],
                  ),
                ),
              ]),
            GroupCard(title: tr('الرسائل'), children: [
              GroupTile(
                icon: CupertinoIcons.doc_text,
                title: tr('رسالة القيد الجديد'),
                subtitle: (s.lineText.trim().isEmpty ? Sender.defaultLine : s.lineText).replaceAll('\n', ' '),
                onTap: () => _editText(context, false),
              ),
              GroupTile(
                icon: CupertinoIcons.bell,
                title: tr('رسالة التذكير'),
                subtitle: (s.remindText.trim().isEmpty ? Sender.defaultRemind : s.remindText).replaceAll('\n', ' '),
                onTap: () => _editText(context, true),
              ),
              if (Sender.iPhone)
                GroupTile(
                  icon: CupertinoIcons.clock,
                  title: tr('أرسل التذكيرات المستحقة عند فتح الدفتر'),
                  subtitle: tr('الرسائل النصية بالاختصار، مرة في اليوم'),
                  trailing: Switch(
                    value: s.onOpen,
                    onChanged: (v) {
                      s.onOpen = v;
                      s.save();
                    },
                  ),
                ),
            ]),
            GroupCard(title: tr('مفعّل لـ {0}', [on.length]), children: [
              if (on.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(tr('افتح صفحة أي زبون واضغط «تلقائي».'), style: TextStyle(color: muted, height: 1.6)),
                ),
              for (final a in on)
                GroupTile(
                  icon: a.via == 'sms' ? CupertinoIcons.chat_bubble_text : CupertinoIcons.chat_bubble_2_fill,
                  color: a.via == 'sms' ? null : const Color(0xFF25A35A),
                  title: a.name,
                  subtitle: autoSummary(a),
                  onTap: () => showAutoSheet(context, a),
                ),
            ]),
          ]);
        },
      ),
    );
  }

  Future<void> _editText(BuildContext context, bool remind) async {
    if (!await needAuto(context) || !context.mounted) return;
    final s = Sender.I;
    final c = TextEditingController(text: remind ? (s.remindText.trim().isEmpty ? Sender.defaultRemind : s.remindText) : (s.lineText.trim().isEmpty ? Sender.defaultLine : s.lineText));
    final v = await showDialog<String>(
      context: context,
      builder: (dc) => AlertDialog(
        title: Text(remind ? tr('رسالة التذكير') : tr('رسالة القيد الجديد')),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(controller: c, maxLines: 6, minLines: 4),
          const SizedBox(height: 8),
          Text(tr('يُستبدل: {الاسم} {القيد} {الرصيد} {القيود} {المحل}'), style: TextStyle(fontSize: 12, color: mutedOf(dc))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dc, ''), child: Text(tr('الأصلية'))),
          TextButton(onPressed: () => Navigator.pop(dc, c.text), child: Text(tr('حفظ'))),
        ],
      ),
    );
    c.dispose();
    if (v == null) return;
    if (remind) {
      s.remindText = v;
    } else {
      s.lineText = v;
    }
    s.save();
  }
}

String autoSummary(Account a) {
  final parts = <String>[a.via == 'sms' ? tr('رسالة نصية') : tr('واتساب')];
  if (a.autoEach) parts.add(tr('عند كل قيد'));
  if (a.autoEvery > 0) parts.add(tr('تذكير بعد {0} يومًا من التأخر', [a.autoEvery]));
  if (a.phone.trim().isEmpty) parts.add(tr('بلا رقم'));
  return parts.join(' • ');
}

/// Sending by itself for one person: his number, the way, and when.
Future<void> showAutoSheet(BuildContext c, Account a) => showModalBottomSheet(
      context: c,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _AutoSheet(a),
    );

class _AutoSheet extends StatefulWidget {
  final Account a;
  const _AutoSheet(this.a);
  @override
  State<_AutoSheet> createState() => _AutoSheetState();
}

class _AutoSheetState extends State<_AutoSheet> {
  Account get a => widget.a;
  late final _phone = TextEditingController(text: a.phone);

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _set(VoidCallback f) async {
    if (!await needAuto(context)) return;
    setState(f);
    Ledger.I.touch();
  }

  @override
  Widget build(BuildContext context) {
    final muted = mutedOf(context);
    Widget label(String t) => Padding(padding: const EdgeInsets.fromLTRB(4, 14, 4, 8), child: Text(t, style: TextStyle(color: muted, fontWeight: FontWeight.w700)));
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(tr('الإرسال التلقائي لـ {0}', [a.name]), textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          if (!Plus.I.member) const PreviewBanner(),
          const SizedBox(height: 12),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(hintText: tr('رقم جواله مع رمز الدولة'), helperText: tr('مثال: ‎+967 777 123 456'), prefixIcon: const Icon(Icons.phone_rounded)),
            onChanged: (v) {
              a.phone = v.trim();
              Ledger.I.touch();
            },
          ),
          label(tr('يُرسل عبر')),
          Pills<String>(values: const ['wa', 'sms'], selected: a.via, label: (v) => v == 'wa' ? tr('واتساب') : tr('رسالة نصية'), onChanged: (v) => _set(() => a.via = v)),
          const SizedBox(height: 10),
          GroupCard(padding: EdgeInsets.zero, children: [
            GroupTile(
              icon: CupertinoIcons.plus_bubble,
              title: tr('أرسل عند كل قيد جديد'),
              subtitle: tr('المبلغ الجديد والرصيد بعده'),
              trailing: Switch(value: a.autoEach, onChanged: (v) => _set(() => a.autoEach = v)),
            ),
          ]),
          label(tr('تذكير إذا تأخر')),
          Pills<int>(
            values: const [0, 7, 14, 30],
            selected: a.autoEvery,
            label: (v) => switch (v) { 0 => tr('لا'), 7 => tr('أسبوع'), 14 => tr('أسبوعين'), _ => tr('شهر') },
            onChanged: (v) => _set(() => a.autoEvery = v),
          ),
          const SizedBox(height: 18),
          SoftButton(
            label: tr('أرسل الآن'),
            icon: CupertinoIcons.paperplane_fill,
            onTap: () async {
              if (!await needAuto(context)) return;
              if (a.phone.trim().isEmpty) {
                if (context.mounted) toast(context, tr('اكتب رقم جواله أولًا'), bad: true);
                return;
              }
              await Sender.I.load();
              final owed = Ledger.I.mainBalance(a).$2 > 0;
              final ok = await Sender.I.sendTo(a, Sender.I.words(a, remind: owed));
              if (!ok && context.mounted) toast(context, tr('تعذّر الإرسال'), bad: true);
            },
          ),
        ]),
      ),
    );
  }
}

/// The reminders that are due by themselves, waiting for his tap (WhatsApp, or text without the shortcut).
class DueSendsCard extends StatelessWidget {
  const DueSendsCard({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([Ledger.I, Plus.I, Sender.I]),
        builder: (context, _) {
          if (!Plus.I.member) return const SizedBox.shrink();
          final due = Sender.I.due();
          if (due.isEmpty) return const SizedBox.shrink();
          return GroupCard(title: tr('تذكيرات جاهزة للإرسال ({0})', [due.length]), children: [
            for (final a in due)
              GroupTile(
                icon: a.via == 'sms' ? CupertinoIcons.chat_bubble_text : CupertinoIcons.chat_bubble_2_fill,
                color: a.via == 'sms' ? null : const Color(0xFF25A35A),
                title: a.name,
                subtitle: autoSummary(a),
                trailing: TextButton(
                  onPressed: () async {
                    await Sender.I.load();
                    await Sender.I.sendTo(a, Sender.I.words(a, remind: true));
                  },
                  child: Text(tr('أرسل')),
                ),
              ),
          ]);
        },
      );
}

/// A short film that shows the way (made for the iPhone), played in a sheet.
class GuideVideo extends StatelessWidget {
  final String asset, title, subtitle;
  const GuideVideo({super.key, required this.asset, required this.title, required this.subtitle});
  @override
  Widget build(BuildContext context) => GroupTile(
        icon: CupertinoIcons.play_rectangle_fill,
        color: const Color(0xFFB8892C),
        title: title,
        subtitle: subtitle,
        onTap: () => showDialog(context: context, builder: (_) => _VideoSheet(asset)),
      );
}

class _VideoSheet extends StatefulWidget {
  final String asset;
  const _VideoSheet(this.asset);
  @override
  State<_VideoSheet> createState() => _VideoSheetState();
}

class _VideoSheetState extends State<_VideoSheet> {
  late final VideoPlayerController _c = VideoPlayerController.asset(widget.asset);
  @override
  void initState() {
    super.initState();
    _c.initialize().then((_) {
      if (!mounted) return;
      setState(() {});
      _c.play();
    });
    _c.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 28),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        clipBehavior: Clip.antiAlias,
        child: Stack(children: [
          GestureDetector(
            onTap: () => _c.value.isPlaying ? _c.pause() : _c.play(),
            child: _c.value.isInitialized
                ? AspectRatio(aspectRatio: _c.value.aspectRatio, child: VideoPlayer(_c))
                : const AspectRatio(aspectRatio: 9 / 16, child: Center(child: CircularProgressIndicator())),
          ),
          if (_c.value.isInitialized && !_c.value.isPlaying)
            Positioned.fill(
              child: IgnorePointer(child: Center(child: Icon(CupertinoIcons.play_circle_fill, size: 76, color: Colors.white.withValues(alpha: 0.9)))),
            ),
          Positioned(
            top: 8,
            left: 8,
            child: IconButton(icon: const Icon(CupertinoIcons.xmark_circle_fill, color: Colors.white70, size: 30), onPressed: () => Navigator.pop(context)),
          ),
          if (_c.value.isInitialized)
            Positioned(left: 0, right: 0, bottom: 0, child: VideoProgressIndicator(_c, allowScrubbing: true, colors: const VideoProgressColors(playedColor: Color(0xFFF0CF78)))),
        ]),
      );
}
