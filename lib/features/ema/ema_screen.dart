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
  void initState() {
    super.initState();
    Future.microtask(load);
  }

  @override
  void dispose() {
    for (final c in controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> load() async {
    final patient = ref.read(patientProvider);
    if (patient == null) {
      if (mounted)
        setState(() {
          error = 'Select a patient first.';
          loading = false;
        });
      return;
    }
    patientId = patient.id;
    ownerId = ref.read(emaOwnerIdProvider);
    if (ownerId == null) {
      if (mounted)
        setState(() {
          error = 'Sign in again to collect EMA.';
          loading = false;
        });
      return;
    }
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final saved = await ref
          .read(emaPendingStoreProvider)
          .read(ownerId!, patient.id);
      if (saved != null) {
        final savedForm = Map<String, dynamic>.from(saved['form'] as Map);
        final savedPayload = Map<String, dynamic>.from(saved['payload'] as Map);
        final savedAnswers = Map<String, dynamic>.from(
          savedPayload['answers'] as Map,
        );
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
            if (value is num) answers[id] = value;
          } else {
            answers[id] = value;
          }
        }
        forms = [savedForm];
        setState(() {
          error =
              'An earlier submission awaits confirmation. Retry it before starting another.';
          loading = false;
        });
        return;
      }
    } catch (_) {
      if (mounted)
        setState(() {
          error =
              'Could not read the secure submission queue. Try again before submitting.';
          loading = false;
        });
      return;
    }
    try {
      final response = await ref
          .read(authClientProvider)
          .get(
            Uri.parse(
              '${Environment.baseUrl}/data/patients/${patient.id}/ema/questionnaires/',
            ),
          );
      if (response.statusCode != 200) throw Exception();
      final data = jsonDecode(response.body);
      if (data is! List) throw Exception();
      if (mounted)
        setState(() {
          forms = data;
          if (forms.length == 1) form = Map<String, dynamic>.from(forms.first);
        });
    } catch (_) {
      if (mounted)
        setState(
          () => error =
              'Could not load questionnaires. Check your connection and try again.',
        );
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  String uuid() {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  Future<void> submit() async {
    if (submitting || form == null || patientId == null) return;
    if (ref.read(emaOwnerIdProvider) != ownerId) {
      setState(
        () =>
            error = 'The signed-in account changed. Reopen this questionnaire.',
      );
      return;
    }
    if (ref.read(patientProvider)?.id != patientId) {
      setState(
        () =>
            error = 'The selected patient changed. Reopen this questionnaire.',
      );
      return;
    }
    final questions = form!['questions'];
    if (questions is! List || questions.isEmpty) {
      setState(() => error = 'This questionnaire has no questions.');
      return;
    }
    final values = <String, dynamic>{};
    for (final raw in questions) {
      if (raw is! Map ||
          raw['id'] is! String ||
          raw['type'] is! String ||
          raw['label'] is! String) {
        setState(() => error = 'This questionnaire has an unsupported format.');
        return;
      }
      final id = raw['id'] as String;
      final type = raw['type'];
      dynamic value = answers[id];
      if (type == 'text' || type == 'integer' || type == 'decimal') {
        final text = (controllers[id]?.text ?? answers[id]?.toString() ?? '')
            .trim();
        value = text.isEmpty
            ? null
            : type == 'integer'
            ? int.tryParse(text)
            : type == 'decimal'
            ? num.tryParse(text)
            : text;
        if (text.isNotEmpty && value == null) {
          setState(() => error = 'Enter a valid number for ${raw['label']}.');
          return;
        }
      }
      if (pending == null &&
          (value == null || value == '' || value is List && value.isEmpty)) {
        final message = 'Please answer ${raw['label']}.';
        setState(() => error = message);
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
        return;
      }
      if (value is num &&
          ((raw['min'] is num && value < raw['min']) ||
              (raw['max'] is num && value > raw['max']))) {
        setState(
          () => error =
              'The answer for ${raw['label']} is outside the permitted range.',
        );
        return;
      }
      if (value != null && value != '' && !(value is List && value.isEmpty))
        values[id] = value;
    }
    if (pending == null && values.isEmpty) {
      setState(() => error = 'Please answer at least one question.');
      return;
    }
    pending ??= {
      'submission_id': uuid(),
      'questionnaire_id': form!['id'],
      'completed_at': DateTime.now().toUtc().toIso8601String(),
      'answers': values,
    };
    setState(() {
      submitting = true;
      error = null;
    });
    try {
      await ref.read(emaPendingStoreProvider).write(ownerId!, patientId!, {
        'form': form,
        'payload': pending,
      });
    } catch (_) {
      if (mounted)
        setState(() {
          submitting = false;
          error =
              'Could not securely save this submission for retry. No response was sent.';
        });
      return;
    }
    try {
      final response = await ref
          .read(authClientProvider)
          .post(
            Uri.parse(
              '${Environment.baseUrl}/data/patients/$patientId/ema/submissions/',
            ),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(pending),
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 404) {
        if (mounted) {
          setState(
            () => error =
                'This questionnaire is no longer available. Your answers remain securely saved; contact the study administrator.',
          );
        }
        return;
      }
      if (response.statusCode == 400) {
        await ref.read(emaPendingStoreProvider).delete(ownerId!, patientId!);
        if (mounted)
          setState(() {
            pending = null;
            error =
                'The server could not accept these answers. Review them and try again.';
          });
        return;
      }
      if (response.statusCode != 200 && response.statusCode != 201)
        throw Exception();
      final receipt = jsonDecode(response.body);
      if (receipt is! Map ||
          receipt['id'] == null ||
          receipt['submission_id'] != pending!['submission_id'])
        throw Exception();
      await ref.read(emaPendingStoreProvider).delete(ownerId!, patientId!);
      if (mounted) setState(() => submitted = true);
    } catch (_) {
      if (mounted)
        setState(
          () => error =
              'Submission could not be confirmed. Your answers are retained; retry to check or complete the submission.',
        );
    } finally {
      if (mounted) setState(() => submitting = false);
    }
  }

  static const _red = Color(0xFFB52B23);
  static const _ink = Color(0xFF131A35);
  static const _border = Color(0xFFEBC4C2);

  bool _answered(Map q) {
    final id = q['id'] as String;
    final value = answers[id];
    final text = controllers[id]?.text.trim() ?? '';
    return text.isNotEmpty ||
        (value != null && value != '' && (value is! List || value.isNotEmpty));
  }

  Widget _choice(
    String label,
    bool selected,
    VoidCallback? onTap, {
    double minWidth = 64,
  }) {
    return ConstrainedBox(
      constraints: BoxConstraints(minWidth: minWidth, maxWidth: 240),
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: selected ? Colors.white : _ink,
          backgroundColor: selected ? _red : Colors.white,
          side: BorderSide(color: selected ? _red : _border),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: Text(label, textAlign: TextAlign.center),
      ),
    );
  }

  Widget _question(Map q, int index) {
    final id = q['id'] as String;
    final type = q['type'];
    final locked = pending != null || submitting;
    final value = answers[id];
    Widget input;
    final min = q['min'];
    final max = q['max'];
    if (type == 'integer' &&
        min is int &&
        max is int &&
        max >= min &&
        max - min <= 20) {
      input = Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: WrapAlignment.center,
        children: [
          for (var n = min; n <= max; n++)
            _choice(
              '$n',
              value == n,
              locked
                  ? null
                  : () => setState(() {
                      answers[id] = n;
                      controllers[id]?.text = '$n';
                    }),
            ),
        ],
      );
    } else if (type == 'text' || type == 'integer' || type == 'decimal') {
      final controller = controllers.putIfAbsent(
        id,
        () => TextEditingController(),
      );
      input = TextField(
        controller: controller,
        enabled: !locked,
        maxLines: type == 'text' ? 3 : 1,
        keyboardType: type == 'text'
            ? TextInputType.multiline
            : const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          hintText: type == 'text'
              ? 'Write your answer here...'
              : 'Enter a number',
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    } else if (type == 'boolean') {
      input = Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _choice(
            'Yes',
            value == true,
            locked ? null : () => setState(() => answers[id] = true),
            minWidth: 100,
          ),
          _choice(
            'No',
            value == false,
            locked ? null : () => setState(() => answers[id] = false),
            minWidth: 100,
          ),
        ],
      );
    } else {
      final options = (q['options'] as List).cast<Map>();
      final selected = type == 'multiple_choice'
          ? List<String>.from(value ?? [])
          : <String>[];
      input = Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final option in options)
            _choice(
              option['label'] as String,
              type == 'multiple_choice'
                  ? selected.contains(option['value'])
                  : value == option['value'],
              locked
                  ? null
                  : () => setState(() {
                      if (type == 'multiple_choice') {
                        final choice = option['value'] as String;
                        if (selected.contains(choice)) {
                          selected.remove(choice);
                        } else {
                          selected.add(choice);
                        }
                        answers[id] = selected;
                      } else {
                        answers[id] = option['value'];
                      }
                    }),
            ),
        ],
      );
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFF5E2E1)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D9B4C4C),
            blurRadius: 14,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFFCE0DA),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${index + 1}',
                  style: const TextStyle(
                    color: _red,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  q['label'] as String,
                  style: const TextStyle(
                    color: _ink,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          input,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final questions = form?['questions'];
    final supported =
        questions is List &&
        questions.isNotEmpty &&
        questions.every(
          (q) =>
              q is Map &&
              q['id'] is String &&
              q['label'] is String &&
              [
                'text',
                'integer',
                'decimal',
                'boolean',
                'single_choice',
                'multiple_choice',
              ].contains(q['type']) &&
              (!(q['type'] == 'single_choice' ||
                      q['type'] == 'multiple_choice') ||
                  q['options'] is List &&
                      (q['options'] as List).isNotEmpty &&
                      (q['options'] as List).every(
                        (o) =>
                            o is Map &&
                            o['value'] is String &&
                            o['label'] is String,
                      )),
        );
    final count = supported
        ? questions.where((q) => _answered(q as Map)).length
        : 0;
    final content = <Widget>[];
    if (error != null) {
      content.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(error!, style: const TextStyle(color: _red)),
        ),
      );
      if (forms.isEmpty)
        content.add(TextButton(onPressed: load, child: const Text('Retry')));
    }
    if (forms.isEmpty && error == null)
      content.add(const Text('No questionnaire is assigned to this patient.'));
    if (forms.length > 1 && form == null) {
      for (final item in forms) {
        content.add(
          ListTile(
            title: Text(item['title']),
            subtitle: Text('Version ${item['version']}'),
            onTap: () => setState(() => form = Map<String, dynamic>.from(item)),
          ),
        );
      }
    }
    if (form != null) {
      content.add(
        Container(
          padding: const EdgeInsets.all(18),
          margin: const EdgeInsets.only(bottom: 20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const CircleAvatar(
                    backgroundColor: Color(0xFFFFEDE1),
                    child: Icon(
                      Icons.assignment_outlined,
                      color: Color(0xFFE78D43),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      form!['title'] ?? 'Questionnaire',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text('Please answer all questions.'),
              const SizedBox(height: 16),
              if (supported)
                Row(
                  children: [
                    Text('$count of ${questions.length} answered'),
                    const SizedBox(width: 12),
                    Expanded(
                      child: LinearProgressIndicator(
                        value: count / questions.length,
                        color: const Color(0xFFEAA8AD),
                        backgroundColor: const Color(0xFFF8E6E8),
                        minHeight: 8,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      );
      if (!supported) {
        content.add(
          const Text(
            'This questionnaire cannot be displayed. Please contact the study administrator.',
          ),
        );
      } else {
        String? section;
        for (var i = 0; i < questions.length; i++) {
          final q = questions[i] as Map;
          final next = q['section'];
          if (next is String && next.isNotEmpty && next != section) {
            section = next;
            content.add(
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFFCE9E8),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  next,
                  style: const TextStyle(
                    color: _ink,
                    fontWeight: FontWeight.w800,
                    fontSize: 17,
                  ),
                ),
              ),
            );
          }
          content.add(_question(q, i));
        }
        if (pending != null)
          content.add(
            const Text(
              'Answers are locked while this submission awaits confirmation.',
            ),
          );
        content.add(const SizedBox(height: 12));
        content.add(
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: submitting ? null : submit,
              icon: const Icon(Icons.check),
              style: ElevatedButton.styleFrom(
                backgroundColor: _red,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              label: Text(
                submitting
                    ? 'Submitting…'
                    : pending == null
                    ? 'Submit EMA'
                    : 'Retry submission',
              ),
            ),
          ),
        );
      }
    }
    return Scaffold(
      backgroundColor: const Color(0xFFFFF6F6),
      appBar: AppBar(
        title: const Text('Collect EMA'),
        foregroundColor: _red,
        backgroundColor: const Color(0xFFFFF6F6),
      ),
      body: SafeArea(
        child: loading
            ? const Center(child: CircularProgressIndicator())
            : submitted
            ? const Center(
                child: Text(
                  'Responses saved successfully.',
                  style: TextStyle(
                    color: Color(0xFF15803D),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              )
            : ListView(padding: const EdgeInsets.all(20), children: content),
      ),
    );
  }
}
