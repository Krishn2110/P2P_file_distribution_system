import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bluetooth_sharing/main.dart';

void main() {
  testWidgets('App loads smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const MeshShareApp());

    // Verify that the title text is found.
    expect(find.text('Mesh Share'), findsOneWidget);
  });
}
