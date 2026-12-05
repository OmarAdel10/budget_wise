import '../../../shared/utils/sms_text_normalizer.dart';

/// A finite decimal represented exactly until the existing double-based
/// transaction boundary. Currency-specific precision is checked during review.
typedef VoiceAmount = ({int coefficient, int decimals});

/// Normalize a voice transcript token for comparison: Arabic-Indic digits are
/// converted to ASCII, diacritics stripped, and yeh-with-hamza normalized.
String normalizeVoiceText(String text) =>
    SmsTextNormalizer.normalizeForSearch(text).replaceAll('ئ', 'ي');

VoiceAmount? readVoiceDecimal(String input) {
  var text = SmsTextNormalizer.normalizeDigits(
    input.trim(),
  ).replaceAll('٬', ',').replaceAll('٫', '.');
  if (RegExp(r'^\d{1,3}(,\d{3})+(\.\d{1,3})?$').hasMatch(text)) {
    text = text.replaceAll(',', '');
  } else if (RegExp(r'^\d+,\d{1,2}$').hasMatch(text)) {
    text = text.replaceFirst(',', '.');
  }
  if (!RegExp(r'^\d{1,9}(\.\d{1,3})?$').hasMatch(text)) return null;
  final parts = text.split('.');
  final coefficient = int.parse(parts.join());
  if (coefficient <= 0) return null;
  return (
    coefficient: coefficient,
    decimals: parts.length == 2 ? parts[1].length : 0,
  );
}

String formatVoiceAmount(VoiceAmount amount) {
  final digits = amount.coefficient.toString().padLeft(
    amount.decimals + 1,
    '0',
  );
  if (amount.decimals == 0) return digits;
  final split = digits.length - amount.decimals;
  return '${digits.substring(0, split)}.${digits.substring(split)}';
}

const voiceNumberWords = <String, int>{
  'واحد': 1,
  'واحده': 1,
  'اتنين': 2,
  'اثنين': 2,
  'اثنان': 2,
  'اثنتين': 2,
  'تلاته': 3,
  'تلات': 3,
  'ثلاثه': 3,
  'ثلاث': 3,
  'اربعه': 4,
  'اربع': 4,
  'خمسه': 5,
  'خمس': 5,
  'سته': 6,
  'ست': 6,
  'سبعه': 7,
  'سبع': 7,
  'تمانيه': 8,
  'تماني': 8,
  'تمان': 8,
  'تمن': 8,
  'ثمانيه': 8,
  'ثمان': 8,
  'تسعه': 9,
  'تسع': 9,
  'عشره': 10,
  'عشر': 10,
  'حداشر': 11,
  'احدعشر': 11,
  'اتناشر': 12,
  'اثناعشر': 12,
  'تلتاشر': 13,
  'تلاتاشر': 13,
  'اربعتاشر': 14,
  'خمستاشر': 15,
  'ستاشر': 16,
  'سبعتاشر': 17,
  'تمنتاشر': 18,
  'تسعتاشر': 19,
  'عشرين': 20,
  'عشرون': 20,
  'تلاتين': 30,
  'ثلاثين': 30,
  'ثلاثون': 30,
  'اربعين': 40,
  'اربعون': 40,
  'خمسين': 50,
  'خمسون': 50,
  'ستين': 60,
  'ستون': 60,
  'سبعين': 70,
  'سبعون': 70,
  'تمانين': 80,
  'ثمانين': 80,
  'ثمانون': 80,
  'تسعين': 90,
  'تسعون': 90,
  'ميه': 100,
  'ميا': 100,
  'مايه': 100,
  'مائة': 100,
  'ميتين': 200,
  'مايتين': 200,
  'مايتان': 200,
  'ميتان': 200,
  'مئتين': 200,
  'مائتان': 200,
  'تلتميه': 300,
  'تلاتميه': 300,
  'ثلاثميه': 300,
  'ثلاثمايه': 300,
  'ثلاثمائة': 300,
  'ربعميه': 400,
  'اربعميه': 400,
  'اربعمايه': 400,
  'ربعمائة': 400,
  'خمسميه': 500,
  'خمسمايه': 500,
  'خمسمائة': 500,
  'ستميه': 600,
  'ستمايه': 600,
  'ستمائة': 600,
  'سبعميه': 700,
  'سبعمايه': 700,
  'سبعمائة': 700,
  'تمنميه': 800,
  'تمانميه': 800,
  'ثمانميه': 800,
  'ثمانمايه': 800,
  'ثمانمائة': 800,
  'تسعميه': 900,
  'تسعمايه': 900,
  'تسعمائة': 900,
  'تلتلاف': 3000,
  'تلاتلاف': 3000,
  'اربعتلاف': 4000,
  'خمستلاف': 5000,
  'ستلاف': 6000,
  'سبعتلاف': 7000,
  'تمانتلاف': 8000,
  'تمنتلاف': 8000,
  'تسعتلاف': 9000,
};

const voiceScales = <String, int>{
  'الف': 1000,
  'الاف': 1000,
  'تلاف': 1000,
  'الفين': 2000,
  'الفان': 2000,
  'مليون': 1000000,
  'ملايين': 1000000,
  'مليونين': 2000000,
  'مليونان': 2000000,
};

const voiceFractions = <String, int>{
  'نص': 50,
  'نصف': 50,
  'ربع': 25,
  'تلت': 0,
  'ثلث': 0,
  'تلاتربع': 75,
};

const voiceCurrencies = <String, String>{
  'جنيه': 'EGP',
  'جنية': 'EGP',
  'جنيها': 'EGP',
  'جنيهات': 'EGP',
  'egp': 'EGP',
  'قرش': 'EGP',
  'قروش': 'EGP',
  'دولار': 'USD',
  'دولارات': 'USD',
  'usd': 'USD',
  'يورو': 'EUR',
  'eur': 'EUR',
  'sar': 'SAR',
  'aed': 'AED',
  'kwd': 'KWD',
  'gbp': 'GBP',
};

bool isVoiceNumber(String word) =>
    voiceNumberWords.containsKey(word) ||
    voiceScales.containsKey(word) ||
    voiceFractions.containsKey(word) ||
    RegExp(r'^(?:[+\-−]\s*)?\d').hasMatch(word);

bool isVoiceCurrency(String word) =>
    voiceCurrencies.containsKey(word) ||
    const {'ريال', 'درهم', 'دينار', 'استرليني'}.contains(word);
