import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import '../utils/arabic_parser.dart';
import '../data/database.dart';
import '../utils/sms_helper.dart';
import 'customer_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;
  int _refresh = 0;

  Future<void> _reload() async {
    if (mounted) setState(() => _refresh++);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: Padding(
          padding: const EdgeInsets.all(7),
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF176B5B),
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(Icons.account_balance_wallet_rounded,
                color: Colors.white, size: 25),
          ),
        ),
        title: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('ديون يومية', style: TextStyle(fontWeight: FontWeight.w800)),
          Text('إدارة ديونك بسهولة', style: TextStyle(fontSize: 12, color: Colors.grey)),
        ]),
        actions: [IconButton(
          tooltip: 'تحديث',
          onPressed: _reload,
          icon: const Icon(Icons.refresh_rounded),
        )],
      ),
      body: IndexedStack(
        index: _tab,
        children: [
          Dashboard(refreshToken: _refresh, onChanged: _reload),
          CustomerScreen(refreshToken: _refresh, onChanged: _reload),
          const SettingsScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (value) => setState(() => _tab = value),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'الرئيسية'),
          NavigationDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'العملاء'),
          NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'الإعدادات'),
        ],
      ),
    );
  }
}

class Dashboard extends StatefulWidget {
  const Dashboard({super.key, required this.onChanged, required this.refreshToken});
  final VoidCallback onChanged;
  final int refreshToken;
  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  final _speech = stt.SpeechToText();
  bool _listening = false;
  bool _voiceSaving = false;
  late Future<Map<String, double>> _totals;
  late Future<List<Map<String, Object?>>> _customers;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant Dashboard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) {
      setState(_load);
    }
  }

  @override
  void dispose() { _speech.stop(); super.dispose(); }

  Future<void> _voiceQuickEntry() async {
    if (_listening || _voiceSaving) return;
    final available = await _speech.initialize(
      onStatus: (status) { if (status == 'notListening' && mounted) setState(() => _listening = false); },
      onError: (_) { if (mounted) setState(() => _listening = false); },
    );
    if (!available) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('التعرّف الصوتي غير متاح. تحقق من إذن الميكروفون')));
      return;
    }
    if (!mounted) return;
    setState(() => _listening = true);
    await _speech.listen(localeId: 'ar', listenFor: const Duration(seconds: 25), onResult: (result) {
      if (!result.finalResult || !mounted) return;
      setState(() => _listening = false);
      _reviewVoiceEntry(result.recognizedWords);
    });
  }

  Future<void> _reviewVoiceEntry(String words) async {
    final spokenAmount = ArabicDebtParser.amountFrom(words);
    final spokenCustomer = _guessCustomer(words);
    if (spokenAmount != null && spokenAmount > 0 && spokenCustomer.isNotEmpty) {
      if (mounted) setState(() => _voiceSaving = true);
      try {
        final all = await AppDatabase.instance.customers();
        final wanted = spokenCustomer.trim().toLowerCase();
        final matches = all.where((c) =>
            (c['name'] as String).trim().toLowerCase() == wanted).toList();
        final id = matches.isNotEmpty
            ? matches.first['id'] as int
            : await AppDatabase.instance.addCustomer(
                spokenCustomer, '', 'أضيف عبر الإدخال الصوتي');
        final payment = ArabicDebtParser.isPayment(words);
        await AppDatabase.instance.addTransaction(
            id, payment ? 'payment' : 'debt', spokenAmount, words);
        if (payment) await _sendVoicePaymentSms(id, spokenCustomer, spokenAmount);
        if (mounted) {
          setState(() { _voiceSaving = false; _load(); });
          widget.onChanged();
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(payment
                ? 'تم تسجيل سداد ${ArabicDebtParser.formatAmount(spokenAmount, decimals: 2)} في حساب $spokenCustomer'
                : 'تم تسجيل دين ${spokenAmount.toStringAsFixed(2)} في حساب $spokenCustomer')));
        }
      } catch (e) {
        if (mounted) {
          setState(() => _voiceSaving = false);
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('تعذر الحفظ الصوتي: $e')));
        }
      }
      return;
    }
    final amount = TextEditingController(text: ArabicDebtParser.amountFrom(words)?.toString() ?? '');
    final customer = TextEditingController(text: _guessCustomer(words));
    final note = TextEditingController(text: words);
    bool payment = ArabicDebtParser.isPayment(words);
    final confirmed = await showDialog<bool>(context: context, builder: (dialogContext) => StatefulBuilder(builder: (context, refresh) => AlertDialog(
      title: const Text('مراجعة التسجيل الصوتي'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: customer, decoration: const InputDecoration(labelText: 'اسم العميل أو الشخص *')),
        const SizedBox(height: 10),
        TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'المبلغ *')),
        const SizedBox(height: 10),
        TextField(controller: note, maxLines: 2, decoration: const InputDecoration(labelText: 'الصنف / البيان')),
        SwitchListTile(value: payment, onChanged: (v) => refresh(() => payment = v), title: const Text('هذا سداد وليس ديناً')),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('تأكيد وحفظ'))],
    )));
    if (confirmed == true && mounted) {
      final value = double.tryParse(ArabicDebtParser.normalize(amount.text));
      if (customer.text.trim().isEmpty || value == null || value <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أدخل اسم العميل ومبلغاً صحيحاً')));
      } else {
        setState(() => _voiceSaving = true);
        try {
          final all = await AppDatabase.instance.customers();
          final wanted = customer.text.trim().toLowerCase();
          final matches = all.where((c) => (c['name'] as String).trim().toLowerCase() == wanted).toList();
          final id = matches.isNotEmpty ? matches.first['id'] as int : await AppDatabase.instance.addCustomer(customer.text, '', 'أضيف عبر الإدخال الصوتي');
          await AppDatabase.instance.addTransaction(id, payment ? 'payment' : 'debt', value, note.text);
          if (payment) await _sendVoicePaymentSms(id, customer.text.trim(), value);
          if (mounted) {
            setState(() { _voiceSaving = false; _load(); });
            widget.onChanged();
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(payment ? 'تم تسجيل السداد في حساب ${customer.text}' : 'تمت إضافة الدين إلى حساب ${customer.text}')));
          }
        } catch (e) {
          if (mounted) { setState(() => _voiceSaving = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر الحفظ: $e'))); }
        }
      }
    }
    customer.dispose(); amount.dispose(); note.dispose();
  }

  Future<void> _sendVoicePaymentSms(
      int customerId, String customerName, double payment) async {
    final customers = await AppDatabase.instance.customers();
    final matches = customers.where((c) => c['id'] == customerId);
    if (matches.isEmpty || !mounted) return;
    final customer = matches.first;
    final rows = await AppDatabase.instance.ledger(customerId);
    final totalDebt = rows
        .where((r) => r['type'] == 'debt')
        .fold<double>(0, (sum, r) => sum + (r['amount'] as num).toDouble());
    final totalPaid = rows
        .where((r) => r['type'] == 'payment')
        .fold<double>(0, (sum, r) => sum + (r['amount'] as num).toDouble());
    await SmsHelper.sendPaymentReceipt(
      context: context,
      phone: customer['phone'] as String? ?? '',
      customerName: customerName,
      payment: payment,
      totalDebt: totalDebt,
      totalPaid: totalPaid,
      remaining: totalDebt - totalPaid,
    );
  }

  String _guessCustomer(String words) {
    final normalized = ArabicDebtParser.normalize(words)
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا');
    final tokens = normalized.split(RegExp(r'\s+'));
    final numberIndex = tokens.indexWhere((token) =>
        RegExp(r'^\d').hasMatch(token) ||
        ArabicDebtParser.isNumberWord(token));
    if (numberIndex < 0) return '';
    var before = tokens.take(numberIndex).join(' ').trim();
    for (final marker in ['للعميل ', 'العميل ', 'على ', 'حساب ']) {
      final index = before.lastIndexOf(marker);
      if (index >= 0) {
        before = before.substring(index + marker.length);
        break;
      }
    }
    return before
        .replaceFirst(
          RegExp(r'^(?:سجل|اضف|دين|سداد|دفعة|سدد|دفع|استلم|تم)\s+'),
          '',
        )
        .replaceFirst(RegExp(r'\s+(?:عليه|لها|له|عليها|سدد|دفع)$'), '')
        .trim();
  }

  void _load() {
    _totals = AppDatabase.instance.totals();
    _customers = AppDatabase.instance.customers();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, double>>(
      future: _totals,
      builder: (context, snapshot) {
        final totals = snapshot.data ?? {'debts': 0.0, 'payments': 0.0};
        final balance = (totals['debts'] ?? 0) - (totals['payments'] ?? 0);
        return RefreshIndicator(
          onRefresh: () async { setState(_load); },
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF176B5B), Color(0xFF248C74)]),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('إجمالي المبالغ المتبقية', style: TextStyle(color: Colors.white70)),
                  const SizedBox(height: 8),
                  Text(_money(balance), style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 18),
                  Row(children: [
                    Expanded(child: _whiteMetric('إجمالي الديون', totals['debts'] ?? 0)),
                    Expanded(child: _whiteMetric('إجمالي السداد', totals['payments'] ?? 0)),
                  ]),
                ]),
              ),
              const SizedBox(height: 14),
              SizedBox(width: double.infinity, child: FilledButton.icon(
                onPressed: _listening || _voiceSaving ? null : _voiceQuickEntry,
                icon: Icon(_listening ? Icons.hearing_rounded : Icons.mic_rounded),
                label: Text(_listening ? 'استمع الآن... اذكر اسم العميل والمبلغ' : _voiceSaving ? 'جارٍ حفظ الحركة...' : 'إضافة دين أو سداد بالصوت'),
                style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
              )),
              if (_listening) const Padding(padding: EdgeInsets.only(top: 6), child: Text('مثال: دين على محمد ٥٠٠ قيمة بضاعة', style: TextStyle(color: Colors.grey))),
              const SizedBox(height: 22),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                const Text('ملخص العملاء', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                TextButton(onPressed: widget.onChanged, child: const Text('تحديث')),
              ]),
              FutureBuilder<List<Map<String, Object?>>>(
                future: _customers,
                builder: (context, customers) {
                  if (customers.connectionState == ConnectionState.waiting) {
                    return const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()));
                  }
                  final list = customers.data ?? [];
                  if (list.isEmpty) return const _EmptyState();
                  return Column(children: list.take(6).map((c) {
                    final balance = (c['balance'] as num?)?.toDouble() ?? 0;
                    return Card(child: ListTile(
                      leading: CircleAvatar(backgroundColor: const Color(0xFFE5F2EE), child: Text((c['name'] as String).characters.first)),
                      title: Text(c['name'] as String, style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text((c['phone'] as String?)?.isEmpty == true ? 'بدون رقم هاتف' : (c['phone'] as String? ?? '')),
                      trailing: Text(_money(balance), style: TextStyle(fontWeight: FontWeight.bold, color: balance > 0 ? Colors.red.shade700 : Colors.green.shade700)),
                    ));
                  }).toList());
                },
              ),
              const SizedBox(height: 12),
              const Text('أضف العملاء وسجّل الديون والمدفوعات من قسم العملاء.', style: TextStyle(color: Colors.grey)),
            ],
          ),
        );
      },
    );
  }

  Widget _whiteMetric(String label, double amount) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
    const SizedBox(height: 4),
    Text(_money(amount), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 17)),
  ]);
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();
  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 42),
    child: Column(children: [
      Icon(Icons.people_alt_outlined, size: 54, color: Color(0xFF9BB6AC)),
      SizedBox(height: 12),
      Text('لا يوجد عملاء حتى الآن', style: TextStyle(fontWeight: FontWeight.bold)),
      Text('ابدأ بإضافة أول عميل', style: TextStyle(color: Colors.grey)),
    ]),
  );
}

