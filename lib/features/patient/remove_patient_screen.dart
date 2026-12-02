import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/patient.dart';
import '../../core/services/providers.dart';

class RemovePatientScreen extends ConsumerStatefulWidget {
  const RemovePatientScreen({super.key});

  @override
  ConsumerState<RemovePatientScreen> createState() => _RemovePatientScreenState();
}

class _RemovePatientScreenState extends ConsumerState<RemovePatientScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  final bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text.trim().toLowerCase();
      });
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _confirmAndRemovePatient(Patient patient) {
    bool isDeleting = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            void handleDelete() async {
              setStateDialog(() {
                isDeleting = true;
              });

              // Perform backend deletion
              final success = await ref.read(patientsListProvider.notifier).removePatient(patient.id);

              if (!mounted) return;

              if (success) {
                // If the deleted patient was the currently selected patient, clear selected state
                final currentSelected = ref.read(patientProvider);
                if (currentSelected != null && currentSelected.id == patient.id) {
                  ref.read(patientProvider.notifier).clearPatient();
                  ref.read(sessionManagerProvider.notifier).currentPatient = null;
                }

                Navigator.of(dialogContext).pop();

                ScaffoldMessenger.of(this.context).showSnackBar(
                  SnackBar(
                    content: Text('Patient ${patient.name} removed successfully.'),
                    backgroundColor: const Color(0xFF15803D),
                  ),
                );
              } else {
                setStateDialog(() {
                  isDeleting = false;
                });

                ScaffoldMessenger.of(this.context).showSnackBar(
                  const SnackBar(
                    content: Text('Unable to remove patient. Please try again.'),
                    backgroundColor: Color(0xFFC32A1F),
                  ),
                );
              }
            }

            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(
                      color: Color(0xFFFFF1F2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.warning_amber_rounded, color: Color(0xFFC32A1F), size: 22),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'Remove Patient?',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Color(0xFF1B2A47)),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Are you sure you want to remove:',
                    style: TextStyle(fontSize: 14, color: Color(0xFF64748B)),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          patient.name,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1B2A47),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Patient ID: ${patient.id}',
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'This action cannot be undone.',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFC32A1F),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: isDeleting ? null : () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
                ),
                ElevatedButton(
                  onPressed: isDeleting ? null : handleDelete,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFC32A1F),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  ),
                  child: isDeleting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('Remove', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final patientsList = ref.watch(patientsListProvider).value ?? [];

    final filteredPatients = patientsList.where((patient) {
      if (_searchQuery.isEmpty) return true;
      return patient.name.toLowerCase().contains(_searchQuery) ||
          patient.id.toLowerCase().contains(_searchQuery);
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: const Color(0xFF1B2A47),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // --- Header ---
              RichText(
                text: const TextSpan(
                  text: 'Remove ',
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1B2A47),
                    letterSpacing: -0.5,
                  ),
                  children: [
                    TextSpan(
                      text: 'Patient',
                      style: TextStyle(
                        color: Color(0xFFC32A1F),
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Select a patient to remove from the system.',
                style: TextStyle(
                  fontSize: 15,
                  color: Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 20),

              // --- Search Bar ---
              TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'Search patients...',
                  prefixIcon: const Icon(Icons.search, color: Color(0xFF64748B)),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, color: Color(0xFF64748B)),
                          onPressed: () {
                            _searchController.clear();
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(color: Color(0xFFC32A1F), width: 1.5),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // --- Patients List / States ---
              Expanded(
                child: _isLoading
                    ? const Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            CircularProgressIndicator(color: Color(0xFFC32A1F)),
                            SizedBox(height: 16),
                            Text('Loading patients...', style: TextStyle(color: Color(0xFF64748B))),
                          ],
                        ),
                      )
                    : filteredPatients.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(20),
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFFFF1F2),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(Icons.person_off_outlined, size: 48, color: Color(0xFFC32A1F)),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  patientsList.isEmpty ? 'No patients found.' : 'No matching patients found.',
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF1B2A47),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  patientsList.isEmpty
                                      ? 'There are currently no patient records stored.'
                                      : 'Try adjusting your search query.',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: Color(0xFF64748B)),
                                ),
                                const SizedBox(height: 24),
                                if (patientsList.isEmpty)
                                  ElevatedButton.icon(
                                    onPressed: () => context.push('/add_patient'),
                                    icon: const Icon(Icons.add),
                                    label: const Text('Add Patient'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFFC32A1F),
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    ),
                                  ),
                              ],
                            ),
                          )
                        : ListView.separated(
                            itemCount: filteredPatients.length,
                            separatorBuilder: (context, index) => const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              final patient = filteredPatients[index];
                              final isSelected = ref.watch(patientProvider)?.id == patient.id;

                                return Container(
                                  decoration: BoxDecoration(
                                    color: isSelected ? const Color(0xFFFFF5F5) : Colors.white,
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: isSelected ? const Color(0xFFFCA5A5) : const Color(0xFFE2E8F0),
                                      width: isSelected ? 1.5 : 1.0,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: isSelected
                                            ? const Color(0xFFC32A1F).withOpacity(0.06)
                                            : Colors.black.withOpacity(0.02),
                                        blurRadius: 10,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                child: Padding(
                                  padding: const EdgeInsets.all(16.0),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 48,
                                        height: 48,
                                        decoration: BoxDecoration(
                                          color: isSelected ? const Color(0xFFFEE2E2) : const Color(0xFFEEF2FF),
                                          shape: BoxShape.circle,
                                        ),
                                        child: Center(
                                          child: Text(
                                            patient.name.isNotEmpty ? patient.name.trim().split(RegExp(r'\s+')).map((e) => e.isNotEmpty ? e[0] : '').take(2).join('').toUpperCase() : 'P',
                                            style: TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w800,
                                              color: isSelected ? const Color(0xFFC32A1F) : const Color(0xFF4338CA),
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    patient.name,
                                                    style: const TextStyle(
                                                      fontSize: 16,
                                                      fontWeight: FontWeight.bold,
                                                      color: Color(0xFF1B2A47),
                                                    ),
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                                if (isSelected) ...[
                                                  const SizedBox(width: 8),
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: const Color(0xFFFFF1F2),
                                                      borderRadius: BorderRadius.circular(8),
                                                    ),
                                                    child: const Text(
                                                      'Active',
                                                      style: TextStyle(
                                                        color: Color(0xFFC32A1F),
                                                        fontSize: 10,
                                                        fontWeight: FontWeight.bold,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              'Patient ID: ${patient.id}',
                                              style: const TextStyle(
                                                fontSize: 13,
                                                color: Color(0xFF64748B),
                                              ),
                                            ),
                                            if (patient.dateOfBirth != null || patient.gender != null) ...[
                                              const SizedBox(height: 2),
                                              Text(
                                                [
                                                  if (patient.gender != null) patient.gender,
                                                  if (patient.dateOfBirth != null) 'DOB: ${patient.dateOfBirth}',
                                                ].join(' • '),
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: Color(0xFF94A3B8),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                      // --- Delete Button ---
                                      IconButton(
                                        icon: Container(
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFFFF1F2),
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                          child: const Icon(
                                            Icons.delete_outline_rounded,
                                            color: Color(0xFFC32A1F),
                                            size: 20,
                                          ),
                                        ),
                                        onPressed: () => _confirmAndRemovePatient(patient),
                                        tooltip: 'Remove Patient',
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
