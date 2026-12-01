import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geoleq_application/main.dart';

void main() {
  testWidgets('GeoLeqApp builds and displays navigation', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: GeoLeqApp(),
      ),
    );

    expect(find.text('Monitor'), findsOneWidget);
    expect(find.text('Peta OSM'), findsOneWidget);
    expect(find.text('Grafik'), findsOneWidget);
    expect(find.text('Perangkat'), findsOneWidget);
  });
}
