/// The banks and wallets a shop may take money by, country by country. (Arabic name, other name).
/// The list in the developer's panel adds to it without a new app.
class PayCountry {
  final String code, ar, en;
  final List<(String, String)> ways;
  const PayCountry(this.code, this.ar, this.en, this.ways);
}

const kPayCountries = <PayCountry>[
  PayCountry('YE', 'اليمن', 'Yemen', [
    ('بنك الكريمي', 'Al-Kuraimi Bank'),
    ('القطيبي', 'Al-Qutaibi'),
    ('جيب', 'Jaib'),
    ('جوالي', 'Jawali'),
    ('ون كاش', 'ONE Cash'),
    ('فلوسك', 'Floosak'),
    ('كاش', 'Cash'),
    ('موبايل موني', 'Mobile Money'),
    ('ام فلوس', 'M-Floos'),
    ('العمقي', 'Al-Amqi'),
    ('بنك التضامن', 'Tadhamon Bank'),
    ('كاك بنك', 'CAC Bank'),
    ('بنك اليمن والكويت', 'Yemen Kuwait Bank'),
    ('بنك اليمن الدولي', 'International Bank of Yemen'),
    ('البنك الأهلي اليمني', 'National Bank of Yemen'),
    ('بنك سبأ الإسلامي', 'Saba Islamic Bank'),
    ('النجم للحوالات', 'Al-Najm Transfers'),
    ('الامتياز للحوالات', 'Al-Emtiaz Transfers'),
  ]),
  PayCountry('SA', 'السعودية', 'Saudi Arabia', [
    ('مصرف الراجحي', 'Al Rajhi Bank'),
    ('البنك الأهلي السعودي', 'Saudi National Bank'),
    ('بنك الرياض', 'Riyad Bank'),
    ('مصرف الإنماء', 'Alinma Bank'),
    ('بنك البلاد', 'Bank Albilad'),
    ('البنك السعودي الأول', 'SAB'),
    ('البنك العربي الوطني', 'Arab National Bank'),
    ('بنك الجزيرة', 'Bank AlJazira'),
    ('البنك السعودي الفرنسي', 'Banque Saudi Fransi'),
    ('STC Pay', 'STC Pay'),
    ('urpay', 'urpay'),
  ]),
  PayCountry('AE', 'الإمارات', 'United Arab Emirates', [
    ('بنك الإمارات دبي الوطني', 'Emirates NBD'),
    ('بنك أبوظبي الأول', 'First Abu Dhabi Bank'),
    ('بنك أبوظبي التجاري', 'ADCB'),
    ('بنك دبي الإسلامي', 'Dubai Islamic Bank'),
    ('مصرف أبوظبي الإسلامي', 'ADIB'),
    ('بنك المشرق', 'Mashreq'),
    ('بنك رأس الخيمة', 'RAKBANK'),
    ('e& money', 'e& money'),
    ('Payit', 'Payit'),
  ]),
  PayCountry('KW', 'الكويت', 'Kuwait', [
    ('بنك الكويت الوطني', 'NBK'),
    ('بيت التمويل الكويتي', 'KFH'),
    ('بنك الخليج', 'Gulf Bank'),
    ('بنك بوبيان', 'Boubyan Bank'),
    ('بنك برقان', 'Burgan Bank'),
  ]),
  PayCountry('QA', 'قطر', 'Qatar', [
    ('بنك قطر الوطني', 'QNB'),
    ('مصرف قطر الإسلامي', 'QIB'),
    ('البنك التجاري', 'Commercial Bank'),
    ('بنك الدوحة', 'Doha Bank'),
    ('مصرف الريان', 'Masraf Al Rayan'),
  ]),
  PayCountry('BH', 'البحرين', 'Bahrain', [
    ('بنفت بي', 'BenefitPay'),
    ('بنك البحرين والكويت', 'BBK'),
    ('بنك البحرين الوطني', 'NBB'),
  ]),
  PayCountry('OM', 'عُمان', 'Oman', [
    ('بنك مسقط', 'Bank Muscat'),
    ('بنك ظفار', 'Bank Dhofar'),
    ('البنك الوطني العماني', 'National Bank of Oman'),
    ('صحار الدولي', 'Sohar International'),
  ]),
  PayCountry('EG', 'مصر', 'Egypt', [
    ('إنستاباي', 'InstaPay'),
    ('فودافون كاش', 'Vodafone Cash'),
    ('أورنج كاش', 'Orange Cash'),
    ('اتصالات كاش', 'Etisalat Cash'),
    ('فوري', 'Fawry'),
    ('البنك الأهلي المصري', 'National Bank of Egypt'),
    ('بنك مصر', 'Banque Misr'),
    ('البنك التجاري الدولي', 'CIB'),
  ]),
  PayCountry('JO', 'الأردن', 'Jordan', [
    ('كليك', 'CliQ'),
    ('زين كاش', 'Zain Cash'),
    ('أورنج موني', 'Orange Money'),
    ('البنك العربي', 'Arab Bank'),
    ('بنك الإسكان', 'Housing Bank'),
    ('البنك الإسلامي الأردني', 'Jordan Islamic Bank'),
  ]),
  PayCountry('IQ', 'العراق', 'Iraq', [
    ('زين كاش', 'Zain Cash'),
    ('كي كارد', 'Qi Card'),
    ('فاست باي', 'FastPay'),
    ('مصرف الرافدين', 'Rafidain Bank'),
    ('مصرف الرشيد', 'Rasheed Bank'),
  ]),
  PayCountry('SY', 'سوريا', 'Syria', [
    ('سيريتل كاش', 'Syriatel Cash'),
    ('MTN كاش', 'MTN Cash'),
    ('المصرف التجاري السوري', 'Commercial Bank of Syria'),
  ]),
  PayCountry('LB', 'لبنان', 'Lebanon', [
    ('ويش موني', 'Whish Money'),
    ('OMT', 'OMT'),
    ('بنك عودة', 'Bank Audi'),
    ('بنك لبنان والمهجر', 'BLOM Bank'),
  ]),
  PayCountry('PS', 'فلسطين', 'Palestine', [
    ('بنك فلسطين', 'Bank of Palestine'),
    ('جوال باي', 'Jawwal Pay'),
    ('بال باي', 'PalPay'),
  ]),
  PayCountry('LY', 'ليبيا', 'Libya', [
    ('مصرف الجمهورية', 'Jumhouria Bank'),
    ('مصرف الوحدة', 'Wahda Bank'),
    ('سداد', 'Sadad'),
    ('موبي كاش', 'MobiCash'),
  ]),
  PayCountry('TN', 'تونس', 'Tunisia', [
    ('D17', 'D17'),
    ('بنك تونس العربي الدولي', 'BIAT'),
    ('الشركة التونسية للبنك', 'STB'),
    ('التجاري بنك', 'Attijari Bank'),
  ]),
  PayCountry('DZ', 'الجزائر', 'Algeria', [
    ('بريدي موب', 'BaridiMob'),
    ('البنك الوطني الجزائري', 'BNA'),
    ('القرض الشعبي الجزائري', 'CPA'),
  ]),
  PayCountry('MA', 'المغرب', 'Morocco', [
    ('التجاري وفا بنك', 'Attijariwafa Bank'),
    ('البنك الشعبي', 'Banque Populaire'),
    ('CIH بنك', 'CIH Bank'),
    ('بنك أفريقيا', 'Bank of Africa'),
    ('أورنج موني', 'Orange Money'),
    ('إنوي موني', 'inwi money'),
  ]),
  PayCountry('SD', 'السودان', 'Sudan', [
    ('بنكك', 'Bankak'),
    ('فوري', 'Fawry'),
    ('بنك فيصل الإسلامي', 'Faisal Islamic Bank'),
    ('بنك أم درمان الوطني', 'Omdurman National Bank'),
  ]),
  PayCountry('SO', 'الصومال', 'Somalia', [
    ('EVC Plus', 'EVC Plus'),
    ('Zaad', 'Zaad'),
    ('Sahal', 'Sahal'),
    ('eDahab', 'eDahab'),
  ]),
  PayCountry('MR', 'موريتانيا', 'Mauritania', [
    ('بنكيلي', 'Bankily'),
    ('مصرفي', 'Masrvi'),
    ('السداد', 'Sedad'),
  ]),
  PayCountry('DJ', 'جيبوتي', 'Djibouti', [
    ('D-Money', 'D-Money'),
    ('Waafi', 'Waafi'),
  ]),
  PayCountry('US', 'أمريكا', 'United States', [
    ('Zelle', 'Zelle'),
    ('Cash App', 'Cash App'),
    ('Venmo', 'Venmo'),
    ('PayPal', 'PayPal'),
    ('Apple Cash', 'Apple Cash'),
    ('Chase', 'Chase'),
    ('Bank of America', 'Bank of America'),
    ('Wells Fargo', 'Wells Fargo'),
  ]),
  PayCountry('CA', 'كندا', 'Canada', [
    ('Interac e-Transfer', 'Interac e-Transfer'),
    ('RBC', 'RBC'),
    ('TD', 'TD'),
  ]),
  PayCountry('GB', 'بريطانيا', 'United Kingdom', [
    ('Monzo', 'Monzo'),
    ('Revolut', 'Revolut'),
    ('Barclays', 'Barclays'),
    ('HSBC', 'HSBC'),
    ('Lloyds', 'Lloyds'),
  ]),
  PayCountry('FR', 'فرنسا', 'France', [
    ('Lydia', 'Lydia'),
    ('BNP Paribas', 'BNP Paribas'),
    ('Crédit Agricole', 'Crédit Agricole'),
    ('Société Générale', 'Société Générale'),
  ]),
  PayCountry('DE', 'ألمانيا', 'Germany', [
    ('Sparkasse', 'Sparkasse'),
    ('Deutsche Bank', 'Deutsche Bank'),
    ('N26', 'N26'),
  ]),
  PayCountry('TR', 'تركيا', 'Türkiye', [
    ('Papara', 'Papara'),
    ('Ziraat Bankası', 'Ziraat Bankası'),
    ('İş Bankası', 'İş Bankası'),
    ('Garanti BBVA', 'Garanti BBVA'),
    ('Akbank', 'Akbank'),
  ]),
  PayCountry('CN', 'الصين', 'China', [
    ('Alipay 支付宝', 'Alipay 支付宝'),
    ('WeChat Pay 微信支付', 'WeChat Pay 微信支付'),
    ('ICBC 工商银行', 'ICBC 工商银行'),
    ('Bank of China 中国银行', 'Bank of China 中国银行'),
  ]),
  PayCountry('IN', 'الهند', 'India', [
    ('UPI', 'UPI'),
    ('Paytm', 'Paytm'),
    ('PhonePe', 'PhonePe'),
    ('Google Pay', 'Google Pay'),
    ('SBI', 'State Bank of India'),
    ('HDFC Bank', 'HDFC Bank'),
  ]),
  PayCountry('PK', 'باكستان', 'Pakistan', [
    ('Easypaisa', 'Easypaisa'),
    ('JazzCash', 'JazzCash'),
    ('HBL', 'HBL'),
    ('Meezan Bank', 'Meezan Bank'),
  ]),
  PayCountry('BD', 'بنغلاديش', 'Bangladesh', [
    ('bKash', 'bKash'),
    ('Nagad', 'Nagad'),
    ('Rocket', 'Rocket'),
  ]),
  PayCountry('ID', 'إندونيسيا', 'Indonesia', [
    ('GoPay', 'GoPay'),
    ('OVO', 'OVO'),
    ('DANA', 'DANA'),
    ('BCA', 'BCA'),
    ('Bank Mandiri', 'Bank Mandiri'),
  ]),
  PayCountry('MY', 'ماليزيا', 'Malaysia', [
    ("Touch 'n Go", "Touch 'n Go eWallet"),
    ('Maybank', 'Maybank'),
    ('CIMB', 'CIMB'),
  ]),
  PayCountry('ZZ', 'كل الدول', 'Worldwide', [
    ('PayPal', 'PayPal'),
    ('Wise', 'Wise'),
    ('Revolut', 'Revolut'),
    ('Western Union', 'Western Union'),
    ('MoneyGram', 'MoneyGram'),
  ]),
];

