import 'dart:async';

import 'package:drivecare/app_state.dart';
import 'package:drivecare/screens/assistant_screen.dart';
import 'package:drivecare/screens/booking_screen.dart';
import 'package:drivecare/theme/app_theme.dart';
import 'package:drivecare/widgets/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'support/fake_backend.dart';

Widget harness(AppState state) => AppScope(
  state: state,
  child: MaterialApp(theme: AppTheme.dark, home: const AssistantScreen()),
);

Future<void> send(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(const Key('ask_input')), text);
  await tester.tap(find.byKey(const Key('ask_send')));
  await tester.pump();
}

http.Response reply(String text, {String? summary}) => jsonResponse({
  'reply': text,
  'language': 'en',
  'urgentSafetyWarning': false,
  'safetyNotice': null,
  'possibleCauses': ['Brake pad wear'],
  'followUpQuestions': ['Does it happen while moving?'],
  'suggestedBookingSummary': summary,
});

void main() {
  testWidgets('the AI disclosure shows before the first message', (
    tester,
  ) async {
    final state = await FakeBackend().signIn();
    await tester.pumpWidget(harness(state));
    await tester.pump();

    expect(find.byKey(const Key('ask_disclosure')), findsOneWidget);
    expect(find.textContaining('not a confirmed diagnosis'), findsOneWidget);

    await send(tester, 'brake noise');
    await tester.pump();

    expect(find.byKey(const Key('ask_disclosure')), findsNothing);
  });

  testWidgets('urgent reply locks the chat until New Chat', (tester) async {
    final backend = FakeBackend();
    backend.chatResponder = (_) async => jsonResponse({
      'reply': 'Stop as soon as it is safe.',
      'language': 'en',
      'urgentSafetyWarning': true,
      'safetyNotice': 'Stop as soon as it is safe.',
      'possibleCauses': [],
      'followUpQuestions': [],
      'suggestedBookingSummary': null,
    });
    final state = await backend.signIn();
    await tester.pumpWidget(harness(state));
    await tester.pump();

    await send(tester, 'The engine is overheating');
    await tester.pump();

    expect(find.byKey(const Key('ask_warning')), findsOneWidget);
    expect(find.text('Urgent Safety Warning'), findsOneWidget);
    expect(find.textContaining('Do not continue driving'), findsOneWidget);

    final field = tester.widget<TextField>(
      find.byKey(const Key('ask_input')),
    );
    expect(field.enabled, isFalse);
    expect(find.byKey(const Key('ask_book')), findsNothing);

    await tester.tap(find.byKey(const Key('ask_reset')));
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('ask_warning')), findsNothing);
    expect(find.byKey(const Key('ask_disclosure')), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byKey(const Key('ask_input'))).enabled,
      isTrue,
    );
  });

  testWidgets('the urgent lock survives message history trimming', (
    tester,
  ) async {
    final state = AppState();
    state.enterDemoMode();
    await tester.pumpWidget(harness(state));
    await tester.pump();

    for (var i = 0; i < 11; i++) {
      await send(tester, 'brake noise $i');
      await tester.pump();
    }
    expect(find.byKey(const Key('ask_warning')), findsNothing);

    await send(tester, 'I smell smoke and the car will not stop');
    await tester.pump();

    expect(find.byKey(const Key('ask_warning')), findsOneWidget);
    expect(find.byKey(const Key('ask_book')), findsNothing);
    expect(
      tester.widget<TextField>(find.byKey(const Key('ask_input'))).enabled,
      isFalse,
    );
  });

  testWidgets('a 503 reply fails closed with a retry and no causes', (
    tester,
  ) async {
    final backend = FakeBackend()..chatStatus = 503;
    final state = await backend.signIn();
    await tester.pumpWidget(harness(state));
    await tester.pump();

    await send(tester, 'brake noise');
    await tester.pump();

    expect(find.byKey(const Key('ask_error')), findsOneWidget);
    expect(
      find.text('Ask AutoCare is unavailable now. Try sending again.'),
      findsOneWidget,
    );
    expect(find.text('Brake pad wear'), findsNothing);
    expect(find.byKey(const Key('ask_retry')), findsOneWidget);
  });

  testWidgets('the booking handoff prefills without submitting', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final backend = FakeBackend();
    final state = await backend.signIn();
    await tester.pumpWidget(harness(state));
    await tester.pump();

    await send(tester, 'brake noise');
    await tester.pump();

    final bookButton = tester.widget<GoldButton>(
      find.byKey(const Key('ask_book')),
    );
    bookButton.onTap!();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(BookingScreen), findsOneWidget);
    expect(find.text('Book Service'), findsWidgets);
    expect(find.text('Inspect front brakes'), findsOneWidget);
    expect(backend.countOf('POST', '/api/v1/appointments'), 0);
  });

  testWidgets('Car A to Car B: a late success never appends', (tester) async {
    final backend = FakeBackend();
    final pending = <Completer<http.Response>>[];
    backend.chatResponder = (_) {
      final completer = Completer<http.Response>();
      pending.add(completer);
      return completer.future;
    };
    final state = await backend.signIn();
    await tester.pumpWidget(harness(state));
    await tester.pump();

    await send(tester, 'Car A question');
    state.selectVehicle(state.vehicles[1]);
    await tester.pump();
    await send(tester, 'Car B question');
    await tester.pump();

    pending[0].complete(reply('Reply A'));
    await tester.pump();
    expect(find.text('Reply A'), findsNothing);

    pending[1].complete(reply('Reply B'));
    await tester.pump();
    expect(find.text('Reply B'), findsOneWidget);
    expect(find.text('Reply A'), findsNothing);
  });

  testWidgets('Car A to Car B: a late error is discarded', (tester) async {
    final backend = FakeBackend();
    final pending = <Completer<http.Response>>[];
    backend.chatResponder = (_) {
      final completer = Completer<http.Response>();
      pending.add(completer);
      return completer.future;
    };
    final state = await backend.signIn();
    await tester.pumpWidget(harness(state));
    await tester.pump();

    await send(tester, 'Car A question');
    state.selectVehicle(state.vehicles[1]);
    await tester.pump();
    await send(tester, 'Car B question');
    await tester.pump();

    pending[0].complete(jsonResponse({'error': 'down'}, 503));
    await tester.pump();
    expect(find.byKey(const Key('ask_error')), findsNothing);
    expect(find.text('Scanning...'), findsOneWidget);

    pending[1].complete(reply('Reply B'));
    await tester.pump();
    expect(find.text('Reply B'), findsOneWidget);
  });

  testWidgets('Car A to Car B: the new request keeps its loading state', (
    tester,
  ) async {
    final backend = FakeBackend();
    final pending = <Completer<http.Response>>[];
    backend.chatResponder = (_) {
      final completer = Completer<http.Response>();
      pending.add(completer);
      return completer.future;
    };
    final state = await backend.signIn();
    await tester.pumpWidget(harness(state));
    await tester.pump();

    await send(tester, 'Car A question');
    state.selectVehicle(state.vehicles[1]);
    await tester.pump();
    await send(tester, 'Car B question');
    await tester.pump();

    pending[0].complete(reply('Reply A'));
    await tester.pump();
    expect(find.text('Scanning...'), findsOneWidget);

    pending[1].complete(reply('Reply B'));
    await tester.pump();
    expect(find.text('Scanning...'), findsNothing);
  });

  testWidgets('New Chat: a late success never appends', (tester) async {
    final backend = FakeBackend();
    final pending = <Completer<http.Response>>[];
    backend.chatResponder = (_) {
      final completer = Completer<http.Response>();
      pending.add(completer);
      return completer.future;
    };
    final state = await backend.signIn();
    await tester.pumpWidget(harness(state));
    await tester.pump();

    await send(tester, 'old chat question');
    await tester.tap(find.byKey(const Key('ask_reset')));
    await tester.pump();
    await send(tester, 'new chat question');
    await tester.pump();

    pending[0].complete(reply('Old reply'));
    await tester.pump();
    expect(find.text('Old reply'), findsNothing);

    pending[1].complete(reply('New reply'));
    await tester.pump();
    expect(find.text('New reply'), findsOneWidget);
  });

  testWidgets('New Chat: a late error is discarded', (tester) async {
    final backend = FakeBackend();
    final pending = <Completer<http.Response>>[];
    backend.chatResponder = (_) {
      final completer = Completer<http.Response>();
      pending.add(completer);
      return completer.future;
    };
    final state = await backend.signIn();
    await tester.pumpWidget(harness(state));
    await tester.pump();

    await send(tester, 'old chat question');
    await tester.tap(find.byKey(const Key('ask_reset')));
    await tester.pump();
    await send(tester, 'new chat question');
    await tester.pump();

    pending[0].complete(jsonResponse({'error': 'down'}, 503));
    await tester.pump();
    expect(find.byKey(const Key('ask_error')), findsNothing);
    expect(find.text('Scanning...'), findsOneWidget);

    pending[1].complete(reply('New reply'));
    await tester.pump();
    expect(find.text('New reply'), findsOneWidget);
  });

  testWidgets('New Chat: the new request keeps its loading state', (
    tester,
  ) async {
    final backend = FakeBackend();
    final pending = <Completer<http.Response>>[];
    backend.chatResponder = (_) {
      final completer = Completer<http.Response>();
      pending.add(completer);
      return completer.future;
    };
    final state = await backend.signIn();
    await tester.pumpWidget(harness(state));
    await tester.pump();

    await send(tester, 'old chat question');
    await tester.tap(find.byKey(const Key('ask_reset')));
    await tester.pump();
    await send(tester, 'new chat question');
    await tester.pump();

    pending[0].complete(reply('Old reply'));
    await tester.pump();
    expect(find.text('Scanning...'), findsOneWidget);

    pending[1].complete(reply('New reply'));
    await tester.pump();
    expect(find.text('Scanning...'), findsNothing);
  });

  testWidgets('logout mid-flight discards the reply and resets the chat', (
    tester,
  ) async {
    final backend = FakeBackend();
    final pending = <Completer<http.Response>>[];
    backend.chatResponder = (_) {
      final completer = Completer<http.Response>();
      pending.add(completer);
      return completer.future;
    };
    final state = await backend.signIn();
    await tester.pumpWidget(harness(state));
    await tester.pump();

    await send(tester, 'question before logout');
    state.signOut();
    await tester.pump();

    pending[0].complete(reply('Should not appear'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Should not appear'), findsNothing);
    expect(find.byKey(const Key('ask_disclosure')), findsOneWidget);
  });
}
