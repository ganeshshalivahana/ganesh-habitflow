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
  });

  testWidgets('LoadErrorView shows the message and fires retry', (tester) async {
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
