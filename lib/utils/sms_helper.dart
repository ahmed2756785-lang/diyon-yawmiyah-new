import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'arabic_parser.dart';

class SmsHelper {
  static Future<void> sendPaymentReceipt({
    required BuildContext context,
    required String phone,
    required String customerName,
    required double payment,
    required double totalDebt,
    required double totalPaid,
    required double remaining,
  }) async {
    final cleanPhone = phone.trim();
    if (cleanPhone.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حفظ السداد، لكن لا يوجد رقم هاتف للعميل لإرسال الرسالة')),
      );
      return;
    }
    final body = 'مرحباً $customerName، تم تسجيل سداد مبلغ ${ArabicDebtParser.formatAmount(payment)}. '
        'إجمالي الدين: ${ArabicDebtParser.formatAmount(totalDebt)}، '
        'إجمالي المسدد: ${ArabicDebtParser.formatAmount(totalPaid)}، '
        'المتبقي: ${ArabicDebtParser.formatAmount(remaining)}. '
        'شكراً لثقتكم - ديون يومية.';
    final uri = Uri(scheme: 'sms', path: cleanPhone, queryParameters: {'body': body});
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم حفظ السداد، وتعذر فتح تطبيق الرسائل على هذا الجهاز')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم حفظ السداد، لكن تعذر فتح تطبيق الرسائل')),
        );
      }
    }
  }
}
