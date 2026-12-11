import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/ledger.dart';
import '../l10n/tr.dart';
import 'kit.dart';

/// What each button is for: shown small when a finger is held on it.
const kAbout = <String, String>{
  'واتساب': 'يرسل كشف هذا الحساب إلى صاحبه بواتساب',
  'PDF': 'يصنع كشف الحساب ملف PDF لتشاركه أو تطبعه',
  'ذكّره': 'رسالة تذكير لطيفة بالدين: بواتساب أو رسالة نصية أو اتصال',
  'تنبيه': 'تنبيه لك أنت في يوم تختاره، مثل موعد السداد',
  'تحويل': 'ينقل مبلغًا من هذا الحساب إلى حساب آخر',
  'تلقائي': 'رسائل تُرسل للزبون وحدها: مع كل قيد أو إذا تأخر',
  'عنده لي': 'قيد جديد: مبلغ عليه لك (دين له عندك أن يسدده)',
  'عندي له': 'قيد جديد: مبلغ عليك له، أو سداد منه',
  'سجل التغييرات': 'كل ما أُضيف أو عُدّل أو حُذف في هذا الحساب، وتسترجع المحذوف منه',
  'جدول إكسل': 'يخرج قيود الحساب ملف جدول يفتح في إكسل',
  'نموذج الكشف': 'شكل كشف الحساب عند الطباعة والمشاركة',
  'مشاركة نصًّا': 'يرسل الكشف كلامًا مكتوبًا بأي تطبيق',
  'رسالة نصية': 'يرسل الكشف برسالة نصية عادية',
  'إغلاق الرصيد (تصفير)': 'يكتب قيدًا يجعل الرصيد صفرًا حين تتصافيان',
  'تقسيط المبلغ': 'يقسم الدين على أشهر، مع تنبيه لكل قسط',
  'سقف الحساب': 'أكبر دين تسمح به لهذا الزبون، وتُنبَّه إذا تجاوزه',
  'مصادقة على الرصيد': 'يرسل للزبون رابطًا يقرّ فيه برصيده أو يعترض، أو تسجّل موافقته أمامك',
  'طالبه بالسداد': 'يرسل له مطالبة، ويرسل هو صورة الحوالة مرة واحدة',
  'دمج مع حساب آخر': 'يجمع هذا الحساب مع حساب آخر لنفس الشخص',
  'حذف الحساب': 'يحذف الحساب وكل قيوده',
  'تعديل': 'يغيّر هذا القيد',
  'حذف': 'يحذف هذا القيد، ويبقى في سجل التغييرات',
  'تكرار القيد اليوم': 'يكتب قيدًا مثله بتاريخ اليوم',
  'صورة الإيصال': 'يرفق صورة إيصال بهذا القيد',
  'حساب جديد': 'يفتح حسابًا لشخص جديد',
  'المجموعات': 'ترتيب الحسابات في مجموعات، مثل الموردين والعائلة',
  'تحويل بين حسابين': 'ينقل مبلغًا من حساب إلى حساب',
  'تقرير إجمالي المبالغ (PDF)': 'ملف فيه رصيد كل حساب في سطر',
  'تقرير تفاصيل كل المبالغ (PDF)': 'ملف فيه كل الحسابات بكل قيودها',
  'دخل': 'يسجّل مالًا دخل عليك: مبيعات أو راتب أو غيره',
  'مصروف': 'يسجّل مالًا صرفته: إيجار أو كهرباء أو غيره',
  'الحسابات': 'كل الأشخاص وأرصدتهم',
  'التقارير': 'مجموع ما لك وما عليك، ومقارنة الأشهر',
  'التنبيهات': 'تنبيهاتك، واعتراضات الزبائن وصور السداد',
  'الصندوق': 'مصاريفك ودخلك، منفصلة عن ديون الناس',
  'الإعدادات': 'حسابك والمظهر واللغة والنسخ',
  'وضع التاجر': 'يُظهر أشياء المحل: طرق الدفع والمطالبة بالسداد وإشعار الزبون',
  'طرق الدفع': 'البنوك والمحافظ التي تستلم بها، يراها الزبون في رابطه',
  'جرس هذا الزبون': 'مضاء: تصلك تنبيهاته. مطفأ: لا يصلك منه تنبيه، وردّه يبقى محفوظًا',
  'قيد جديد': 'يكتب قيدًا جديدًا. واضغط مطوّلًا لتكتب كما تتكلم',
};

String _aboutLang = '';
final Map<String, String> _aboutBy = {};

/// The explanation of the button that shows this (already translated) label, or null.
String? aboutOf(String label) {
  final lg = Ledger.I.lang;
  if (_aboutLang != lg) {
    _aboutLang = lg;
    _aboutBy
      ..clear()
      ..addEntries(kAbout.entries.map((e) => MapEntry(tr(e.key), e.value)));
  }
  final a = _aboutBy[label];
  return a == null ? null : tr(a);
}

OverlayEntry? _exEntry;

/// Shows the small explanation for a few seconds, in the middle of the lower part of the screen.
void explain(BuildContext c, String? text) {
  if (text == null || text.isEmpty) return;
  final overlay = Overlay.maybeOf(c, rootOverlay: true);
  if (overlay == null) return;
  HapticFeedback.mediumImpact();
  _exEntry?.remove();
  final dark = isDark(c);
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (ctx) => Positioned(
      left: 28,
      right: 28,
      bottom: MediaQuery.of(ctx).padding.bottom + 110,
      child: IgnorePointer(
        child: Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 200),
            builder: (_, v, child) => Opacity(opacity: v, child: Transform.scale(scale: 0.92 + 0.08 * v, child: child)),
            child: Material(
              color: Colors.transparent,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                decoration: BoxDecoration(
                  color: dark ? const Color(0xF22A2620) : const Color(0xF21F1B14),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 18, offset: const Offset(0, 6))],
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.lightbulb_rounded, color: kGoldLight, size: 18),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(text,
                        textDirection: uiDir,
                        style: const TextStyle(fontFamily: 'Tajawal', color: Colors.white, fontSize: 13.5, height: 1.5, fontWeight: FontWeight.w700, decoration: TextDecoration.none)),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  _exEntry = entry;
  overlay.insert(entry);
  Future.delayed(const Duration(milliseconds: 3600), () {
    if (_exEntry == entry) {
      entry.remove();
      _exEntry = null;
    }
  });
}
