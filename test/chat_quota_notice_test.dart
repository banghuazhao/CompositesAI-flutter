import 'package:domain/chat/entities/chat_quota.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swiftcomp/presentation/chat/views/chat_quota_notice.dart';

void main() {
  testWidgets('retry waits for the local reset without sending automatically',
      (tester) async {
    final reset = DateTime.now().add(const Duration(minutes: 5));
    var retries = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChatQuotaNotice(
            quota: ChatQuotaException(
              kind: ChatQuotaKind.tokens,
              resetAt: reset.toUtc(),
            ),
            onRetry: () => retries++,
          ),
        ),
      ),
    );

    expect(find.text('Daily token limit reached'), findsOneWidget);
    final retry = find.widgetWithText(TextButton, 'Retry response');
    expect(tester.widget<TextButton>(retry).onPressed, isNull);
    final material = MaterialLocalizations.of(tester.element(retry));
    final date = material.formatMediumDate(reset);
    final time = material.formatTimeOfDay(TimeOfDay.fromDateTime(reset));
    expect(find.text('Your allowance resets at $date, $time.'), findsOneWidget);

    await tester.pump(const Duration(minutes: 6));

    expect(retries, 0);
    expect(tester.widget<TextButton>(retry).onPressed, isNotNull);
    await tester.tap(retry);
    expect(retries, 1);
  });
}
