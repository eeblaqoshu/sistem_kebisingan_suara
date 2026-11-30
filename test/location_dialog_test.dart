import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoleq_application/data/services/location_service.dart';
import 'package:geoleq_application/core/widgets/location_confirmation_dialog.dart';

void main() {
  testWidgets('showLocationConfirmationDialog displays serviceDisabled message',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () {
                showLocationConfirmationDialog(
                  context,
                  status: LocationStatus.serviceDisabled,
                );
              },
              child: const Text('Show Dialog'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Show Dialog'));
    await tester.pumpAndSettle();

    expect(find.text('Layanan GPS Belum Aktif'), findsOneWidget);
    expect(find.text('Buka Pengaturan GPS'), findsOneWidget);
    expect(find.text('Batal / Nanti'), findsOneWidget);
  });

  testWidgets('showLocationConfirmationDialog displays permissionDenied message',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () {
                showLocationConfirmationDialog(
                  context,
                  status: LocationStatus.permissionDenied,
                );
              },
              child: const Text('Show Dialog'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Show Dialog'));
    await tester.pumpAndSettle();

    expect(find.text('Izin Akses Lokasi Diperlukan'), findsOneWidget);
    expect(find.text('Izinkan Lokasi'), findsOneWidget);
  });
}
