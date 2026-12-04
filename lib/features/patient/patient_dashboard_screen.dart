import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/services/providers.dart';
import '../../core/services/device_assignment.dart';
import '../../core/models/patient.dart';

class PatientDashboardScreen extends ConsumerWidget {
  const PatientDashboardScreen({super.key});

  void _showUnavailableFeedback(BuildContext context, String featureName) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Please select a patient first.'),
        duration: Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedPatient = ref.watch(patientProvider);
    final isConnectedAsync = ref.watch(connectionStateProvider);
    final isConnected = !ref.watch(deviceAssignmentProvider).isConnecting && (isConnectedAsync.value ?? ref.watch(wearableServiceProvider).isConnected);

    return Scaffold(
      backgroundColor: const Color(0xFFFAFBFE),
      body: Stack(
        children: [
          // Background blobs
          Positioned(
            top: -50,
            right: -50,
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFFFFE4E6).withOpacity(0.9),
                    const Color(0xFFFFE4E6).withOpacity(0.0),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            top: 200,
            left: -100,
            child: Container(
              width: 350,
              height: 350,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFFE0E7FF).withOpacity(0.6),
                    const Color(0xFFE0E7FF).withOpacity(0.0),
                  ],
                ),
              ),
            ),
          ),
          // Main content
          SafeArea(
            bottom: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(left: 24, right: 24, top: 12, bottom: 120),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // HEADER
                  const Text(
                    'WELCOME BACK',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.5,
                      color: Color(0xFF94A3B8),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            RichText(
                              text: const TextSpan(
                                text: 'Patient ',
                                style: TextStyle(
                                  fontSize: 34,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFF0F172A),
                                  letterSpacing: -1.0,
                                ),
                                children: [
                                  TextSpan(
                                    text: 'Dashboard',
                                    style: TextStyle(
                                      color: Color(0xFFE11D48),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Manage and monitor patient data',
                              style: TextStyle(
                                fontSize: 15,
                                color: Color(0xFF64748B),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(
                        width: 100,
                        height: 95,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            // Soft pink circle behind everything
                            Positioned(
                              right: 5,
                              top: 5,
                              child: Container(
                                width: 72,
                                height: 72,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFE4E6).withOpacity(0.5),
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                            // Person/data icon (top)
                            Positioned(
                              right: 15,
                              top: 0,
                              child: Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE0F2FE),
                                  borderRadius: BorderRadius.circular(14),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFF3B82F6).withOpacity(0.15),
                                      blurRadius: 8,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                                child: const Icon(
                                  Icons.person_rounded,
                                  color: Color(0xFF3B82F6),
                                  size: 26,
                                ),
                              ),
                            ),
                            // Heart/vitals icon (overlapping, bottom-right)
                            Positioned(
                              right: -5,
                              bottom: 0,
                              child: Container(
                                width: 52,
                                height: 52,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFFE11D48).withOpacity(0.12),
                                      blurRadius: 14,
                                      offset: const Offset(0, 5),
                                    ),
                                  ],
                                ),
                                child: const Icon(
                                  Icons.monitor_heart_rounded,
                                  color: Color(0xFFE11D48),
                                  size: 30,
                                ),
                              ),
                            ),
                            // List/clipboard icon (behind, right)
                            Positioned(
                              right: -8,
                              top: 10,
                              child: Container(
                                width: 36,
                                height: 60,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF3E8FF).withOpacity(0.6),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Container(width: 18, height: 2, decoration: BoxDecoration(color: const Color(0xFF8B5CF6).withOpacity(0.3), borderRadius: BorderRadius.circular(1))),
                                    const SizedBox(height: 5),
                                    Container(width: 18, height: 2, decoration: BoxDecoration(color: const Color(0xFF8B5CF6).withOpacity(0.25), borderRadius: BorderRadius.circular(1))),
                                    const SizedBox(height: 5),
                                    Container(width: 12, height: 2, decoration: BoxDecoration(color: const Color(0xFF8B5CF6).withOpacity(0.2), borderRadius: BorderRadius.circular(1))),
                                  ],
                                ),
                              ),
                            ),
                            // Notification dot
                            Positioned(
                              right: 10,
                              top: -4,
                              child: Container(
                                width: 16,
                                height: 16,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE11D48),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 2),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 32),

                  if (selectedPatient == null) ...[
                    _buildNoPatientCard(context),
                    const SizedBox(height: 24),
                    GridView.count(
                      crossAxisCount: 2,
                      padding: EdgeInsets.zero,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      crossAxisSpacing: 16,
                      mainAxisSpacing: 16,
                      childAspectRatio: 0.85,
                      children: [
                        _buildModernActionCard(
                          context: context,
                          title: 'Assign a Device',
                          subtitle: 'Select a patient to enable this feature',
                          icon: Icons.bluetooth_rounded,
                          bgGradientColors: [const Color(0xFFF8FAFC), const Color(0xFFF1F5F9)],
                          primaryColor: const Color(0xFF94A3B8),
                          bgDecorationIcon: Icons.watch_rounded,
                          onTap: () => _showUnavailableFeedback(context, 'Assign a Device'),
                          enabled: false,
                        ),
                        _buildModernActionCard(
                          context: context,
                          title: 'Check Vitals',
                          subtitle: 'Select a patient to enable this feature',
                          icon: Icons.favorite_rounded,
                          bgGradientColors: [const Color(0xFFF8FAFC), const Color(0xFFF1F5F9)],
                          primaryColor: const Color(0xFF94A3B8),
                          bgDecorationIcon: Icons.monitor_heart_rounded,
                          onTap: () => _showUnavailableFeedback(context, 'Check Vitals'),
                          enabled: false,
                        ),
                        _buildModernActionCard(
                          context: context,
                          title: 'Start Collection',
                          subtitle: 'Select a patient to enable this feature',
                          icon: Icons.play_arrow_rounded,
                          bgGradientColors: [const Color(0xFFF8FAFC), const Color(0xFFF1F5F9)],
                          primaryColor: const Color(0xFF94A3B8),
                          bgDecorationIcon: Icons.graphic_eq_rounded,
                          onTap: () => _showUnavailableFeedback(context, 'Start Collection'),
                          enabled: false,
                        ),
                        _buildModernActionCard(
                          context: context,
                          title: 'Last Collections',
                          subtitle: 'Select a patient to enable this feature',
                          icon: Icons.history_rounded,
                          bgGradientColors: [const Color(0xFFF8FAFC), const Color(0xFFF1F5F9)],
                          primaryColor: const Color(0xFF94A3B8),
                          bgDecorationIcon: Icons.assignment_rounded,
                          onTap: () => _showUnavailableFeedback(context, 'Last Collections'),
                          enabled: false,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _buildEmaCard(context, enabled: false),
                  ] else ...[
                    _buildSelectedPatientCard(context, selectedPatient),
                    const SizedBox(height: 14),
                    Row(children: [
                      Expanded(child: _buildRecordsButton(context, 'Review records', Icons.fact_check_outlined, '/records')),
                      const SizedBox(width: 12),
                      Expanded(child: _buildRecordsButton(context, 'Study records', Icons.assignment_outlined, '/study')),
                    ]),
                    const SizedBox(height: 24),
                    GridView.count(
                      crossAxisCount: 2,
                      padding: EdgeInsets.zero,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      crossAxisSpacing: 16,
                      mainAxisSpacing: 16,
                      childAspectRatio: 0.85,
                      children: [
                        _buildModernActionCard(
                          context: context,
                          title: 'Assign a Device',
                          subtitle: isConnected ? 'Device Connected' : 'Connect wearable device',
                          icon: Icons.bluetooth_rounded,
                          bgGradientColors: [const Color(0xFFF5F9FF), const Color(0xFFE0EDFF)],
                          primaryColor: const Color(0xFF3B82F6),
                          bgDecorationIcon: Icons.watch_rounded,
                          onTap: () => context.push('/assign_device'),
                          enabled: true,
                        ),
                        _buildModernActionCard(
                          context: context,
                          title: 'Check Vitals',
                          subtitle: 'View current vitals from wearable',
                          icon: Icons.favorite_rounded,
                          bgGradientColors: [const Color(0xFFF0FDF4), const Color(0xFFDCFCE7)],
                          primaryColor: const Color(0xFF10B981),
                          bgDecorationIcon: Icons.monitor_heart_rounded,
                          onTap: () => context.push('/current_vitals'),
                          enabled: true,
                        ),
                        _buildModernActionCard(
                          context: context,
                          title: 'Start Collection',
                          subtitle: 'Begin recording data for patient',
                          icon: Icons.play_arrow_rounded,
                          bgGradientColors: [const Color(0xFFFFF1F2), const Color(0xFFFFE4E6)],
                          primaryColor: const Color(0xFFF43F5E),
                          bgDecorationIcon: Icons.graphic_eq_rounded,
                          onTap: () => context.push('/data_collection'),
                          enabled: true,
                        ),
                        _buildModernActionCard(
                          context: context,
                          title: 'Last Collections',
                          subtitle: 'View past data collections',
                          icon: Icons.history_rounded,
                          bgGradientColors: [const Color(0xFFFAF5FF), const Color(0xFFF3E8FF)],
                          primaryColor: const Color(0xFF8B5CF6),
                          bgDecorationIcon: Icons.assignment_rounded,
                          onTap: () => context.push('/last_collections'),
                          enabled: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _buildEmaCard(context),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecordsButton(BuildContext context, String label, IconData icon, String route) =>
      OutlinedButton(
        onPressed: () => context.push(route),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          minimumSize: const Size(0, 44),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 18),
            const SizedBox(width: 6),
            Text(label),
          ]),
        ),
      );

  Widget _buildEmaCard(BuildContext context, {bool enabled = true}) => Material(
    color: const Color(0xFFFFF4E6), borderRadius: BorderRadius.circular(24),
    child: InkWell(borderRadius: BorderRadius.circular(24), onTap: enabled ? () => context.push('/ema') : () => _showUnavailableFeedback(context, 'Collect EMA'),
      child: Padding(padding: const EdgeInsets.all(20), child: Row(children: [
        const CircleAvatar(radius: 28, backgroundColor: Color(0xFFF59E0B), child: Icon(Icons.assignment_outlined, color: Colors.white, size: 28)),
        const SizedBox(width: 16),
        const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Collect EMA', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))), SizedBox(height: 4), Text('Record patient self-reports', style: TextStyle(color: Color(0xFF64748B)))])),
        const Icon(Icons.chevron_right, color: Color(0xFFF59E0B)),
      ]))),
  );

  Widget _buildSelectedPatientCard(BuildContext context, Patient patient) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: Colors.white,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white,
            const Color(0xFFFFF1F2).withOpacity(0.6),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFE11D48).withOpacity(0.06),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: const Color(0xFFFFE4E6),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFE11D48).withOpacity(0.2),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: const Icon(
              Icons.person_rounded,
              color: Color(0xFFE11D48),
              size: 28,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  patient.name,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F172A),
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'ID: ${patient.id}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          OutlinedButton(
            onPressed: () => context.push('/select_patient'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              foregroundColor: const Color(0xFFE11D48),
              backgroundColor: Colors.white,
              side: const BorderSide(color: Color(0xFFE11D48), width: 1.5),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              elevation: 2,
              shadowColor: const Color(0xFFE11D48).withOpacity(0.3),
            ),
            child: const Text(
              'Change',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                letterSpacing: -0.2,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoPatientCard(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: const BoxDecoration(
              color: Color(0xFFF1F5F9),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.person_add_alt_1_rounded,
              color: Color(0xFF94A3B8),
              size: 32,
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'No Patient Selected',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: Color(0xFF0F172A),
              letterSpacing: -0.5,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          const Text(
            'Select a patient or create a new profile to begin monitoring data.',
            style: TextStyle(
              fontSize: 14,
              color: Color(0xFF64748B),
              fontWeight: FontWeight.w500,
              height: 1.4,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 28),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => context.push('/select_patient'),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                backgroundColor: const Color(0xFFE11D48),
                foregroundColor: Colors.white,
                elevation: 4,
                shadowColor: const Color(0xFFE11D48).withOpacity(0.5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: const Text(
                'Select a Patient',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: TextButton(
              onPressed: () => context.push('/add_patient'),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                foregroundColor: const Color(0xFF0F172A),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: const Text(
                'Add New Patient',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModernActionCard({
    required BuildContext context,
    required String title,
    required String subtitle,
    required IconData icon,
    required List<Color> bgGradientColors,
    required Color primaryColor,
    required IconData bgDecorationIcon,
    required VoidCallback onTap,
    required bool enabled,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: bgGradientColors,
          ),
          boxShadow: [
            BoxShadow(
              color: enabled ? primaryColor.withOpacity(0.12) : Colors.black.withOpacity(0.04),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: Stack(
            children: [
              Positioned(
                right: -12,
                bottom: -12,
                child: Icon(
                  bgDecorationIcon,
                  size: 90,
                  color: enabled ? primaryColor.withOpacity(0.35) : Colors.black.withOpacity(0.03),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(18.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: enabled ? primaryColor : const Color(0xFFE2E8F0),
                            shape: BoxShape.circle,
                            boxShadow: [
                              if (enabled)
                                BoxShadow(
                                  color: primaryColor.withOpacity(0.3),
                                  blurRadius: 10,
                                  offset: const Offset(0, 4),
                                ),
                            ],
                          ),
                          child: Icon(
                            icon,
                            color: Colors.white,
                            size: 24,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.7),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.chevron_right_rounded,
                            color: enabled ? primaryColor : const Color(0xFF94A3B8),
                            size: 16,
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: enabled ? const Color(0xFF0F172A) : const Color(0xFF94A3B8),
                        height: 1.1,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: enabled ? const Color(0xFF475569) : const Color(0xFFCBD5E1),
                        height: 1.3,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
