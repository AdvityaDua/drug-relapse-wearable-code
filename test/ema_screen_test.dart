import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:health_wearable/core/models/patient.dart';
import 'package:health_wearable/core/services/auth_client.dart';
import 'package:health_wearable/core/services/providers.dart';
import 'package:health_wearable/features/ema/ema_screen.dart';
import 'package:health_wearable/features/ema/ema_pending_store.dart';

class MemoryPendingStore implements EmaPendingStore {
  Map<String, dynamic>? value;
  @override
  Future<Map<String, dynamic>?> read(String owner, String patient) async =>
      value;
  @override
  Future<void> write(
    String owner,
    String patient,
    Map<String, dynamic> item,
  ) async {
    value = Map<String, dynamic>.from(item);
  }

  @override
  Future<void> delete(String owner, String patient) async {
    value = null;
  }
}

class FakeClient extends AuthClient {
  FakeClient(
    super.ref, {
    this.empty = false,
    this.failFirst = false,
    this.scaleForm = false,
  });
  final bool empty;
  final bool failFirst;
  final bool scaleForm;
  final payloads = <Map<String, dynamic>>[];
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.method == 'GET') {
      final list = empty
          ? []
          : [
              {
                'id': 4,
                'title': 'Test form',
                'version': '1',
                'questions': [
                  {
                    'id': 'q',
                    'label': 'Your response',
                    'type': 'text',
                    'required': true,
                  },
                ],
              },
            ];
      if (scaleForm) {
        return http.StreamedResponse(
          Stream.value(
            utf8.encode(
              jsonEncode([
                {
                  'id': 4,
                  'title': 'Scale form',
                  'version': '2',
                  'questions': [
                    {
                      'id': 'scale',
                      'label': 'Choose a number',
                      'type': 'integer',
                      'min': 0,
                      'max': 10,
                      'required': false,
                      'section': 'Section',
                    },
                    {
                      'id': 'yn',
                      'label': 'Choose yes or no',
                      'type': 'boolean',
                      'required': false,
                      'section': 'Section',
                    },
                  ],
                },
              ]),
            ),
          ),
          200,
        );
      }
      return http.StreamedResponse(
        Stream.value(utf8.encode(jsonEncode(list))),
        200,
      );
    }
    payloads.add(jsonDecode((request as http.Request).body));
    if (failFirst && payloads.length == 1)
      return http.StreamedResponse(Stream.value(utf8.encode('{}')), 503);
    return http.StreamedResponse(
      Stream.value(
        utf8.encode(
          jsonEncode({
            'id': 1,
            'submission_id': payloads.last['submission_id'],
          }),
        ),
      ),
      201,
    );
  }
}