String _money(double value) => '${ArabicDebtParser.formatAmount(value, decimals: 2)} ${appCurrency}';
), '')
        .trim();
  }

  void _load() {
    _totals = AppDatabase.instance.totals();
    _customers = AppDatabase.instance.customers();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, double>>(
      future: _totals,
      builder: (context, snapshot) {
        final totals = snapshot.data ?? {'debts': 0.0, 'payments': 0.0};
        final balance = (totals['debts'] ?? 0) - (totals['payments'] ?? 0);
        return RefreshIndicator(
          onRefresh: () async { setState(_load); },
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF176B5B), Color(0xFF248C74)]),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('إجمالي المبالغ المتبقية', style: TextStyle(color: Colors.white70)),
                  const SizedBox(height: 8),
                  Text(_money(balance), style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 18),
                  Row(children: [
                    Expanded(child: _whiteMetric('إجمالي الديون', totals['debts'] ?? 0)),
                    Expanded(child: _whiteMetric('إجمالي السداد', totals['payments'] ?? 0)),
                  ]),
                ]),
              ),
              const SizedBox(height: 14),
              SizedBox(width: double.infinity, child: FilledButton.icon(
                onPressed: _listening || _voiceSaving ? null : _voiceQuickEntry,
                icon: Icon(_listening ? Icons.hearing_rounded : Icons.mic_rounded),
                label: Text(_listening ? 'استمع الآن... اذكر اسم العميل والمبلغ' : _voiceSaving ? 'جارٍ حفظ الحركة...' : 'إضافة دين أو سداد بالصوت'),
                style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
              )),
              if (_listening) const Padding(padding: EdgeInsets.only(top: 6), child: Text('مثال: دين على محمد ٥٠٠ قيمة بضاعة', style: TextStyle(color: Colors.grey))),
              const SizedBox(height: 22),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                const Text('ملخص العملاء', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                TextButton(onPressed: widget.onChanged, child: const Text('تحديث')),
              ]),
              FutureBuilder<List<Map<String, Object?>>>(
                future: _customers,
                builder: (context, customers) {
                  if (customers.connectionState == ConnectionState.waiting) {
                    return const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()));
                  }
                  final list = customers.data ?? [];
                  if (list.isEmpty) return const _EmptyState();
                  return Column(children: list.take(6).map((c) {
                    final balance = (c['balance'] as num?)?.toDouble() ?? 0;
                    return Card(child: ListTile(
                      leading: CircleAvatar(backgroundColor: const Color(0xFFE5F2EE), child: Text((c['name'] as String).characters.first)),
                      title: Text(c['name'] as String, style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text((c['phone'] as String?)?.isEmpty == true ? 'بدون رقم هاتف' : (c['phone'] as String? ?? '')),
                      trailing: Text(_money(balance), style: TextStyle(fontWeight: FontWeight.bold, color: balance > 0 ? Colors.red.shade700 : Colors.green.shade700)),
                    ));
                  }).toList());
                },
              ),
              const SizedBox(height: 12),
              const Text('أضف العملاء وسجّل الديون والمدفوعات من قسم العملاء.', style: TextStyle(color: Colors.grey)),
            ],
          ),
        );
      },
    );
  }

  Widget _whiteMetric(String label, double amount) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
    const SizedBox(height: 4),
    Text(_money(amount), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 17)),
  ]);
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();
  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 42),
    child: Column(children: [
      Icon(Icons.people_alt_outlined, size: 54, color: Color(0xFF9BB6AC)),
      SizedBox(height: 12),
      Text('لا يوجد عملاء حتى الآن', style: TextStyle(fontWeight: FontWeight.bold)),
      Text('ابدأ بإضافة أول عميل', style: TextStyle(color: Colors.grey)),
    ]),
  );
}

String _money(double value) => '${value.toStringAsFixed(2)} ${appCurrency}';
