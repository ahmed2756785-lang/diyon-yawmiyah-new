class ArabicDebtParser {
  static const Map<String, String> _digits = {
    '٠':'0','١':'1','٢':'2','٣':'3','٤':'4','٥':'5','٦':'6','٧':'7','٨':'8','٩':'9',
    '۰':'0','۱':'1','۲':'2','۳':'3','۴':'4','۵':'5','۶':'6','۷':'7','۸':'8','۹':'9',
  };

  static const Map<String, int> _numberWords = {
    'صفر': 0, 'واحد': 1, 'واحده': 1, 'واحدة': 1, 'اثنين': 2, 'اثنان': 2,
    'اثنتين': 2, 'اثنتان': 2, 'ثلاثه': 3, 'ثلاثة': 3, 'ثلاث': 3,
    'اربعه': 4, 'أربعة': 4, 'اربعة': 4, 'أربع': 4,
    'خمسه': 5, 'خمسة': 5, 'خمس': 5, 'سته': 6, 'ستة': 6, 'ست': 6,
    'سبعه': 7, 'سبعة': 7, 'سبع': 7, 'ثمانيه': 8, 'ثمانية': 8, 'ثمان': 8,
    'تسعه': 9, 'تسعة': 9, 'تسع': 9, 'عشره': 10, 'عشرة': 10, 'عشر': 10,
    'احدعشر': 11, 'أحدعشر': 11, 'حدعشر': 11, 'اثناعشر': 12, 'اثني عشر': 12,
    'ثلاثةعشر': 13, 'اربعةعشر': 14, 'خمسةعشر': 15, 'ستةعشر': 16,
    'سبعةعشر': 17, 'ثمانيةعشر': 18, 'تسعةعشر': 19,
    'عشرين': 20, 'عشرون': 20, 'ثلاثين': 30, 'ثلاثون': 30,
    'اربعين': 40, 'أربعين': 40, 'أربعون': 40, 'خمسين': 50, 'خمسون': 50,
    'ستين': 60, 'ستون': 60, 'سبعين': 70, 'سبعون': 70,
    'ثمانين': 80, 'ثمانون': 80, 'تسعين': 90, 'تسعون': 90,
    'مئة': 100, 'مائه': 100, 'مائة': 100, 'مية': 100,
    'مئتين': 200, 'مائتين': 200, 'ميتين': 200, 'ثلاثمئة': 300,
    'اربعمئة': 400, 'أربعمئة': 400, 'خمسمئة': 500, 'ستمئة': 600,
    'سبعمئة': 700, 'ثمانمئة': 800, 'تسعمئة': 900,
  };

  static String normalize(String input) {
    var value = input;
    _digits.forEach((key, digit) => value = value.replaceAll(key, digit));
    value = value.replaceAll('٬', '').replaceAll(',', '').replaceAll('٫', '.');
    value = value.replaceAllMapped(
      RegExp(r'(?<!\d)\d{1,3}(?:\.\d{3})+(?!\d)'),
      (match) => match.group(0)!.replaceAll('.', ''),
    );
    return value;
  }

  static String _cleanArabic(String input) => input
      .replaceAll('أ', 'ا').replaceAll('إ', 'ا').replaceAll('آ', 'ا')
      .replaceAll('ى', 'ي').replaceAll(RegExp(r'[،,؛:!?؟()]+'), ' ')
      .trim();

  static double? amountFrom(String input) {
    final normalized = normalize(input);
    final numeric = RegExp(r'\d+(?:\.\d+)?').firstMatch(normalized);
    if (numeric != null) {
      var value = double.tryParse(numeric.group(0)!);
      if (value == null) return null;
      final tail = _cleanArabic(normalized.substring(numeric.end)).split(RegExp(r'\s+'));
      if (tail.isNotEmpty) {
        final scale = _scale(tail.first);
        if (scale != null) value *= scale;
      }
      return value;
    }
    return _amountFromWords(input);
  }

  static bool isNumberWord(String word) {
    final normalized = _cleanArabic(word);
    return _numberWords.containsKey(normalized) || _scale(normalized) != null;
  }

  static int? _scale(String word) {
    if (['الف', 'الاف', 'ألف', 'آلاف'].contains(word)) return 1000;
    if (['مليون', 'ملايين'].contains(word)) return 1000000;
    if (['مليار', 'مليارات'].contains(word)) return 1000000000;
    return null;
  }

  static double? _amountFromWords(String input) {
    final words = _cleanArabic(input).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return null;
    var total = 0;
    var current = 0;
    var found = false;
    for (final word in words) {
      final value = _numberWords[word];
      if (value != null) {
        current += value;
        found = true;
        continue;
      }
      final scale = _scale(word);
      if (scale != null && found) {
        total += (current == 0 ? 1 : current) * scale;
        current = 0;
        continue;
      }
      if (word == 'و') continue;
    }
    if (!found) return null;
    return (total + current).toDouble();
  }

  static String formatAmount(num amount, {int decimals = 0}) {
    final fixed = amount.toStringAsFixed(decimals);
    final parts = fixed.split('.');
    final whole = parts.first;
    final grouped = whole.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    return parts.length == 1 ? grouped : '$grouped.${parts.last}';
  }

  static bool isPayment(String input) {
    final text = _cleanArabic(input);
    return text.contains('سدد') || text.contains('دفع') ||
        text.contains('تسديد') || text.contains('استلم') ||
        text.contains('سداد') || text.contains('دفعة');
  }
}
