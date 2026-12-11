import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habitflow/main.dart';

void main() {
  test('habitReminderId is stable and in range', () {
    final a = habitReminderId('h_12345');
    final b = habitReminderId('h_12345');
    expect(a, b);
    expect(a, inInclusiveRange(1000, 800999));
    expect(habitReminderId('h_999'), inInclusiveRange(1000, 800999));
    expect(habitReminderId(''), inInclusiveRange(1000, 800999));
  });

  test('parseReminderTime accepts valid HH:mm values', () {
    expect(parseReminderTime('08:30'), (hour: 8, minute: 30));
    expect(parseReminderTime('8:05'), (hour: 8, minute: 5));
    expect(parseReminderTime(' 23:59 '), (hour: 23, minute: 59));
    expect(parseReminderTime('00:00'), (hour: 0, minute: 0));
  });

  test('parseReminderTime rejects empty/invalid/out-of-range values', () {
    expect(parseReminderTime(''), isNull);
    expect(parseReminderTime('   '), isNull);
    expect(parseReminderTime('24:00'), isNull);
    expect(parseReminderTime('12:60'), isNull);
    expect(parseReminderTime('9:5'), isNull);
    expect(parseReminderTime('abc'), isNull);
    expect(parseReminderTime('08:30:00'), isNull);
    expect(parseReminderTime('-01:30'), isNull);
  });

  testWidgets('LoadErrorView shows the message and fires retry',
      (tester) async {
    var retries = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LoadErrorView(
            message: 'Loading is taking too long. Please retry.',
            onRetry: () => retries++,
          ),
        ),
      ),
    );

    expect(find.text('HabitFlow couldn\u2019t load'), findsOneWidget);
    expect(find.textContaining('taking too long'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    expect(retries, 1);
  });
}
