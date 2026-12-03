import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/auth_client.dart';
import '../../core/services/providers.dart';
import '../../core/constants/environment.dart';
import 'ema_pending_store.dart';

class EmaScreen extends ConsumerStatefulWidget {
  const EmaScreen({super.key});
  @override
  ConsumerState<EmaScreen> createState() => _EmaScreenState();
}
class _EmaScreenState extends ConsumerState<EmaScreen> {
  List<dynamic> forms = [];
  Map<String, dynamic>? form;
  final answers = <String, dynamic>{};
  final controllers = <String, TextEditingController>{};
  bool loading = true, submitting = false, submitted = false;
  String? error;
  Map<String, dynamic>? pending;
  String? patientId;
  String? ownerId;
  @override
  void initState() { super.initState(); Future.microtask(load); }
  @override
  void dispose() { for (final c in controllers.values) { c.dispose(); } super.dispose(); }
  Future<void> load() async {
    final patient = ref.read(patientProvider);
    if (patient == null) { if (mounted) setState(() { error = 'Select a patient first.'; loading = false; }); return; }
    patientId = patient.id;
    ownerId = ref.read(emaOwnerIdProvider);
    if (ownerId == null) { if (mounted) setState(() { error = 'Sign in again to collect EMA.'; loading = false; }); return; }
    setState(() { loading = true; error = null; });
    try {
      final saved = await ref.read(emaPendingStoreProvider).read(ownerId!, patient.id);
      if (saved != null) {
        final savedForm = Map<String, dynamic>.from(saved['form'] as Map);
        final savedPayload = Map<String, dynamic>.from(saved['payload'] as Map);
        final savedAnswers = Map<String, dynamic>.from(savedPayload['answers'] as Map);
        if (!mounted) return;
        form = savedForm;
        pending = savedPayload;
        for (final raw in savedForm['questions'] as List) {
          final q = raw as Map;
          final id = q['id'] as String;
          final value = savedAnswers[id];
          if (value == null) continue;
          if (['text', 'integer', 'decimal'].contains(q['type'])) {
            controllers[id] = TextEditingController(text: value.toString());
          } else { answers[id] = value; }
        }
        forms = [savedForm];
        setState(() { error = 'An earlier submission awaits confirmation. Retry it before starting another.'; loading = false; });
        return;
      }
    } catch (_) {
      if (mounted) setState(() { error = 'Could not read the secure submission queue. Try again before submitting.'; loading = false; });
      return;
    }
    try {
      final response = await ref.read(authClientProvider).get(Uri.parse('${Environment.baseUrl}/data/patients/${patient.id}/ema/questionnaires/'));
      if (response.statusCode != 200) throw Exception();
      final data = jsonDecode(response.body);
      if (data is! List) throw Exception();
      if (mounted) setState(() { forms = data; if (forms.length == 1) form = Map<String, dynamic>.from(forms.first); });
    } catch (_) { if (mounted) setState(() => error = 'Could not load questionnaires. Check your connection and try again.'); }
    finally { if (mounted) setState(() => loading = false); }
  }
  String uuid() {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64; bytes[8] = (bytes[8] & 63) | 128;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0,8)}-${hex.substring(8,12)}-${hex.substring(12,16)}-${hex.substring(16,20)}-${hex.substring(20)}';
  }
  Future<void> submit() async {
    if (submitting || form == null || patientId == null) return;
    if (ref.read(emaOwnerIdProvider) != ownerId) { setState(() => error = 'The signed-in account changed. Reopen this questionnaire.'); return; }
    if (ref.read(patientProvider)?.id != patientId) { setState(() => error = 'The selected patient changed. Reopen this questionnaire.'); return; }
    final questions = form!['questions'];
    if (questions is! List || questions.isEmpty) { setState(() => error = 'This questionnaire has no questions.'); return; }
    final values = <String, dynamic>{};
    for (final raw in questions) {
      if (raw is! Map || raw['id'] is! String || raw['type'] is! String || raw['label'] is! String) { setState(() => error = 'This questionnaire has an unsupported format.'); return; }
      final id = raw['id'] as String;
      final type = raw['type'];
      dynamic value = answers[id];
      if (type == 'text' || type == 'integer' || type == 'decimal') {
        final text = controllers[id]?.text.trim() ?? '';
        value = text.isEmpty ? null : type == 'integer' ? int.tryParse(text) : type == 'decimal' ? num.tryParse(text) : text;
        if (text.isNotEmpty && value == null) { setState(() => error = 'Enter a valid number for ${raw['label']}.'); return; }
      }
      if (raw['required'] == true && (value == null || value == '' || value is List && value.isEmpty)) { setState(() => error = 'Please answer ${raw['label']}.'); return; }
      if (value is num && ((raw['min'] is num && value < raw['min']) || (raw['max'] is num && value > raw['max']))) { setState(() => error = 'The answer for ${raw['label']} is outside the permitted range.'); return; }
      if (value != null && value != '' && !(value is List && value.isEmpty)) values[id] = value;
    }
    if (values.isEmpty) { setState(() => error = 'Please answer at least one question.'); return; }
    pending ??= {'submission_id': uuid(), 'questionnaire_id': form!['id'], 'completed_at': DateTime.now().toUtc().toIso8601String(), 'answers': values};
    setState(() { submitting = true; error = null; });
    try {
      await ref.read(emaPendingStoreProvider).write(ownerId!, patientId!, {'form': form, 'payload': pending});
    } catch (_) {
      if (mounted) setState(() { submitting = false; error = 'Could not securely save this submission for retry. No response was sent.'; });
      return;
    }
    try {
      final response = await ref.read(authClientProvider).post(Uri.parse('${Environment.baseUrl}/data/patients/$patientId/ema/submissions/'), headers: {'Content-Type': 'application/json'}, body: jsonEncode(pending)).timeout(const Duration(seconds: 20));
      if (response.statusCode == 400 || response.statusCode == 404) {
        await ref.read(emaPendingStoreProvider).delete(ownerId!, patientId!);
        if (mounted) setState(() { pending = null; error = 'The server could not accept these answers. Review them and try again.'; });
        return;
      }
      if (response.statusCode != 200 && response.statusCode != 201) throw Exception();
      final receipt = jsonDecode(response.body);
      if (receipt is! Map || receipt['id'] == null || receipt['submission_id'] != pending!['submission_id']) throw Exception();
      await ref.read(emaPendingStoreProvider).delete(ownerId!, patientId!);
      if (mounted) setState(() => submitted = true);
    } catch (_) { if (mounted) setState(() => error = 'Submission could not be confirmed. Your answers are retained; retry to check or complete the submission.'); }
    finally { if (mounted) setState(() => submitting = false); }
  }
  Widget question(Map q) {
    final id = q['id'] as String;
    final type = q['type'];
    final locked = pending != null;
    final label = '${q['label']}${q['required'] == true ? ' *' : ''}';
    if (type == 'text' || type == 'integer' || type == 'decimal') {
      final controller = controllers.putIfAbsent(id, () => TextEditingController());
      return TextField(controller: controller, enabled: !locked && !submitting, keyboardType: type == 'text' ? TextInputType.multiline : const TextInputType.numberWithOptions(decimal: true, signed: true), maxLines: type == 'text' ? 3 : 1, decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()));
    }
    if (type == 'boolean') return DropdownButtonFormField<bool>(initialValue: answers[id] as bool?, decoration: InputDecoration(labelText: label), items: const [DropdownMenuItem(value: true, child: Text('Yes')), DropdownMenuItem(value: false, child: Text('No'))], onChanged: locked ? null : (v) => setState(() => answers[id] = v));
    final options = q['options'];
    if ((type == 'single_choice' || type == 'multiple_choice') && options is List && options.every((o) => o is Map && o['value'] is String && o['label'] is String)) {
      if (type == 'single_choice') return DropdownButtonFormField<String>(initialValue: answers[id] as String?, isExpanded: true, decoration: InputDecoration(labelText: label), items: options.map((o) => DropdownMenuItem<String>(value: o['value'], child: Text(o['label']))).toList(), onChanged: locked ? null : (v) => setState(() => answers[id] = v));
      final selected = List<String>.from(answers[id] ?? []);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(label), for (final option in options) CheckboxListTile(contentPadding: EdgeInsets.zero, title: Text(option['label']), value: selected.contains(option['value']), onChanged: locked ? null : (checked) => setState(() { if (checked == true) { selected.add(option['value']); } else { selected.remove(option['value']); } answers[id] = selected; }))]);
    }
    return const Text('This question type is not supported.');
  }
  @override
  Widget build(BuildContext context) {
    final questions = form?['questions'];
    final supported = questions is List && questions.isNotEmpty && questions.every((q) => q is Map && q['id'] is String && q['label'] is String && ['text','integer','decimal','boolean','single_choice','multiple_choice'].contains(q['type']) && (!(q['type'] == 'single_choice' || q['type'] == 'multiple_choice') || q['options'] is List && (q['options'] as List).isNotEmpty && (q['options'] as List).every((o) => o is Map && o['value'] is String && o['label'] is String)));
    return Scaffold(appBar: AppBar(title: const Text('Collect EMA')), body: SafeArea(child: loading ? const Center(child: CircularProgressIndicator()) : submitted ? const Center(child: Text('Responses saved successfully.', style: TextStyle(color: Color(0xFF15803D), fontWeight: FontWeight.bold))) : ListView(padding: const EdgeInsets.all(24), children: [
      if (error != null) ...[Text(error!, style: const TextStyle(color: Color(0xFFC32A1F))), const SizedBox(height: 12), if (forms.isEmpty) TextButton(onPressed: load, child: const Text('Retry'))],
      if (forms.isEmpty && error == null) const Text('No questionnaire is assigned to this patient.'),
      if (forms.length > 1 && form == null) for (final item in forms) ListTile(title: Text(item['title']), subtitle: Text('Version ${item['version']}'), onTap: () => setState(() => form = Map<String, dynamic>.from(item))),
      if (form != null) ...[Text(form!['title'] ?? 'Questionnaire', style: Theme.of(context).textTheme.headlineSmall), const SizedBox(height: 8), const Text('Answer the questions you are comfortable answering. Please answer at least one.'), const SizedBox(height: 20),
        if (!supported) const Text('This questionnaire cannot be displayed. Please contact the study administrator.') else ...[for (final q in questions) Padding(padding: const EdgeInsets.only(bottom: 20), child: question(q)),
        if (pending != null) const Text('Answers are locked while this submission awaits confirmation.'),
        const SizedBox(height: 16), ElevatedButton(onPressed: submitting ? null : submit, child: Text(submitting ? 'Submitting…' : pending == null ? 'Submit responses' : 'Retry submission'))]],
    ])));
  }
}