void main() {
  testWidgets(
    'fetches required question and submits selected patient response',
    (tester) async {
      late FakeClient client;
      final container = ProviderContainer(
        overrides: [
          emaOwnerIdProvider.overrideWithValue('doctor1'),
          emaPendingStoreProvider.overrideWithValue(MemoryPendingStore()),
          authClientProvider.overrideWith((ref) => client = FakeClient(ref)),
        ],
      );
      addTearDown(container.dispose);
      container
          .read(patientProvider.notifier)
          .setPatient(Patient(id: '7', name: 'Patient'));
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: EmaScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Test form'), findsOneWidget);
      await tester.tap(find.text('Submit EMA'));
      await tester.pump();
      expect(find.text('Please answer Your response.'), findsWidgets);
      await tester.enterText(find.byType(TextField), 'Example answer');
      await tester.tap(find.text('Submit EMA'));
      await tester.pumpAndSettle();
      expect(client.payloads.single['questionnaire_id'], 4);
      expect(client.payloads.single['answers']['q'], 'Example answer');
      expect(find.text('Responses saved successfully.'), findsOneWidget);
    },
  );
  testWidgets('retains answers and reuses submission ID when retrying', (
    tester,
  ) async {
    late FakeClient client;
    final container = ProviderContainer(
      overrides: [
        emaOwnerIdProvider.overrideWithValue('doctor1'),
        emaPendingStoreProvider.overrideWithValue(MemoryPendingStore()),
        authClientProvider.overrideWith(
          (ref) => client = FakeClient(ref, failFirst: true),
        ),
      ],
    );
    addTearDown(container.dispose);
    container
        .read(patientProvider.notifier)
        .setPatient(Patient(id: '7', name: 'Patient'));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: EmaScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Retained answer');
    await tester.tap(find.text('Submit EMA'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Your answers are retained'), findsOneWidget);
    expect(find.text('Retained answer'), findsOneWidget);
    await tester.tap(find.text('Retry submission'));
    await tester.pumpAndSettle();
    expect(client.payloads.length, 2);
    expect(client.payloads[0], client.payloads[1]);
    expect(find.text('Responses saved successfully.'), findsOneWidget);
  });
  testWidgets('recovers the same pending submission after reopening the page', (
    tester,
  ) async {
    late FakeClient client;
    final store = MemoryPendingStore();
    final container = ProviderContainer(
      overrides: [
        emaOwnerIdProvider.overrideWithValue('doctor1'),
        emaPendingStoreProvider.overrideWithValue(store),
        authClientProvider.overrideWith(
          (ref) => client = FakeClient(ref, failFirst: true),
        ),
      ],
    );
    addTearDown(container.dispose);
    container
        .read(patientProvider.notifier)
        .setPatient(Patient(id: '7', name: 'Patient'));
    Future<void> open() async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: EmaScreen()),
        ),
      );
      await tester.pumpAndSettle();
    }

    await open();
    await tester.enterText(find.byType(TextField), 'Saved response');
    await tester.tap(find.text('Submit EMA'));
    await tester.pumpAndSettle();
    expect(store.value, isNotNull);
    await tester.pumpWidget(const SizedBox());
    await open();
    expect(find.text('Saved response'), findsOneWidget);
    await tester.tap(find.text('Retry submission'));
    await tester.pumpAndSettle();
    expect(client.payloads[0], client.payloads[1]);
    expect(store.value, isNull);
    expect(find.text('Responses saved successfully.'), findsOneWidget);
  });
  testWidgets(
    'requires every answer and accepts zero and no on narrow screens',
    (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      late FakeClient client;
      final container = ProviderContainer(
        overrides: [
          emaOwnerIdProvider.overrideWithValue('doctor1'),
          emaPendingStoreProvider.overrideWithValue(MemoryPendingStore()),
          authClientProvider.overrideWith(
            (ref) => client = FakeClient(ref, scaleForm: true),
          ),
        ],
      );
      addTearDown(container.dispose);
      container
          .read(patientProvider.notifier)
          .setPatient(Patient(id: '7', name: 'Patient'));
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: EmaScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('0 of 2 answered'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('0').first);
      await tester.pump();
      expect(find.text('1 of 2 answered'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Submit EMA'), 220);
      await tester.tap(find.text('Submit EMA'));
      await tester.pump();
      expect(client.payloads, isEmpty);
      await tester.scrollUntilVisible(find.text('No'), -100);
      await tester.tap(find.text('No'));
      await tester.pump();
      await tester.scrollUntilVisible(find.text('Submit EMA'), 220);
      await tester.tap(find.text('Submit EMA'));
      await tester.pumpAndSettle();
      expect(client.payloads.single['answers'], {'scale': 0, 'yn': false});
      expect(find.text('Responses saved successfully.'), findsOneWidget);
    },
  );
  testWidgets('shows an empty state when no form is assigned', (tester) async {
    final container = ProviderContainer(
      overrides: [
        emaOwnerIdProvider.overrideWithValue('doctor1'),
        emaPendingStoreProvider.overrideWithValue(MemoryPendingStore()),
        authClientProvider.overrideWith((ref) => FakeClient(ref, empty: true)),
      ],
    );
    addTearDown(container.dispose);
    container
        .read(patientProvider.notifier)
        .setPatient(Patient(id: '7', name: 'Patient'));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: EmaScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('No questionnaire is assigned to this patient.'),
      findsOneWidget,
    );
  });
}
