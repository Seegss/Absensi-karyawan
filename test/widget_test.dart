
import 'package:flutter_test/flutter_test.dart';
import 'package:absensi/main.dart';

void main() {
  testWidgets('Dashboard Absensi Karyawan tampil',
      (WidgetTester tester) async {

    await tester.pumpWidget(const AbsensiApp());

    expect(find.text('ABSENSI KARYAWAN'), findsOneWidget);
    expect(find.text('Nama Karyawan'), findsOneWidget);
    expect(find.text('ABSENSI MASUK'), findsOneWidget);
    expect(find.text('ABSENSI PULANG'), findsOneWidget);
    expect(find.text('Riwayat Hari Ini'), findsOneWidget);
  });
}
