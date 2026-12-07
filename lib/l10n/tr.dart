import 'package:flutter/widgets.dart';

import '../data/ledger.dart';

part 'strings.dart';

/// The languages of the app: code, its own name, and whether it is written right to left.
const kLangs = <(String, String, bool)>[
  ('ar', 'العربية', true),
  ('en', 'English', false),
  ('ur', 'اردو', true),
  ('hi', 'हिन्दी', false),
  ('bn', 'বাংলা', false),
  ('zh', '中文', false),
  ('tr', 'Türkçe', false),
  ('fr', 'Français', false),
  ('id', 'Bahasa Indonesia', false),
];

bool get uiRtl => kLangs.firstWhere((l) => l.$1 == Ledger.I.lang, orElse: () => kLangs.first).$3;
TextDirection get uiDir => uiRtl ? TextDirection.rtl : TextDirection.ltr;

/// When set, [tr] writes in this language instead of the chosen one (used for PDF files,
/// whose fonts carry Arabic and Latin letters only).
String? trLangOverride;

/// The words of the interface in the chosen language; Arabic is the key and the default.
/// {0}, {1}… in the text are filled from [args].
String tr(String ar, [List<Object?>? args]) {
  final lang = trLangOverride ?? Ledger.I.lang;
  var out = ar;
  if (lang != 'ar') {
    final row = _t[ar];
    final i = kLangs.indexWhere((l) => l.$1 == lang) - 1;
    if (row != null && i >= 0 && i < row.length && row[i].isNotEmpty) out = row[i];
  }
  if (args != null) {
    for (var k = 0; k < args.length; k++) {
      final v = args[k];
      out = out.replaceAll('{$k}', v is String ? curName(v) : '${v ?? ''}');
    }
  }
  return out;
}

/// Currency names are kept in Arabic inside the book; this shows them in the chosen language.
String curName(String c) {
  final lang = trLangOverride ?? Ledger.I.lang;
  if (lang == 'ar') return c;
  final row = _cur[c];
  if (row == null) return c;
  final i = kLangs.indexWhere((l) => l.$1 == lang) - 1;
  return (i >= 0 && i < row.length) ? row[i] : c;
}

// English, Urdu, Hindi, Bengali, Chinese, Turkish, French, Indonesian.
const Map<String, List<String>> _cur = {
  'دولار': ['Dollar', 'ڈالر', 'डॉलर', 'ডলার', '美元', 'Dolar', 'Dollar', 'Dolar'],
  'ريال سعودي': ['Saudi riyal', 'سعودی ریال', 'सऊदी रियाल', 'সৌদি রিয়াল', '沙特里亚尔', 'Suudi riyali', 'Riyal saoudien', 'Riyal Saudi'],
  'سعودي': ['Saudi riyal', 'سعودی ریال', 'सऊदी रियाल', 'সৌদি রিয়াল', '沙特里亚尔', 'Suudi riyali', 'Riyal saoudien', 'Riyal Saudi'],
  'ريال يمني': ['Yemeni rial', 'یمنی ریال', 'यमनी रियाल', 'ইয়েমেনি রিয়াল', '也门里亚尔', 'Yemen riyali', 'Rial yéménite', 'Rial Yaman'],
  'يمني': ['Yemeni rial', 'یمنی ریال', 'यमनी रियाल', 'ইয়েমেনি রিয়াল', '也门里亚尔', 'Yemen riyali', 'Rial yéménite', 'Rial Yaman'],
  'محلي': ['Local', 'مقامی', 'स्थानीय', 'স্থানীয়', '本地', 'Yerel', 'Locale', 'Lokal'],
  'درهم': ['Dirham', 'درہم', 'दिरहम', 'দিরহাম', '迪拉姆', 'Dirhem', 'Dirham', 'Dirham'],
  'درهم إماراتي': ['UAE dirham', 'اماراتی درہم', 'यूएई दिरहम', 'আমিরাতি দিরহাম', '阿联酋迪拉姆', 'BAE dirhemi', 'Dirham émirati', 'Dirham UEA'],
  'جنيه': ['Pound', 'پاؤنڈ', 'पाउंड', 'পাউন্ড', '镑', 'Pound', 'Livre', 'Pound'],
  'جنيه مصري': ['Egyptian pound', 'مصری پاؤنڈ', 'मिस्री पाउंड', 'মিশরীয় পাউন্ড', '埃及镑', 'Mısır lirası', 'Livre égyptienne', 'Pound Mesir'],
  'يورو': ['Euro', 'یورو', 'यूरो', 'ইউরো', '欧元', 'Euro', 'Euro', 'Euro'],
  'دينار': ['Dinar', 'دینار', 'दीनार', 'দিনার', '第纳尔', 'Dinar', 'Dinar', 'Dinar'],
  'دينار كويتي': ['Kuwaiti dinar', 'کویتی دینار', 'कुवैती दीनार', 'কুয়েতি দিনার', '科威特第纳尔', 'Kuveyt dinarı', 'Dinar koweïtien', 'Dinar Kuwait'],
  'دينار أردني': ['Jordanian dinar', 'اردنی دینار', 'जॉर्डनी दीनार', 'জর্ডানি দিনার', '约旦第纳尔', 'Ürdün dinarı', 'Dinar jordanien', 'Dinar Yordania'],
  'ريال قطري': ['Qatari riyal', 'قطری ریال', 'क़तरी रियाल', 'কাতারি রিয়াল', '卡塔尔里亚尔', 'Katar riyali', 'Riyal qatari', 'Riyal Qatar'],
  'ريال عماني': ['Omani rial', 'عمانی ریال', 'ओमानी रियाल', 'ওমানি রিয়াল', '阿曼里亚尔', 'Umman riyali', 'Rial omanais', 'Rial Oman'],
  'دينار بحريني': ['Bahraini dinar', 'بحرینی دینار', 'बहरीनी दीनार', 'বাহরাইনি দিনার', '巴林第纳尔', 'Bahreyn dinarı', 'Dinar bahreïni', 'Dinar Bahrain'],
  'ليرة تركية': ['Turkish lira', 'ترک لیرا', 'तुर्की लीरा', 'তুর্কি লিরা', '土耳其里拉', 'Türk lirası', 'Livre turque', 'Lira Turki'],
  'جنيه إسترليني': ['Pound sterling', 'برطانوی پاؤنڈ', 'ब्रिटिश पाउंड', 'ব্রিটিশ পাউন্ড', '英镑', 'İngiliz sterlini', 'Livre sterling', 'Pound sterling'],
  'دولار كندي': ['Canadian dollar', 'کینیڈین ڈالر', 'कनाडाई डॉलर', 'কানাডিয়ান ডলার', '加元', 'Kanada doları', 'Dollar canadien', 'Dolar Kanada'],
  'روبية': ['Rupee', 'روپیہ', 'रुपया', 'রুপি', '卢比', 'Rupi', 'Roupie', 'Rupee'],
};
