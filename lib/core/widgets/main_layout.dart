import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/device_assignment.dart';
import '../services/providers.dart';

class MainLayout extends ConsumerWidget {
  final StatefulNavigationShell navigationShell;

  const MainLayout({super.key, required this.navigationShell});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final assignment = ref.watch(deviceAssignmentProvider);
    final connected = ref.watch(connectionStateProvider).value ?? ref.watch(wearableServiceProvider).isConnected;
    final showStatus = assignment.message != null && (assignment.isConnecting || assignment.isError || connected);
    return Scaffold(
      extendBody: true,
      body: Column(children: [
        if (showStatus)
          SafeArea(bottom: false, child: Material(
            color: assignment.isError ? const Color(0xFFFFE4E6) : const Color(0xFFDCFCE7),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(children: [
                if (assignment.isConnecting) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                else Icon(assignment.isError ? Icons.error_outline : Icons.check_circle_outline, size: 18),
                const SizedBox(width: 10),
                Expanded(child: Text(assignment.message!)),
                if (!assignment.isConnecting) IconButton(onPressed: () => ref.read(deviceAssignmentProvider.notifier).clear(), icon: const Icon(Icons.close), tooltip: 'Dismiss'),
              ])),
          )),
        Expanded(child: navigationShell),
      ]),
      bottomNavigationBar: SafeArea(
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
                  child: _buildNavItem(
                    context: context,
                    index: 0,
                    icon: Icons.dashboard_rounded,
                    label: 'Patient Dashboard',
                  ),
                ),
                Expanded(
                  child: _buildNavItem(
                    context: context,
                    index: 1,
                    icon: Icons.settings_rounded,
                    label: 'Settings',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem({
    required BuildContext context,
    required int index,
    required IconData icon,
    required String label,
  }) {
    final isSelected = navigationShell.currentIndex == index;
    final primaryColor = const Color(0xFFC32A1F);
    final inactiveColor = const Color(0xFF94A3B8);
    final bgColor = isSelected ? const Color(0xFFFEF2F2) : Colors.transparent;
    final color = isSelected ? primaryColor : inactiveColor;

    return GestureDetector(
      onTap: () {
        navigationShell.goBranch(
          index,
          initialLocation: index == navigationShell.currentIndex,
        );
      },
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
        margin: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              color: color,
              size: 24,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                letterSpacing: -0.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
