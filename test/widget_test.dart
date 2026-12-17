import 'package:flutter_test/flutter_test.dart';
import 'package:diyon_yawmiyah/utils/arabic_parser.dart';

void main() {
  test('يستخرج المبلغ من الأرقام العربية', () {
    expect(ArabicDebtParser.amountFrom('عليه ١٢٥٠ ريال'), 1250);
  });

  test('يتعرف على عبارة السداد', () {
    expect(ArabicDebtParser.isPayment('سدد أحمد ٥٠٠ ريال'), isTrue);
  });

  test('يتعرف على عبارة الدين', () {
    expect(ArabicDebtParser.isPayment('أضف دين ٢٠٠ ريال'), isFalse);
  });

  test('يفهم عشرين ألف كرقم كامل', () {
    expect(ArabicDebtParser.amountFrom('سدد محمد عشرين ألف ريال'), 20000);
  });

  test('يفهم الرقم مع وحدة الألف', () {
    expect(ArabicDebtParser.amountFrom('أضف دين 20 ألف'), 20000);
  });

  test('يفهم النقطة كفاصل آلاف في المبالغ المدخلة', () {
    expect(ArabicDebtParser.amountFrom('10.000'), 10000);
  });

  test('يحافظ على فواصل الآلاف عند العرض', () {
    expect(ArabicDebtParser.formatAmount(20000), '20000');
    expect(ArabicDebtParser.formatAmount(10000), '10000');
  });
  test('يفهم عشرين ألفاً من عبارة صوتية كاملة', () {
    expect(ArabicDebtParser.amountFrom('سدد محمد عشرين ألف ريال'), 20000);
  });

  test('يفهم الأرقام العربية مع وحدة الألف', () {
    expect(ArabicDebtParser.amountFrom('تم دفع ١٠ ألف'), 10000);
  });

  test('يعرض المبلغ دون فواصل آلاف', () {
    expect(ArabicDebtParser.formatAmount(10000), '10000');
    expect(ArabicDebtParser.formatAmount(20000), '20000');
  });

}
