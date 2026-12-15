import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobil/konum_kontrolu.dart';
import 'package:mobil/main.dart';

Position ornek({double accuracy = 25, bool bildirildi = false,
    DateTime? zaman, double lat = 38.34}) => Position(
  latitude: lat, longitude: 38.29, timestamp: zaman ?? DateTime.now(),
  accuracy: accuracy, hasAccuracy: bildirildi,
  altitude: 0, altitudeAccuracy: 0, heading: 0, headingAccuracy: 0,
  speed: 0, speedAccuracy: 0,
);

void main() {
  test('Webde bayrak eksik olsa da pozitif doğruluk kullanılır', () {
    expect(bildirilenKonumDogrulugu(ornek(), web: true),25);
  });
  test('Webde bildirilmemiş sıfır doğruluk kabul edilmez', () {
    expect(bildirilenKonumDogrulugu(ornek(accuracy:0),web:true),isNull);
  });
  test('Native tarafta platform bayrağı korunur', () {
    expect(bildirilenKonumDogrulugu(ornek(),web:false),isNull);
    expect(bildirilenKonumDogrulugu(ornek(bildirildi:true),web:false),25);
  });
  test('Geçersiz doğruluklar aktarılmaz', () {
    for (final a in [-1.0,double.nan,double.infinity]) {
      expect(bildirilenKonumDogrulugu(ornek(accuracy:a,bildirildi:true),web:true),isNull);
    }
  });
  test('60 saniyelik ölçüm sınırı uygulanır', () {
    final t=DateTime.utc(2026,12,2,12);
    expect(konumZamaniGecerli(t.subtract(const Duration(seconds:60)),t),isTrue);
    expect(konumZamaniGecerli(t.subtract(const Duration(seconds:61)),t),isFalse);
  });
  test('Gelecek ölçüm zamanı reddedilir', () {
    final t=DateTime.utc(2026,12,2,12);
    expect(konumZamaniGecerli(t.add(const Duration(seconds:6)),t),isFalse);
  });
  test('Saat dilimi ölçüm yaşını değiştirmez', () {
    final t=DateTime.utc(2026,12,2,12);
    expect(konumZamaniGecerli(t.toLocal(),t),isTrue);
  });
  test('Eski ölçüm reddedilir', () {
    final t=DateTime.utc(2026,12,2,12);
    expect(() => konumOlcumunuDogrula(ornek(zaman:t.subtract(const Duration(minutes:2))),t),throwsException);
  });
  test('Geçersiz koordinat reddedilir', () {
    final t=DateTime.now();
    expect(() => konumOlcumunuDogrula(ornek(lat:91,zaman:t),t),throwsException);
  });
  testWidgets('Eski ölçüm başlangıç olarak yazılmaz', (tester) async {
    await tester.pumpWidget(UlasimApp(konumSaglayici: () async =>
      ornek(bildirildi:true,zaman:DateTime.now().subtract(const Duration(minutes:2)))));
    await tester.tap(find.text('Konumumu kullan'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
    find.textContaining('Konum ölçümü güncel değil'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('Konum ölçümü güncel değil'),findsOneWidget);
    expect(find.text('Konumum'),findsNothing);
  });  testWidgets('Yüksek belirsizlik kullanıcıya sorulur ve iptal edilebilir', (tester) async {
    await tester.pumpWidget(UlasimApp(konumSaglayici: () async =>
      ornek(accuracy:800,bildirildi:true)));
    await tester.tap(find.text('Konumumu kullan'));
    await tester.pumpAndSettle();
    expect(find.text('Konumunu kontrol et'),findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton,'Vazgeç'));
    await tester.pumpAndSettle();
    expect(find.text('Konumum'),findsNothing);
  });
}
