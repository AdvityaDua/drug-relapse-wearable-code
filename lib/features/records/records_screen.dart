import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/study_api.dart';
import '../../core/services/providers.dart';

class RecordsScreen extends ConsumerStatefulWidget {
  const RecordsScreen({super.key});
  @override
  ConsumerState<RecordsScreen> createState() => _RecordsScreenState();
}
class _RecordsScreenState extends ConsumerState<RecordsScreen> {
  bool loading = true;
  String? error;
  Map<String, dynamic>? summary;
  List<dynamic> readings = [];
  @override
  void initState() { super.initState(); Future.microtask(load); }
  Future<void> load() async {
    final patient = ref.read(patientProvider);
    if (patient == null) { setState(() { loading = false; error = 'Select a patient first.'; }); return; }
    setState(() { loading = true; error = null; });
    try {
      final api = ref.read(backendApiProvider);
      final s = await api.patientDashboard(patient.id);
      final r = await api.records(patient.id);
      if (mounted) setState(() { summary = s; readings = r; });
    } on BackendException catch (e) { if (mounted) setState(() => error = e.message); }
    finally { if (mounted) setState(() => loading = false); }
  }
  Future<void> decide(Map record, String status) async {
    final controller = TextEditingController();
    final note = await showDialog<String>(context: context, builder: (ctx) => AlertDialog(
      title: Text('${status == 'approved' ? 'Approve' : 'Decline'} reading?'),
      content: TextField(controller: controller, maxLines: 3, decoration: const InputDecoration(labelText: 'Note (optional)')),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')), TextButton(onPressed: () => Navigator.pop(ctx, controller.text), child: const Text('Confirm'))],
    ));
    controller.dispose();
    if (note == null || !mounted) return;
    try { await ref.read(backendApiProvider).review(ref.read(patientProvider)!.id, record['id'] as int, status, note); await load(); }
    on BackendException catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
  }
  @override
  Widget build(BuildContext context) {
    final patient = ref.watch(patientProvider);
    return Scaffold(appBar: AppBar(title: Text(patient == null ? 'Patient records' : '${patient.name} records'), actions: [IconButton(onPressed: load, icon: const Icon(Icons.refresh))]),
      body: loading ? const Center(child: CircularProgressIndicator()) : error != null ? Center(child: Text(error!)) : ListView(children: [
        ListTile(title: const Text('Recorded readings'), subtitle: Text('Total: ${summary?['statistics']?['reading_count'] ?? 0} · Pending: ${summary?['review_counts']?['pending'] ?? 0}')),
        for (final item in readings) ListTile(title: Text('Reading ${item['id']} · ${item['review']?['status'] ?? 'pending'}'),
          subtitle: Text('Time: ${item['time']} · HR: ${item['hr'] ?? '—'} · SpO₂: ${item['spo2'] ?? '—'}'),
          trailing: PopupMenuButton<String>(onSelected: (s) => decide(item as Map, s), itemBuilder: (_) => const [PopupMenuItem(value: 'approved', child: Text('Approve')), PopupMenuItem(value: 'declined', child: Text('Decline'))])),
      ]));
  }
}
