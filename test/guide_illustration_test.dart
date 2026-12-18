import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/models/app_guide.dart';
import 'package:offline_nail_demo/widgets/guide_illustration.dart';

void main() {
  testWidgets('every offline guide miniature fits narrow and wide cards', (
    tester,
  ) async {
    for (final width in [244.0, 500.0]) {
      for (final topic in GuideTopic.values) {
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: Center(
                child: SizedBox(
                  width: width,
                  height: width / 2.15,
                  child: GuideIllustration(topic: topic),
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull, reason: '$topic at $width');
      }
    }
  });
}
