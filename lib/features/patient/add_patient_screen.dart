import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/services/providers.dart';

class AddPatientScreen extends ConsumerStatefulWidget {
  const AddPatientScreen({super.key});

  @override
  ConsumerState<AddPatientScreen> createState() => _AddPatientScreenState();
}

class _AddPatientScreenState extends ConsumerState<AddPatientScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _dobController = TextEditingController();
  final _deviceIdController = TextEditingController();
  final _diagnosisNotesController = TextEditingController();
  final _notesController = TextEditingController();

  String _selectedGender = 'Select gender';
  String _selectedSubstance = 'Select substance type';
  bool _isSubmitting = false;
  String? _errorMessage;

  final List<String> _genderOptions = [
    'Select gender',
    'Male',
    'Female',
    'Other',
    'Prefer not to say',
  ];

  final List<String> _substanceOptions = [
    'Select substance type',
    'Alcohol',
    'Opioids',
    'Cannabis',
    'Stimulants',
    'Benzodiazepines',
    'Tobacco',
    'Polysubstance',
    'Other',
  ];

  @override
  void dispose() {
    _nameController.dispose();
    _dobController.dispose();
    _deviceIdController.dispose();
    _diagnosisNotesController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _selectDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime(1995),
      firstDate: DateTime(1920),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() {
        _dobController.text =
            "${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}";
      });
    }
  }

  void _submitForm() async {
    setState(() {
      _errorMessage = null;
    });

    if (!_formKey.currentState!.validate()) {
      return;
    }

    final name = _nameController.text.trim();
    final dob = _dobController.text.trim();
    final deviceId = _deviceIdController.text.trim();
    final diagnosisNotes = _diagnosisNotesController.text.trim();
    final notes = _notesController.text.trim();

    String? genderValue;
    if (_selectedGender != 'Select gender') {
      final Map<String, String> gMap = {
        'Male': 'male',
        'Female': 'female',
        'Other': 'other',
        'Prefer not to say': 'prefer_not_to_say',
      };
      genderValue = gMap[_selectedGender] ?? _selectedGender.toLowerCase();
    }

    String? substanceValue;
    if (_selectedSubstance != 'Select substance type') {
      substanceValue = _selectedSubstance.toLowerCase();
    }

    setState(() {
      _isSubmitting = true;
    });

    try {
      final newPatient = await ref.read(patientsListProvider.notifier).createPatient(
        name: name,
        dateOfBirth: dob.isNotEmpty ? dob : null,
        gender: genderValue,
        deviceId: deviceId.isNotEmpty ? deviceId : null,
        substanceType: substanceValue,
        diagnosisNotes: diagnosisNotes.isNotEmpty ? diagnosisNotes : null,
        notes: notes.isNotEmpty ? notes : null,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Patient "${newPatient.name}" registered successfully.'),
          backgroundColor: const Color(0xFF15803D),
        ),
      );

      context.pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = e.toString().replaceAll('Exception: ', '');
      });
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFAFBFE),
      body: Stack(
        children: [
          // ── Background blobs ──
          Positioned(
            top: -60,
            right: -60,
            child: Container(
              width: 280,
              height: 280,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFFFFE4E6).withOpacity(0.7),
                    const Color(0xFFFFE4E6).withOpacity(0.0),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -40,
            left: -60,
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFFE0E7FF).withOpacity(0.5),
                    const Color(0xFFE0E7FF).withOpacity(0.0),
                  ],
                ),
              ),
            ),
          ),

          // ── Main content ──
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: Form(
                      key: _formKey,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 8),
                            // ── Back button ──
                            _buildBackButton(),
                            const SizedBox(height: 4),

                            // ── Header with illustration ──
                            _buildHeader(),
                            const SizedBox(height: 24),

                            // ── Error banner ──
                            if (_errorMessage != null) ...[
                              _buildErrorBanner(),
                              const SizedBox(height: 20),
                            ],

                            // ── Full Name ──
                            _buildFormCard(
                              icon: Icons.person_rounded,
                              iconBgColor: const Color(0xFFFFE4E6),
                              iconColor: const Color(0xFFE11D48),
                              label: 'Full Name *',
                              child: TextFormField(
                                controller: _nameController,
                                enabled: !_isSubmitting,
                                textCapitalization: TextCapitalization.words,
                                validator: (val) {
                                  if (val == null || val.trim().isEmpty) {
                                    return 'Please enter patient full name.';
                                  }
                                  return null;
                                },
                                style: const TextStyle(fontSize: 15, color: Color(0xFF0F172A)),
                                decoration: _fieldDecoration('Enter full name (e.g. Rahul Mehta)'),
                              ),
                            ),
                            const SizedBox(height: 14),

                            // ── Date of Birth ──
                            _buildFormCard(
                              icon: Icons.calendar_month_rounded,
                              iconBgColor: const Color(0xFFDBEAFE),
                              iconColor: const Color(0xFF2563EB),
                              label: 'Date of Birth',
                              child: TextFormField(
                                controller: _dobController,
                                readOnly: true,
                                onTap: _isSubmitting ? null : _selectDate,
                                style: const TextStyle(fontSize: 15, color: Color(0xFF0F172A)),
                                decoration: _fieldDecoration('Select date of birth').copyWith(
                                  suffixIcon: const Icon(Icons.calendar_today_rounded, color: Color(0xFF94A3B8), size: 20),
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),

                            // ── Gender ──
                            _buildFormCard(
                              icon: Icons.wc_rounded,
                              iconBgColor: const Color(0xFFD1FAE5),
                              iconColor: const Color(0xFF059669),
                              label: 'Gender',
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: _selectedGender,
                                  isExpanded: true,
                                  icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xFF64748B)),
                                  style: const TextStyle(fontSize: 15, color: Color(0xFF0F172A)),
                                  items: _genderOptions
                                      .map((val) => DropdownMenuItem(
                                            value: val,
                                            child: Text(
                                              val,
                                              style: TextStyle(
                                                fontSize: 15,
                                                color: val == 'Select gender'
                                                    ? const Color(0xFF94A3B8)
                                                    : const Color(0xFF0F172A),
                                              ),
                                            ),
                                          ))
                                      .toList(),
                                  onChanged: _isSubmitting
                                      ? null
                                      : (newVal) {
                                          if (newVal != null) {
                                            setState(() {
                                              _selectedGender = newVal;
                                            });
                                          }
                                        },
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),

                            // ── Device ID ──
                            _buildFormCard(
                              icon: Icons.watch_rounded,
                              iconBgColor: const Color(0xFFE9D5FF),
                              iconColor: const Color(0xFF7C3AED),
                              label: 'Device ID',
                              child: TextFormField(
                                controller: _deviceIdController,
                                enabled: !_isSubmitting,
                                style: const TextStyle(fontSize: 15, color: Color(0xFF0F172A)),
                                decoration: _fieldDecoration('Enter wearable device ID (optional)'),
                              ),
                            ),
                            const SizedBox(height: 14),

                            // ── Substance Type ──
                            _buildFormCard(
                              icon: Icons.local_pharmacy_rounded,
                              iconBgColor: const Color(0xFFFFEDD5),
                              iconColor: const Color(0xFFEA580C),
                              label: 'Substance Type',
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: _selectedSubstance,
                                  isExpanded: true,
                                  icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xFF64748B)),
                                  style: const TextStyle(fontSize: 15, color: Color(0xFF0F172A)),
                                  items: _substanceOptions
                                      .map((val) => DropdownMenuItem(
                                            value: val,
                                            child: Text(
                                              val,
                                              style: TextStyle(
                                                fontSize: 15,
                                                color: val == 'Select substance type'
                                                    ? const Color(0xFF94A3B8)
                                                    : const Color(0xFF0F172A),
                                              ),
                                            ),
                                          ))
                                      .toList(),
                                  onChanged: _isSubmitting
                                      ? null
                                      : (newVal) {
                                          if (newVal != null) {
                                            setState(() {
                                              _selectedSubstance = newVal;
                                            });
                                          }
                                        },
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),

                            // ── Diagnosis Notes ──
                            _buildFormCard(
                              icon: Icons.assignment_rounded,
                              iconBgColor: const Color(0xFFE0E7FF),
                              iconColor: const Color(0xFF6366F1),
                              label: 'Diagnosis Notes',
                              child: TextFormField(
                                controller: _diagnosisNotesController,
                                enabled: !_isSubmitting,
                                maxLines: 2,
                                style: const TextStyle(fontSize: 15, color: Color(0xFF0F172A)),
                                decoration: _fieldDecoration('Enter clinical diagnosis notes (optional)'),
                              ),
                            ),
                            const SizedBox(height: 24),

                            // ── Submit Button ──
                            _buildSubmitButton(),
                            const SizedBox(height: 24),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // ── Bottom Navigation ──
                _buildBottomNav(context),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // WIDGET BUILDERS
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildBackButton() {
    return InkWell(
      onTap: () => context.pop(),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        width: 44,
        height: 44,
        decoration: const BoxDecoration(
          color: Color(0xFFFFF1F2),
          shape: BoxShape.circle,
        ),
        child: const Icon(
          Icons.arrow_back_rounded,
          color: Color(0xFFE11D48),
          size: 22,
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RichText(
                text: const TextSpan(
                  text: 'Add ',
                  style: TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF0F172A),
                    letterSpacing: -1.0,
                    height: 1.1,
                  ),
                  children: [
                    TextSpan(
                      text: 'Patient',
                      style: TextStyle(color: Color(0xFFE11D48)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Enter patient details to register a new patient in the system.',
                style: TextStyle(
                  fontSize: 14,
                  color: Color(0xFF64748B),
                  fontWeight: FontWeight.w500,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
        // Decorative patient card illustration
        SizedBox(
          width: 80,
          height: 80,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Card background
              Positioned(
                right: 0,
                top: 5,
                child: Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.06),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.person_add_rounded,
                    color: Color(0xFF334155),
                    size: 30,
                  ),
                ),
              ),
              // Heart accent (top-left)
              Positioned(
                left: -5,
                top: -5,
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFE4E6),
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFE11D48).withOpacity(0.15),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.favorite_rounded, color: Color(0xFFE11D48), size: 18),
                ),
              ),
              // Plus accent (bottom-right)
              Positioned(
                right: -8,
                bottom: -5,
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: const Color(0xFF3B82F6),
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF3B82F6).withOpacity(0.3),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.add_rounded, color: Colors.white, size: 18),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildErrorBanner() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFEE2E2),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFECDD3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline_rounded, color: Color(0xFFC32A1F), size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _errorMessage!,
              style: const TextStyle(
                color: Color(0xFFC32A1F),
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Wraps a form field inside a styled card with an icon, label, and the field content.
  Widget _buildFormCard({
    required IconData icon,
    required Color iconBgColor,
    required Color iconColor,
    required String label,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0).withOpacity(0.6), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Icon container
          Container(
            width: 44,
            height: 44,
            margin: const EdgeInsets.only(top: 2),
            decoration: BoxDecoration(
              color: iconBgColor,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: iconColor, size: 22),
          ),
          const SizedBox(width: 14),
          // Label + field
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                    letterSpacing: -0.1,
                  ),
                ),
                const SizedBox(height: 2),
                child,
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Minimal decoration for text fields inside form cards (no outer border — card provides the visual container).
  InputDecoration _fieldDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
      filled: false,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(vertical: 10),
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      errorBorder: InputBorder.none,
      focusedErrorBorder: InputBorder.none,
    );
  }

  Widget _buildSubmitButton() {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: _isSubmitting ? null : _submitForm,
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 18),
          backgroundColor: const Color(0xFFE11D48),
          foregroundColor: Colors.white,
          elevation: 4,
          shadowColor: const Color(0xFFE11D48).withOpacity(0.4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        child: _isSubmitting
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
              )
            : const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.add_rounded, size: 22),
                  SizedBox(width: 8),
                  Text(
                    'Add Patient',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildBottomNav(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Container(
          height: 75,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(30),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => context.go('/patient_dashboard'),
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.dashboard_rounded, color: Color(0xFFC32A1F), size: 24),
                        SizedBox(height: 4),
                        Text(
                          'Patient Dashboard',
                          style: TextStyle(
                            color: Color(0xFFC32A1F),
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: GestureDetector(
                  onTap: () => context.go('/settings'),
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                    child: const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.settings_rounded, color: Color(0xFF94A3B8), size: 24),
                        SizedBox(height: 4),
                        Text(
                          'Settings',
                          style: TextStyle(
                            color: Color(0xFF94A3B8),
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