/// A steady colour for a name, for the round mark beside it.
/// The known colour of the well-known ones (by their other name); the rest take a quiet colour from the name.
const _kPayColors = <String, int>{
  'paypal': 0xFF003087,
  'cash app': 0xFF00B42A,
  'venmo': 0xFF008CFF,
  'zelle': 0xFF6D1ED4,
  'chase': 0xFF117ACA,
  'bank of america': 0xFFE31837,
  'wells fargo': 0xFFD71E28,
  'wise': 0xFF163300,
  'revolut': 0xFF191C1F,
  'western union': 0xFF1A1A1A,
  'moneygram': 0xFFDA291C,
  'stc pay': 0xFF4F008C,
  'vodafone cash': 0xFFE60000,
  'orange money': 0xFFFF7900,
  'orange cash': 0xFFFF7900,
  'mtn cash': 0xFFE0A800,
  'alipay 支付宝': 0xFF1677FF,
  'wechat pay 微信支付': 0xFF07C160,
  'paytm': 0xFF00A8E0,
  'phonepe': 0xFF5F259F,
  'bkash': 0xFFE2136E,
  'gopay': 0xFF00AED6,
  'ovo': 0xFF4C3494,
  'dana': 0xFF118EEA,
  'hsbc': 0xFFDB0011,
  'barclays': 0xFF00AEEF,
  'monzo': 0xFFFF4F40,
  'n26': 0xFF36A18B,
  'td': 0xFF008A00,
  'rbc': 0xFF005DAA,
  'apple cash': 0xFF1A1A1A,
  'google pay': 0xFF4285F4,
  'bnp paribas': 0xFF00915A,
  'deutsche bank': 0xFF0018A8,
  'société générale': 0xFFE9041E,
};

int payColor(String name) {
  final n = name.trim();
  var key = n.toLowerCase();
  for (final c in kPayCountries) {
    for (final w in c.ways) {
      if (w.$1 == n || w.$2 == n) key = w.$2.toLowerCase();
    }
  }
  final known = _kPayColors[key];
  if (known != null) return known;
  const cs = [0xFF1E5546, 0xFF2E6FA7, 0xFF8A4FB3, 0xFFB5532A, 0xFF2E8B63, 0xFF9C7A2C, 0xFFB03A5B, 0xFF3D5A80, 0xFF4E7D3A, 0xFF6B4E16];
  var h = 0;
  for (final c in key.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return cs[h % cs.length];
}
