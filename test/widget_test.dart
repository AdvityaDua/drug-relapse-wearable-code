import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:health_wearable/main.dart';
import 'package:health_wearable/features/patient/select_patient_screen.dart';
import 'package:flutter/material.dart';

void main() {
  testWidgets('App boots and renders correctly', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ProviderScope(child: MyApp()));
    await tester.pumpAndSettle();
    expect(find.byType(MyApp), findsOneWidget);
  });

  testWidgets('Select Patient screen contains exactly ONE Add Patient action', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ProviderScope(
      child: MaterialApp(
        home: SelectPatientScreen(),
      ),
    ));
    await tester.pumpAndSettle();

    // Verify there is exactly one 'Add Patient' widget on the screen
    final addPatientFinders = find.text('Add Patient');
    expect(addPatientFinders, findsOneWidget);
  });
}
