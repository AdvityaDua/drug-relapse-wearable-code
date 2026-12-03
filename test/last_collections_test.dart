import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:health_wearable/core/models/patient.dart';
import 'package:health_wearable/core/services/providers.dart';
import 'package:health_wearable/core/services/past_collections_provider.dart';
import 'package:health_wearable/features/patient/last_collections_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Last Collections Step 6 Tests', () {
    test('PastCollection.fromJson correctly parses backend response fields', () {
      final json = {
        'id': 42,
        'patient': 101,
        'date': '2026-09-11',
        'day': 5,
        'reading_count': 1248,
        'device_id': 'BAND-888',
        'created_at': '2026-09-11T10:00:00Z',
        'updated_at': '2026-09-11T12:00:00Z'
      };

      final collection = PastCollection.fromJson(json);

      expect(collection.id, equals(42));
      expect(collection.patientId, equals('101'));
      expect(collection.dayNumber, equals(5));
      expect(collection.readingCount, equals(1248));
      expect(collection.deviceId, equals('BAND-888'));
      expect(collection.date.year, equals(2026));
      expect(collection.date.month, equals(9));
      expect(collection.date.day, equals(11));
      expect(collection.formattedDate, equals('Sep 11, 2026'));
    });


    testWidgets('Renders empty state "No Collections Done" when no history returned', (tester) async {
      final container = ProviderContainer(
        overrides: [
          patientPastCollectionsProvider('P999').overrideWith((ref) async => []),
        ],
      );
      addTearDown(container.dispose);

      container.read(patientProvider.notifier).setPatient(
        Patient(id: 'P999', name: 'John Doe', gender: 'Male'),
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: LastCollectionsScreen(),
          ),
        ),
      );

      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.textContaining('Last'), findsWidgets);
      expect(find.text('John Doe'), findsOneWidget);
      expect(find.text('No Collections Done'), findsOneWidget);
      expect(find.textContaining('Previous collection sessions for this patient will appear here'), findsOneWidget);
    });

    testWidgets('Renders backend collection records correctly', (tester) async {
      final collections = [
        PastCollection(
          id: 1,
          date: DateTime(2026, 9, 11),
          readingCount: 1500,
          patientId: 'P100',
          dayNumber: 3,
          deviceId: 'NUDGE-01',
        ),
        PastCollection(
          id: 2,
          date: DateTime(2026, 9, 10),
          readingCount: 1200,
          patientId: 'P100',
          dayNumber: 2,
          deviceId: 'NUDGE-01',
        ),
      ];

      final container = ProviderContainer(
        overrides: [
          patientPastCollectionsProvider('P100').overrideWith((ref) async => collections),
        ],
      );
      addTearDown(container.dispose);

      container.read(patientProvider.notifier).setPatient(
        Patient(id: 'P100', name: 'Jane Smith', gender: 'Female'),
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: LastCollectionsScreen(),
          ),
        ),
      );

      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.textContaining('Last'), findsWidgets);
      expect(find.text('Jane Smith'), findsOneWidget);
      expect(find.text('Day 3'), findsOneWidget);
      expect(find.text('Day 2'), findsOneWidget);
      expect(find.text('1,500 readings recorded'), findsOneWidget);
      expect(find.text('1,200 readings recorded'), findsOneWidget);
      expect(find.text('No Collections Done'), findsNothing);
    });

    testWidgets('Renders error state when backend fetch fails', (tester) async {
      final container = ProviderContainer(
        overrides: [
          patientPastCollectionsProvider('P500').overrideWith((ref) {
            throw Exception('Network error');
          }),
        ],
      );
      addTearDown(container.dispose);

      container.read(patientProvider.notifier).setPatient(
        Patient(id: 'P500', name: 'Alice Test'),
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: LastCollectionsScreen(),
          ),
        ),
      );

      tester.takeException();
      await tester.pumpAndSettle();

      expect(find.text('Unable to load collections'), findsOneWidget);
      expect(find.text('No Collections Done'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('Patient switching isolates collections between Patient A and Patient B', (tester) async {
      final container = ProviderContainer(
        overrides: [
          patientPastCollectionsProvider('P-A').overrideWith((ref) async => [
            PastCollection(id: 1, date: DateTime(2026, 9, 11), readingCount: 100, dayNumber: 1),
          ]),
          patientPastCollectionsProvider('P-B').overrideWith((ref) async => [
            PastCollection(id: 2, date: DateTime(2026, 9, 11), readingCount: 200, dayNumber: 2),
          ]),
        ],
      );
      addTearDown(container.dispose);

      // Set Patient A
      container.read(patientProvider.notifier).setPatient(Patient(id: 'P-A', name: 'Patient Alpha'));

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: LastCollectionsScreen(),
          ),
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.text('Patient Alpha'), findsOneWidget);
      expect(find.text('100 readings recorded'), findsOneWidget);
      expect(find.text('200 readings recorded'), findsNothing);

      // Switch to Patient B
      container.read(patientProvider.notifier).setPatient(Patient(id: 'P-B', name: 'Patient Beta'));
      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.text('Patient Beta'), findsOneWidget);
      expect(find.text('200 readings recorded'), findsOneWidget);
      expect(find.text('100 readings recorded'), findsNothing);
    });

    testWidgets('Last Collections is strictly read-only (SessionManager state remains unchanged)', (tester) async {
      final container = ProviderContainer(
        overrides: [
          patientPastCollectionsProvider('P-RO').overrideWith((ref) async => []),
        ],
      );
      addTearDown(container.dispose);

      container.read(patientProvider.notifier).setPatient(Patient(id: 'P-RO', name: 'Readonly Patient'));

      final sessionStateBefore = container.read(sessionManagerProvider);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: LastCollectionsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final sessionStateAfter = container.read(sessionManagerProvider);
      expect(sessionStateAfter, equals(sessionStateBefore));
    });
  });
}
