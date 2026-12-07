import 'package:flutter/widgets.dart';

import '../data/ledger.dart';

/// The languages of the app: code, its own name, and whether it is written right to left.
const kLangs = <(String, String, bool)>[
  ('ar', 'العربية', true),
  ('en', 'English', false),
  ('ur', 'اردو', true),
  ('bn', 'বাংলা', false),
  ('zh', '中文', false),
  ('tr', 'Türkçe', false),
  ('fr', 'Français', false),
  ('id', 'Bahasa Indonesia', false),
];

bool get uiRtl => kLangs.firstWhere((l) => l.$1 == Ledger.I.lang, orElse: () => kLangs.first).$3;
TextDirection get uiDir => uiRtl ? TextDirection.rtl : TextDirection.ltr;

/// The words of the interface in the chosen language; Arabic is the key and the default.
String tr(String ar) {
  final lang = Ledger.I.lang;
  if (lang == 'ar') return ar;
  final row = _t[ar];
  if (row == null) return ar;
  final i = kLangs.indexWhere((l) => l.$1 == lang) - 1;
  return (i >= 0 && i < row.length && row[i].isNotEmpty) ? row[i] : ar;
}

// Each row: English, Urdu, Bengali, Chinese, Turkish, French, Indonesian.
const Map<String, List<String>> _t = {
  'الحسابات': ['Accounts', 'کھاتے', 'হিসাব', '账户', 'Hesaplar', 'Comptes', 'Akun'],
  'التقارير': ['Reports', 'رپورٹس', 'রিপোর্ট', '报表', 'Raporlar', 'Rapports', 'Laporan'],
  'التنبيهات': ['Reminders', 'یاد دہانیاں', 'রিমাইন্ডার', '提醒', 'Hatırlatıcılar', 'Rappels', 'Pengingat'],
  'الإعدادات': ['Settings', 'ترتیبات', 'সেটিংস', '设置', 'Ayarlar', 'Réglages', 'Pengaturan'],
  'قيد جديد': ['New entry', 'نیا اندراج', 'নতুন এন্ট্রি', '新记录', 'Yeni kayıt', 'Nouvelle écriture', 'Catatan baru'],
  'عنده لي': ['He owes me', 'اس کے ذمے میرا', 'সে আমার কাছে ঋণী', '他欠我', 'Bana borçlu', 'Il me doit', 'Dia berutang padaku'],
  'عندي له': ['I owe him', 'میرے ذمے اس کا', 'আমি তার কাছে ঋণী', '我欠他', 'Ona borçluyum', 'Je lui dois', 'Aku berutang padanya'],
  'الكل': ['All', 'سب', 'সব', '全部', 'Tümü', 'Tout', 'Semua'],
  'بحث': ['Search', 'تلاش', 'খুঁজুন', '搜索', 'Ara', 'Rechercher', 'Cari'],
  'اكتب كما تتكلم': ['Write as you speak', 'جیسے بولتے ہیں لکھیں', 'যেভাবে বলেন লিখুন', '像说话一样写', 'Konuştuğun gibi yaz', 'Écrivez comme vous parlez', 'Tulis seperti bicara'],
  'المزيد': ['More', 'مزید', 'আরও', '更多', 'Daha fazla', 'Plus', 'Lainnya'],
  'حساب جديد': ['New account', 'نیا کھاتہ', 'নতুন হিসাব', '新账户', 'Yeni hesap', 'Nouveau compte', 'Akun baru'],
  'تحويل بين حسابين': ['Transfer between accounts', 'کھاتوں میں منتقلی', 'হিসাবের মধ্যে স্থানান্তর', '账户间转账', 'Hesaplar arası transfer', 'Transfert entre comptes', 'Transfer antar akun'],
  'المجموعات': ['Groups', 'گروپ', 'গ্রুপ', '分组', 'Gruplar', 'Groupes', 'Grup'],
  'الصافي': ['Net', 'خالص', 'নিট', '净额', 'Net', 'Net', 'Bersih'],
  'لك': ['for you', 'آپ کا', 'আপনার পাওনা', '应收', 'alacak', 'pour vous', 'untukmu'],
  'عليك': ['on you', 'آپ پر', 'আপনার দেনা', '应付', 'borç', 'à payer', 'utangmu'],
  'خالص': ['Settled', 'برابر', 'পরিশোধিত', '已结清', 'Kapalı', 'Soldé', 'Lunas'],
  'كشف الحساب': ['Statement', 'کھاتے کا گوشوارہ', 'হিসাব বিবরণী', '对账单', 'Hesap dökümü', 'Relevé', 'Mutasi akun'],
  'حفظ': ['Save', 'محفوظ کریں', 'সংরক্ষণ', '保存', 'Kaydet', 'Enregistrer', 'Simpan'],
  'حفظ وكتابة قيد آخر': ['Save and add another', 'محفوظ کر کے اور لکھیں', 'সংরক্ষণ করে আরেকটি', '保存并新建', 'Kaydet ve yeni ekle', 'Enregistrer et ajouter', 'Simpan dan tambah lagi'],
  'اسم الحساب': ['Account name', 'کھاتے کا نام', 'হিসাবের নাম', '账户名', 'Hesap adı', 'Nom du compte', 'Nama akun'],
  'التفاصيل (اختياري)': ['Details (optional)', 'تفصیل (اختیاری)', 'বিবরণ (ঐচ্ছিক)', '备注（可选）', 'Açıklama (isteğe bağlı)', 'Détails (facultatif)', 'Keterangan (opsional)'],
  'تعديل القيد': ['Edit entry', 'اندراج میں ترمیم', 'এন্ট্রি সম্পাদনা', '编辑记录', 'Kaydı düzenle', 'Modifier', 'Ubah catatan'],
  'حفظ التعديل': ['Save changes', 'ترمیم محفوظ کریں', 'পরিবর্তন সংরক্ষণ', '保存修改', 'Değişiklikleri kaydet', 'Enregistrer', 'Simpan perubahan'],
  'الإجمالي': ['Totals', 'کل', 'মোট', '总计', 'Toplam', 'Totaux', 'Total'],
  'شهريًا': ['Monthly', 'ماہانہ', 'মাসিক', '按月', 'Aylık', 'Mensuel', 'Bulanan'],
  'الحركة': ['Activity', 'لین دین', 'লেনদেন', '流水', 'Hareketler', 'Mouvements', 'Mutasi'],
  'المظهر': ['Appearance', 'ظاہری شکل', 'চেহারা', '外观', 'Görünüm', 'Apparence', 'Tampilan'],
  'حسب الجهاز': ['System', 'آلے کے مطابق', 'ডিভাইস অনুযায়ী', '跟随系统', 'Sistem', 'Système', 'Sistem'],
  'فاتح': ['Light', 'روشن', 'হালকা', '浅色', 'Açık', 'Clair', 'Terang'],
  'ليلي': ['Dark', 'رات', 'গাঢ়', '深色', 'Koyu', 'Sombre', 'Gelap'],
  'اللغة': ['Language', 'زبان', 'ভাষা', '语言', 'Dil', 'Langue', 'Bahasa'],
  'الدفتر': ['The book', 'کھاتہ بک', 'খাতা', '账本', 'Defter', 'Le registre', 'Buku'],
  'العملات': ['Currencies', 'کرنسیاں', 'মুদ্রা', '货币', 'Para birimleri', 'Devises', 'Mata uang'],
  'سعر صرف اليوم': ["Today's exchange rate", 'آج کا ریٹ', 'আজকের বিনিময় হার', '今日汇率', 'Bugünkü kur', 'Taux du jour', 'Kurs hari ini'],
  'الأمان': ['Security', 'حفاظت', 'নিরাপত্তা', '安全', 'Güvenlik', 'Sécurité', 'Keamanan'],
  'قفل بالبصمة': ['Fingerprint lock', 'فنگر پرنٹ لاک', 'আঙুলের ছাপ লক', '指纹锁', 'Parmak izi kilidi', 'Verrou biométrique', 'Kunci sidik jari'],
  'النسخ الاحتياطي': ['Backup', 'بیک اپ', 'ব্যাকআপ', '备份', 'Yedekleme', 'Sauvegarde', 'Cadangan'],
  'حفظ نسخة احتياطية': ['Save a backup', 'بیک اپ محفوظ کریں', 'ব্যাকআপ সংরক্ষণ', '保存备份', 'Yedek al', 'Sauvegarder', 'Simpan cadangan'],
  'استرجاع نسخة': ['Restore a backup', 'بیک اپ بحال کریں', 'ব্যাকআপ পুনরুদ্ধার', '恢复备份', 'Yedeği geri yükle', 'Restaurer', 'Pulihkan cadangan'],
  'النسخ التلقائية': ['Automatic copies', 'خودکار نقول', 'স্বয়ংক্রিয় কপি', '自动副本', 'Otomatik kopyalar', 'Copies automatiques', 'Salinan otomatis'],
  'عن التطبيق': ['About', 'ایپ کے بارے میں', 'অ্যাপ সম্পর্কে', '关于', 'Hakkında', 'À propos', 'Tentang'],
  'تواصل مع المطوّر': ['Contact the developer', 'ڈیولپر سے رابطہ', 'ডেভেলপারের সাথে যোগাযোগ', '联系开发者', 'Geliştiriciyle iletişim', 'Contacter le développeur', 'Hubungi pengembang'],
  'الإصدار': ['Version', 'ورژن', 'সংস্করণ', '版本', 'Sürüm', 'Version', 'Versi'],
  'شرح التطبيق': ['App tour', 'ایپ کا تعارف', 'অ্যাপ পরিচিতি', '使用介绍', 'Uygulama turu', "Visite de l'app", 'Tur aplikasi'],
  'مسح كل البيانات': ['Erase all data', 'سارا ڈیٹا مٹائیں', 'সব ডেটা মুছুন', '清除所有数据', 'Tüm verileri sil', 'Tout effacer', 'Hapus semua data'],
  'التالي': ['Next', 'اگلا', 'পরবর্তী', '下一步', 'İleri', 'Suivant', 'Lanjut'],
  'ابدأ': ['Start', 'شروع کریں', 'শুরু করুন', '开始', 'Başla', 'Commencer', 'Mulai'],
  'تخطّي': ['Skip', 'چھوڑیں', 'এড়িয়ে যান', '跳过', 'Atla', 'Passer', 'Lewati'],
  'دفتر الحسابات الذكي': ['Smart Ledger', 'سمارٹ کھاتہ بک', 'স্মার্ট খাতা', '智能账本', 'Akıllı Defter', 'Registre intelligent', 'Buku Kas Pintar'],
  'دفترك فارغ': ['Your book is empty', 'آپ کا کھاتہ خالی ہے', 'আপনার খাতা খালি', '账本是空的', 'Defteriniz boş', 'Votre registre est vide', 'Bukumu masih kosong'],
  'ابحث باسم الحساب أو رقمه': ['Search by name or number', 'نام یا نمبر سے تلاش', 'নাম বা নম্বর দিয়ে খুঁজুন', '按名称或号码搜索', 'Ad veya numara ile ara', 'Rechercher par nom ou numéro', 'Cari nama atau nomor'],
  'المجموع بعملة واحدة': ['Total in one currency', 'ایک کرنسی میں کل', 'এক মুদ্রায় মোট', '按一种货币合计', 'Tek para biriminde toplam', 'Total en une devise', 'Total dalam satu mata uang'],
  'الحسابات المغلقة': ['Closed accounts', 'بند کھاتے', 'বন্ধ হিসাব', '已关闭账户', 'Kapalı hesaplar', 'Comptes clôturés', 'Akun ditutup'],
  'الحساب خالص': ['Settled', 'حساب برابر ہے', 'হিসাব পরিশোধিত', '已结清', 'Hesap kapalı', 'Compte soldé', 'Akun lunas'],
  'الأقساط': ['Instalments', 'اقساط', 'কিস্তি', '分期', 'Taksitler', 'Échéances', 'Cicilan'],
  'تقسيط': ['Instalments', 'قسطیں', 'কিস্তি', '分期', 'Taksit', 'Échelonner', 'Cicil'],
  'فات موعدها': ['Overdue', 'وقت گزر گیا', 'সময় পেরিয়েছে', '已逾期', 'Gecikmiş', 'En retard', 'Terlambat'],
  'اليوم': ['Today', 'آج', 'আজ', '今天', 'Bugün', "Aujourd'hui", 'Hari ini'],
  'القادمة': ['Upcoming', 'آنے والی', 'আসন্ন', '即将到来', 'Yaklaşan', 'À venir', 'Mendatang'],
  'تمّت': ['Done', 'مکمل', 'সম্পন্ন', '已完成', 'Tamamlandı', 'Terminé', 'Selesai'],
  'لا تنبيهات': ['No reminders', 'کوئی یاد دہانی نہیں', 'কোনো রিমাইন্ডার নেই', '没有提醒', 'Hatırlatıcı yok', 'Aucun rappel', 'Tidak ada pengingat'],
  'هذا الشهر': ['This month', 'اس مہینے', 'এই মাস', '本月', 'Bu ay', 'Ce mois', 'Bulan ini'],
  '3 أشهر': ['3 months', '3 مہینے', '৩ মাস', '3个月', '3 ay', '3 mois', '3 bulan'],
  'هذه السنة': ['This year', 'اس سال', 'এই বছর', '今年', 'Bu yıl', 'Cette année', 'Tahun ini'],
  'واتساب': ['WhatsApp', 'واٹس ایپ', 'হোয়াটসঅ্যাপ', 'WhatsApp', 'WhatsApp', 'WhatsApp', 'WhatsApp'],
  'ذكّره': ['Remind', 'یاد دلائیں', 'মনে করান', '提醒他', 'Hatırlat', 'Rappeler', 'Ingatkan'],
  'تنبيه': ['Reminder', 'یاد دہانی', 'রিমাইন্ডার', '提醒', 'Hatırlatma', 'Rappel', 'Pengingat'],
  'تحويل': ['Transfer', 'منتقلی', 'স্থানান্তর', '转账', 'Transfer', 'Transfert', 'Transfer'],
  'اتصال': ['Call', 'کال', 'কল', '通话', 'Ara', 'Appeler', 'Telepon'],
  'المبلغ': ['Amount', 'رقم', 'পরিমাণ', '金额', 'Tutar', 'Montant', 'Jumlah'],
  'التاريخ': ['Date', 'تاریخ', 'তারিখ', '日期', 'Tarih', 'Date', 'Tanggal'],
  'إلغاء': ['Cancel', 'منسوخ', 'বাতিল', '取消', 'İptal', 'Annuler', 'Batal'],
  'نعم': ['Yes', 'ہاں', 'হ্যাঁ', '是', 'Evet', 'Oui', 'Ya'],
  'احذف': ['Delete', 'حذف کریں', 'মুছুন', '删除', 'Sil', 'Supprimer', 'Hapus'],
  'تعديل الحساب': ['Edit account', 'کھاتہ میں ترمیم', 'হিসাব সম্পাদনা', '编辑账户', 'Hesabı düzenle', 'Modifier le compte', 'Ubah akun'],
};
