import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/study_api.dart';
import '../../core/services/providers.dart';

class StudyScreen extends ConsumerStatefulWidget {
  const StudyScreen({super.key});
  @override
  ConsumerState<StudyScreen> createState() => _StudyScreenState();
}
class _StudyScreenState extends ConsumerState<StudyScreen> {
  String kind = 'sessions';
  bool loading = true;
  String? error;
  List<dynamic> items = [];
  @override
  void initState() { super.initState(); Future.microtask(load); }
  Future<void> load() async {
    final patient = ref.read(patientProvider);
    if (patient == null) { setState(() { loading = false; error = 'Select a patient first.'; }); return; }
    setState(() { loading = true; error = null; });
    try {
      final data = await ref.read(backendApiProvider).studyItems(patient.id, kind);
      if (mounted) setState(() => items = data);
    } on BackendException catch (e) { if (mounted) setState(() => error = e.message); }
    finally { if (mounted) setState(() => loading = false); }
  }
  Future<void> add() async {
    final first = TextEditingController();
    final second = TextEditingController();
    var consent = 'documented';
    final body = await showDialog<Map<String, dynamic>>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, update) => AlertDialog(
      title: Text(kind == 'sessions' ? 'Add assessment' : kind == 'consent' ? 'Record consent event' : 'Add follow-up'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (kind == 'consent') ...[
          const Text('This records a staff action; it does not collect a signed consent form or restrict access.'),
          DropdownButton<String>(value: consent, items: const [DropdownMenuItem(value: 'documented', child: Text('Documented')), DropdownMenuItem(value: 'withdrawn', child: Text('Withdrawn'))], onChanged: (v) => update(() => consent = v!)),
        ],
        TextField(controller: first, decoration: InputDecoration(labelText: kind == 'sessions' ? 'Label' : kind == 'consent' ? 'Protocol version' : 'Summary')),
        TextField(controller: second, decoration: InputDecoration(labelText: kind == 'sessions' ? 'Scheduled date (YYYY-MM-DD, optional)' : 'Note (optional)')),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        TextButton(onPressed: () {
          final value = first.text.trim();
          if (value.isEmpty) return;
          Navigator.pop(ctx, kind == 'sessions' ? {'label': value, if (second.text.trim().isNotEmpty) 'scheduled_date': second.text.trim()}
            : kind == 'consent' ? {'status': consent, 'protocol_version': value, 'note': second.text.trim()}
            : {'summary': value, 'note': second.text.trim(), 'state': 'open'});
        }, child: const Text('Save'))],
    )));
    first.dispose(); second.dispose();
    if (body == null || !mounted) return;
    try { await ref.read(backendApiProvider).createStudyItem(ref.read(patientProvider)!.id, kind, body); await load(); }
    on BackendException catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
  }
  Future<void> mark(Map item) async {
    final data = kind == 'sessions' ? {'completed_at': DateTime.now().toUtc().toIso8601String()} : {'state': 'resolved'};
    try { await ref.read(backendApiProvider).updateStudyItem(ref.read(patientProvider)!.id, kind, item['id'] as int, data); await load(); }
    on BackendException catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Study records')),
    body: Column(children: [
      DropdownButton<String>(value: kind, items: const [DropdownMenuItem(value: 'sessions', child: Text('Assessments')), DropdownMenuItem(value: 'consent', child: Text('Consent events')), DropdownMenuItem(value: 'follow-ups', child: Text('Follow-ups'))],
        onChanged: (v) { if (v != null) { setState(() => kind = v); load(); } }),
      Expanded(child: loading ? const Center(child: CircularProgressIndicator()) : error != null ? Center(child: Text(error!)) : items.isEmpty
        ? const Center(child: Text('No records.')) : ListView.builder(itemCount: items.length, itemBuilder: (context, index) {
          final item = items[index] as Map;
          return ListTile(title: Text('${item['label'] ?? item['summary'] ?? item['status']}'),
            subtitle: Text('${item['scheduled_date'] ?? item['protocol_version'] ?? item['state'] ?? ''} ${item['note'] ?? ''}'),
            trailing: kind == 'consent' ? null : TextButton(onPressed: () => mark(item), child: Text(kind == 'sessions' ? (item['completed_at'] == null ? 'Complete' : 'Completed') : (item['state'] == 'open' ? 'Resolve' : 'Resolved'))));
        })),
    ]),
    floatingActionButton: FloatingActionButton(onPressed: loading ? null : add, child: const Icon(Icons.add)),
  );
}
