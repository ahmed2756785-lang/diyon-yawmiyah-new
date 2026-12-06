import 'package:flutter/material.dart';
import '../data/database.dart';
import 'ledger_screen.dart';

class CustomerScreen extends StatefulWidget {
  const CustomerScreen({super.key, required this.onChanged, required this.refreshToken});
  final VoidCallback onChanged;
  final int refreshToken;
  @override
  State<CustomerScreen> createState() => _CustomerScreenState();
}

class _CustomerScreenState extends State<CustomerScreen> {
  late Future<List<Map<String, Object?>>> _future;
  final _search = TextEditingController();
  bool _saving = false;

  @override
  void initState() { super.initState(); _load(); }

  @override
  void didUpdateWidget(covariant CustomerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) {
      setState(_load);
    }
  }
  @override
  void dispose() { _search.dispose(); super.dispose(); }
  void _load() { _future = AppDatabase.instance.customers(); }

  Future<void> _addCustomer() async {
    final name = TextEditingController();
    final phone = TextEditingController();
    final note = TextEditingController();
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('إضافة عميل جديد'),
          content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, autofocus: true, textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'اسم العميل *')),
            const SizedBox(height: 10),
            TextField(controller: phone, keyboardType: TextInputType.phone, textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'رقم الهاتف')),
            const SizedBox(height: 10),
            TextField(controller: note, textInputAction: TextInputAction.done,
              decoration: const InputDecoration(labelText: 'ملاحظات')),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('إلغاء')),
            FilledButton(onPressed: () {
              if (name.text.trim().isEmpty) {
                ScaffoldMessenger.of(dialogContext).showSnackBar(const SnackBar(content: Text('اكتب اسم العميل أولاً')));
                return;
              }
              Navigator.of(dialogContext).pop(true);
            }, child: const Text('حفظ')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      setState(() => _saving = true);
      await AppDatabase.instance.addCustomer(name.text, phone.text, note.text);
      if (!mounted) return;
      setState(() { _saving = false; _load(); });
      widget.onChanged();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ العميل')));
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر حفظ العميل: $e')));
      }
    } finally {
      name.dispose();
      phone.dispose();
      note.dispose();
    }
  }

  Future<void> _manageCustomer(Map<String, Object?> customer, String action) async {
    final id = customer['id'] as int;
    if (action == 'edit') {
      final name = TextEditingController(text: customer['name'] as String? ?? '');
      final phone = TextEditingController(text: customer['phone'] as String? ?? '');
      final note = TextEditingController(text: customer['note'] as String? ?? '');
      final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
        title: const Text('تعديل بيانات العميل'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم العميل')),
          TextField(controller: phone, decoration: const InputDecoration(labelText: 'رقم الهاتف')),
          TextField(controller: note, decoration: const InputDecoration(labelText: 'ملاحظات')),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, name.text.trim().isNotEmpty), child: const Text('حفظ'))],
      ));
      if (ok == true) {
        await AppDatabase.instance.updateCustomer(id, name.text, phone.text, note.text);
        if (mounted) { setState(_load); widget.onChanged(); }
      }
      name.dispose(); phone.dispose(); note.dispose();
    } else if (action == 'delete') {
      final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
        title: const Text('حذف حساب العميل نهائياً؟'),
        content: const Text('سيتم حذف العميل وجميع الديون والمدفوعات المرتبطة به من هذا الجهاز. لا يمكن التراجع عن هذا الإجراء.'),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), style: FilledButton.styleFrom(backgroundColor: Colors.red), child: const Text('حذف نهائي'))],
      ));
      if (ok == true) {
        await AppDatabase.instance.deleteCustomer(id);
        if (mounted) { setState(_load); widget.onChanged(); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حذف الحساب وسجلاته'))); }
      }
    }
  }

  Future<void> _showArchived() async {
    final archived = await AppDatabase.instance.archivedCustomers();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('العملاء المؤرشفون'),
        content: SizedBox(
          width: double.maxFinite,
          child: archived.isEmpty
            ? const Text('لا توجد حسابات مؤرشفة')
            : ListView.builder(
                shrinkWrap: true,
                itemCount: archived.length,
                itemBuilder: (context, index) {
                  final customer = archived[index];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(customer['name'] as String),
                    subtitle: Text('الرصيد: ${((customer['balance'] as num?) ?? 0).toStringAsFixed(2)} ${appCurrency}'),
                    trailing: IconButton(
                      tooltip: 'استعادة الحساب',
                      icon: const Icon(Icons.unarchive_outlined),
                      onPressed: () async {
                        await AppDatabase.instance.restoreCustomer(customer['id'] as int);
                        if (!dialogContext.mounted) return;
                        Navigator.of(dialogContext).pop();
                        if (!mounted) return;
                        setState(_load);
                        widget.onChanged();
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تمت استعادة حساب العميل')));
                      },
                    ),
                  );
                },
              ),
        ),
        actions: [TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('إغلاق'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: FutureBuilder<List<Map<String, Object?>>>(
      future: _future,
      builder: (context, snapshot) {
        final all = snapshot.data ?? [];
        final query = _search.text.trim().toLowerCase();
        final list = all.where((c) => (c['name'] as String).toLowerCase().contains(query) ||
          (c['phone'] as String).contains(query)).toList();
        return Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(children: [
              Expanded(child: TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'ابحث عن عميل...'),
              )),
              const SizedBox(width: 6),
              IconButton(
                tooltip: 'العملاء المؤرشفون',
                onPressed: _showArchived,
                icon: const Icon(Icons.archive_outlined),
              ),
            ]),
          ),
          Expanded(child: snapshot.connectionState == ConnectionState.waiting
            ? const Center(child: CircularProgressIndicator())
            : list.isEmpty
              ? const Center(child: Text('لا توجد نتائج. أضف عميلاً جديداً.'))
              : ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: list.length,
                itemBuilder: (context, index) {
                  final c = list[index];
                  final balance = (c['balance'] as num?)?.toDouble() ?? 0;
                  final customerName = c['name'] as String;
                  return Card(child: ListTile(
                    leading: CircleAvatar(child: Text(customerName.isEmpty ? '?' : customerName.characters.first)),
                    title: Text(customerName, style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text((c['phone'] as String?)?.isEmpty == true ? 'سجل العميل' : (c['phone'] as String? ?? '')),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Text('${balance.toStringAsFixed(2)} ${appCurrency}', style: TextStyle(fontWeight: FontWeight.bold, color: balance > 0 ? Colors.red : Colors.green)),
                        const Text('الرصيد', style: TextStyle(fontSize: 11, color: Colors.grey)),
                      ]),
                      PopupMenuButton<String>(
                        tooltip: 'إدارة الحساب',
                        onSelected: (value) => _manageCustomer(c, value),
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: ListTile(leading: Icon(Icons.edit_outlined), title: Text('تعديل الاسم والبيانات'), dense: true)),
                          PopupMenuItem(value: 'delete', child: ListTile(leading: Icon(Icons.delete_outline, color: Colors.red), title: Text('حذف الحساب نهائياً'), dense: true)),
                        ],
                      ),
                    ]),
                    onTap: () async {
                      final archived = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => LedgerScreen(customer: c)));
                      if (!mounted) return;
                      if (archived == true) setState(_load);
                      widget.onChanged();
                    },
                  ));
                },
              )),
        ]);
      },
    ),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _saving ? null : _addCustomer,
      icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.person_add_alt_1),
      label: Text(_saving ? 'جارٍ الحفظ...' : 'إضافة عميل'),
    ),
  );
}
