import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/providers.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authProvider);
    final user = authState.user;

    // Loading state if user is somehow null but we are on this screen
    if (user == null) {
      return const Scaffold(
        backgroundColor: Color(0xFFFAFBFE),
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFFE11D48)),
        ),
      );
    }

    final fullName = [user.firstName, user.lastName]
        .where((e) => e != null && e.isNotEmpty)
        .join(' ');
    final displayName = fullName.isNotEmpty ? fullName : user.email.split('@').first;
    final connectionMethod = ref.watch(connectionMethodProvider);
    final connectionMethodName = connectionMethod == ConnectionMethod.wifi ? 'Wi-Fi' : 'Bluetooth';

    return Scaffold(
      backgroundColor: const Color(0xFFFAFBFE),
      // NOTE: We do not add a bottomNavigationBar here because SettingsScreen 
      // is rendered inside MainLayout via StatefulShellRoute, which already 
      // provides the exact 2-item Patient Dashboard / Settings bottom nav.
      body: Stack(
        children: [
          // --- Background blobs ---
          Positioned(
            top: -60,
            left: -60,
            child: Container(
              width: 280,
              height: 280,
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
          Positioned(
            bottom: -40,
            right: -60,
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFFFFE4E6).withOpacity(0.6),
                    const Color(0xFFFFE4E6).withOpacity(0.0),
                  ],
                ),
              ),
            ),
          ),

          // --- Main content ---
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 24.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const SizedBox(height: 24),
                        // --- Profile Header ---
                        RichText(
                          text: const TextSpan(
                            text: 'Pro',
                            style: TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF0F172A),
                              letterSpacing: -0.5,
                            ),
                            children: [
                              TextSpan(
                                text: 'file',
                                style: TextStyle(color: Color(0xFFE11D48)),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 32),

                        // --- User Profile Card ---
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: const Color(0xFFE2E8F0).withOpacity(0.6), width: 1),
                            gradient: const LinearGradient(
                              colors: [Colors.white, Color(0xFFFFF1F2)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.03),
                                blurRadius: 16,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              // Avatar
                              Container(
                                width: 72,
                                height: 72,
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Color(0xFFFFE4E6),
                                ),
                                child: const Icon(Icons.person_rounded, size: 36, color: Color(0xFFE11D48)),
                              ),
                              const SizedBox(width: 16),
                              // Name & Email
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      displayName,
                                      style: const TextStyle(
                                        fontSize: 22,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFF0F172A),
                                        letterSpacing: -0.3,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      user.email,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w500,
                                        color: Color(0xFF64748B),
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              // Decorative medical card icon
                              SizedBox(
                                width: 60,
                                height: 60,
                                child: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    Positioned(
                                      right: 0,
                                      top: 5,
                                      child: Container(
                                        width: 50,
                                        height: 50,
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius: BorderRadius.circular(12),
                                          boxShadow: [
                                            BoxShadow(
                                              color: Colors.black.withOpacity(0.05),
                                              blurRadius: 10,
                                              offset: const Offset(0, 4),
                                            ),
                                          ],
                                        ),
                                        child: const Icon(Icons.assignment_ind_rounded, color: Color(0xFF94A3B8), size: 26),
                                      ),
                                    ),
                                    Positioned(
                                      right: -4,
                                      top: -4,
                                      child: Container(
                                        padding: const EdgeInsets.all(4),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFFE4E6),
                                          shape: BoxShape.circle,
                                          boxShadow: [
                                            BoxShadow(
                                              color: const Color(0xFFE11D48).withOpacity(0.15),
                                              blurRadius: 4,
                                              offset: const Offset(0, 2),
                                            ),
                                          ],
                                        ),
                                        child: const Icon(Icons.monitor_heart_rounded, color: Color(0xFFE11D48), size: 14),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),

                        // --- Settings List Card ---
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: const Color(0xFFE2E8F0).withOpacity(0.6), width: 1),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.03),
                                blurRadius: 16,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Column(
                            children: [
                              _buildSettingsRow(
                                icon: Icons.bluetooth_rounded,
                                iconBgColor: const Color(0xFFDBEAFE),
                                iconColor: const Color(0xFF2563EB),
                                title: 'Connection Method',
                                subtitle: connectionMethodName,
                                onTap: () => _showConnectionMethodDialog(context, ref, connectionMethod),
                              ),
                              _buildDivider(),
                              _buildSettingsRow(
                                icon: Icons.watch_rounded,
                                iconBgColor: const Color(0xFFF3E8FF),
                                iconColor: const Color(0xFF9333EA),
                                title: 'Wearable Device',
                                subtitle: 'Manage your connected device',
                                onTap: () => context.push('/assign_device'),
                              ),
                              _buildDivider(),
                              _buildSettingsRow(
                                icon: Icons.notifications_none_rounded,
                                iconBgColor: const Color(0xFFFFE4E6),
                                iconColor: const Color(0xFFE11D48),
                                title: 'Notifications',
                                subtitle: 'Manage your notification preferences',
                                onTap: () => _showNotificationsSheet(context),
                              ),
                              _buildDivider(),
                              _buildSettingsRow(
                                icon: Icons.lock_outline_rounded,
                                iconBgColor: const Color(0xFFD1FAE5),
                                iconColor: const Color(0xFF059669),
                                title: 'Privacy & Security',
                                subtitle: 'Manage your privacy and security settings',
                                onTap: () => _showPrivacySheet(context, ref),
                              ),
                              _buildDivider(),
                              _buildSettingsRow(
                                icon: Icons.help_outline_rounded,
                                iconBgColor: const Color(0xFFEDE9FE),
                                iconColor: const Color(0xFF7C3AED),
                                title: 'Help & Support',
                                subtitle: 'Get help and contact support',
                                onTap: () => _showHelpDialog(context),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),

                        // --- Logout Button ---
                        InkWell(
                          onTap: () => _showLogoutDialog(context, ref),
                          borderRadius: BorderRadius.circular(16),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF1F2),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: const Color(0xFFFECDD3), width: 1),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFFE11D48).withOpacity(0.05),
                                  blurRadius: 10,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: const BoxDecoration(
                                    color: Colors.transparent,
                                  ),
                                  child: const Icon(Icons.logout_rounded, color: Color(0xFFE11D48), size: 24),
                                ),
                                const SizedBox(width: 14),
                                const Expanded(
                                  child: Text(
                                    'Log Out',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 16,
                                      color: Color(0xFFE11D48),
                                    ),
                                  ),
                                ),
                                const Icon(Icons.chevron_right_rounded, color: Color(0xFFE11D48), size: 22),
                              ],
                            ),
                          ),
                        ),
                        // Bottom padding to ensure content is not hidden behind the floating MainLayout navigation bar
                        const SizedBox(height: 120),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsRow({
    required IconData icon,
    required Color iconBgColor,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: iconBgColor,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: iconColor, size: 22),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontWeight: FontWeight.w500,
                      fontSize: 13,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Color(0xFF94A3B8), size: 22),
          ],
        ),
      ),
    );
  }

  Widget _buildDivider() {
    return const Divider(
      height: 1,
      thickness: 1,
      color: Color(0xFFF1F5F9),
      indent: 80,
      endIndent: 20,
    );
  }

  void _showConnectionMethodDialog(BuildContext context, WidgetRef ref, ConnectionMethod currentMethod) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      backgroundColor: Colors.white,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Connection Method', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                const SizedBox(height: 20),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.wifi_rounded, color: Color(0xFF2563EB)),
                  title: const Text('Wi-Fi', style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
                  trailing: currentMethod == ConnectionMethod.wifi ? const Icon(Icons.check_circle_rounded, color: Color(0xFF2563EB)) : null,
                  onTap: () {
                    ref.read(connectionMethodProvider.notifier).setMethod(ConnectionMethod.wifi);
                    Navigator.pop(context);
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.bluetooth_rounded, color: Color(0xFF2563EB)),
                  title: const Text('Bluetooth', style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
                  trailing: currentMethod == ConnectionMethod.bluetooth ? const Icon(Icons.check_circle_rounded, color: Color(0xFF2563EB)) : null,
                  onTap: () {
                    ref.read(connectionMethodProvider.notifier).setMethod(ConnectionMethod.bluetooth);
                    Navigator.pop(context);
                  },
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showNotificationsSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Notifications', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                const SizedBox(height: 16),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Push Notifications', style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
                  value: true,
                  activeColor: const Color(0xFFE11D48),
                  onChanged: (val) {},
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Email Updates', style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
                  value: false,
                  activeColor: const Color(0xFFE11D48),
                  onChanged: (val) {},
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Daily Reminders', style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
                  value: true,
                  activeColor: const Color(0xFFE11D48),
                  onChanged: (val) {},
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showPrivacySheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Privacy & Security', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                const SizedBox(height: 16),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.key_rounded, color: Color(0xFF0F172A)),
                  title: const Text('Change Password', style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
                  trailing: const Icon(Icons.chevron_right_rounded, color: Color(0xFF94A3B8)),
                  onTap: () {
                    Navigator.pop(context); // Close the bottom sheet first
                    _showChangePasswordDialog(context, ref);
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.data_usage_rounded, color: Color(0xFF0F172A)),
                  title: const Text('Manage Data Sharing', style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
                  trailing: const Icon(Icons.chevron_right_rounded, color: Color(0xFF94A3B8)),
                  onTap: () {
                    Navigator.pop(context);
                    _showManageDataSharingDialog(context);
                  },
                ),
                const Divider(color: Color(0xFFF1F5F9)),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.delete_forever_rounded, color: Color(0xFFE11D48)),
                  title: const Text('Delete Account', style: TextStyle(color: Color(0xFFE11D48), fontWeight: FontWeight.bold)),
                  onTap: () {
                    Navigator.pop(context);
                    _showDeleteAccountDialog(context, ref);
                  },
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showChangePasswordDialog(BuildContext context, WidgetRef ref) {
    final oldPasswordController = TextEditingController();
    final newPasswordController = TextEditingController();
    bool isLoading = false;
    bool obscureOld = true;
    bool obscureNew = true;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              title: const Text('Change Password', style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: oldPasswordController,
                    obscureText: obscureOld,
                    decoration: InputDecoration(
                      labelText: 'Old Password',
                      suffixIcon: IconButton(
                        icon: Icon(obscureOld ? Icons.visibility_off : Icons.visibility),
                        onPressed: () => setState(() => obscureOld = !obscureOld),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: newPasswordController,
                    obscureText: obscureNew,
                    decoration: InputDecoration(
                      labelText: 'New Password',
                      suffixIcon: IconButton(
                        icon: Icon(obscureNew ? Icons.visibility_off : Icons.visibility),
                        onPressed: () => setState(() => obscureNew = !obscureNew),
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                if (!isLoading)
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel', style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w600)),
                  ),
                ElevatedButton(
                  onPressed: isLoading ? null : () async {
                    if (oldPasswordController.text.isEmpty || newPasswordController.text.isEmpty) return;
                    setState(() => isLoading = true);
                    final success = await ref.read(authProvider.notifier).changePassword(
                      oldPasswordController.text,
                      newPasswordController.text,
                    );
                    setState(() => isLoading = false);
                    if (success) {
                      if (context.mounted) {
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Password changed successfully!')));
                      }
                    } else {
                      final error = ref.read(authProvider).error;
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error ?? 'Failed to change password')));
                      }
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFE11D48),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: isLoading ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Text('Change'),
                ),
              ],
            );
          }
        );
      }
    );
  }

  void _showDeleteAccountDialog(BuildContext context, WidgetRef ref) {
    bool isLoading = false;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              title: const Text('Delete Account', style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFFE11D48))),
              content: const Text(
                'Are you absolutely sure? This will deactivate your account and you will not be able to log in. This action cannot be undone.',
                style: TextStyle(color: Color(0xFF64748B)),
              ),
              actions: [
                if (!isLoading)
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel', style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w600)),
                  ),
                ElevatedButton(
                  onPressed: isLoading ? null : () async {
                    setState(() => isLoading = true);
                    final success = await ref.read(authProvider.notifier).deleteAccount();
                    if (!success) {
                      setState(() => isLoading = false);
                      final error = ref.read(authProvider).error;
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error ?? 'Failed to delete account')));
                      }
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFE11D48),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: isLoading ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Text('Delete Permanently'),
                ),
              ],
            );
          }
        );
      }
    );
  }

  void _showManageDataSharingDialog(BuildContext context) {
    bool shareData = true;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Manage Data Sharing', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                    const SizedBox(height: 16),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Share anonymous usage data', style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
                      subtitle: const Text('Help us improve by sharing anonymous analytics.', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                      value: shareData,
                      activeColor: const Color(0xFFE11D48),
                      onChanged: (val) {
                        setState(() => shareData = val);
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            );
          }
        );
      }
    );
  }

  void _showHelpDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: const Text('Help & Support', style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.support_agent_rounded, color: Color(0xFFE11D48)),
                title: const Text('Contact Support', style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
                subtitle: const Text('Dr. Robin - 9877634902', style: TextStyle(color: Color(0xFF64748B))),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.question_answer_rounded, color: Color(0xFFE11D48)),
                title: const Text('Read FAQs', style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.bug_report_rounded, color: Color(0xFFE11D48)),
                title: const Text('Report a Bug', style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close', style: TextStyle(color: Color(0xFFE11D48), fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  void _showLogoutDialog(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: const Text('Log Out?', style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
          content: const Text(
            'Are you sure you want to log out of your account?',
            style: TextStyle(color: Color(0xFF64748B), fontSize: 15),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel', style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w600)),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(context); // Close dialog
                await ref.read(authProvider.notifier).logout();
                if (context.mounted) {
                  context.go('/login');
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFE11D48),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text('Log Out', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }
}
