// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:studio/app.dart';

void main() {
  testWidgets('app boots with title and three nav destinations',
      (tester) async {
    await tester.pumpWidget(const StudioApp());
    await tester.pumpAndSettle();

    expect(find.text('Animon Studio — Manifest'), findsOneWidget);
    expect(find.text('Manifest'), findsOneWidget);
    expect(find.text('Curves'), findsOneWidget);
    expect(find.text('Export'), findsOneWidget);

    await tester.tap(find.text('Curves'));
    await tester.pumpAndSettle();
    expect(find.text('Animon Studio — Curves'), findsOneWidget);

    await tester.tap(find.text('Export'));
    await tester.pumpAndSettle();
    expect(find.text('Animon Studio — Export'), findsOneWidget);
  });
}
