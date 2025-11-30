// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter_test/flutter_test.dart';

import 'package:file_usage_finder/main.dart';

void main() {
  testWidgets('renders main File Usage Finder UI', (WidgetTester tester) async {
    // Build the app and trigger a frame.
    await tester.pumpWidget(const MyApp());

    // Verify the app title is present.
    expect(find.text('File Usage Finder'), findsWidgets);

    // Verify the primary target file label is shown.
    expect(find.text('Target File:'), findsOneWidget);

    // Verify the Scan button text exists.
    expect(find.text('Scan'), findsOneWidget);
  });
}
