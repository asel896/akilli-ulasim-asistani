import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobil/main.dart';

http.Response yanit(Object veri) {
  return http.Response(
    jsonEncode(veri),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}

Future<void> yaz(
  WidgetTester tester,
  String metin, {
  int index = 0,
}) async {
  final kutu = find.byType(TextFormField).at(index);
  await tester.ensureVisible(kutu);
  await tester.pumpAndSettle();
  await tester.enterText(kutu, metin);
  await tester.pumpAndSettle();
}

Future<void> rotaBul(WidgetTester tester) async {
  final dugme = find.text('Rota bul');
  await tester.ensureVisible(dugme);
  await tester.pumpAndSettle();
  await tester.tap(dugme);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Yazarken öneri isteği gönderilmez', (tester) async {
    var istekSayisi = 0;

    final client = MockClient((r) async {
      istekSayisi++;
      return yanit({'oneriler': []});
    });

    await tester.pumpWidget(
      UlasimApp(istemciOlustur: () => client),
    );

    await yaz(tester, 'Nikah Sarayı');
    await yaz(tester, 'yurt', index: 1);
    await tester.pump(const Duration(seconds: 1));

    expect(istekSayisi, 0);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(TextFormField), findsNWidgets(2));

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Belirsiz yer için açıklama gösterilir, seçim penceresi açılmaz', (
    tester,
  ) async {
    final postlar = <Map<String, dynamic>>[];

    final client = MockClient((r) async {
      expect(r.method, 'POST');
      postlar.add(
        Map<String, dynamic>.from(jsonDecode(r.body) as Map),
      );

      return yanit({
        'basarili': false,
        'sonuc_turu': null,
        'secenekler': [],
        'baslangic': {
          'anlasilan_yer': 'Nikah Sarayı',
          'cozum_turu': 'durak_eslesmesi',
        },
        'hedef': {
          'anlasilan_yer': 'Araştırma Hastanesi',
          'cozum_turu': 'adres_netlestirme_gerekli',
          'netlestirme_gerekli': true,
          'eslesme_sayisi': 2,
          'birden_fazla_eslesme': true,
        },
        'hatalar': [
          'Hedef: Bu adla birden fazla yer bulundu. '
              'Mahalle, ilçe veya açık adres ekleyerek netleştir.',
        ],
      });
    });

    await tester.pumpWidget(
      UlasimApp(istemciOlustur: () => client),
    );

    await yaz(tester, 'Nikah Sarayı');
    await yaz(tester, 'Araştırma Hastanesi', index: 1);
    await rotaBul(tester);

    expect(postlar, hasLength(1));
    expect(postlar.single['hedef_metni'], 'Araştırma Hastanesi');
    expect(postlar.single['hedef_yer_id'], isNull);
    expect(
      find.textContaining('Bu adla birden fazla yer bulundu'),
      findsOneWidget,
    );
    expect(find.byType(AlertDialog), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Alternatif iniş kodla aranır ve cihaz konumu korunur', (
    tester,
  ) async {
    final postlar = <Map<String, dynamic>>[];

    final client = MockClient((r) async {
      expect(r.method, 'POST');
      postlar.add(
        Map<String, dynamic>.from(jsonDecode(r.body) as Map),
      );

      return yanit({
        'sonuc_turu': 'dogrudan',
        'secenekler': [
          {
            'hat_kodu': '17A',
            'yon': 'gidis',
            'binis_duragi': {
              'durak_kodu': '12493',
              'durak_adi': 'Biniş',
            },
            'inis_duragi': {
              'durak_kodu': '11475',
              'durak_adi': 'İlk iniş',
            },
            'uygun_inis_duraklari': [
              {
                'durak_kodu': '11475',
                'durak_adi': 'İlk iniş',
              },
              {
                'durak_kodu': '13008',
                'durak_adi': 'Spor Kompleksi',
              },
            ],
          },
        ],
      });
    });

    await tester.pumpWidget(
      UlasimApp(
        istemciOlustur: () => client,
        konumSaglayici: () async => Position(
          latitude: 38.33,
          longitude: 38.27,
          timestamp: DateTime.now(),
          accuracy: 10,
          hasAccuracy: true,
          altitude: 0,
          altitudeAccuracy: 0,
          heading: 0,
          headingAccuracy: 0,
          speed: 0,
          speedAccuracy: 0,
        ),
      ),
    );

    await tester.tap(find.text('Konumumu kullan'));
    await tester.pumpAndSettle();

    await yaz(tester, 'İnönü Üniversitesi', index: 1);
    await rotaBul(tester);

    expect(postlar, hasLength(1));

    final baslik = find.text(
      'Bu hatla ulaşılabilen hedef durakları',
    );

    await tester.scrollUntilVisible(
      baslik,
      180,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 25,
    );
    await tester.pumpAndSettle();

    expect(baslik.hitTestable(), findsOneWidget);
    await tester.tap(baslik);
    await tester.pumpAndSettle();

    final durak = find.text('Spor Kompleksi · 13008');

    await tester.scrollUntilVisible(
      durak,
      120,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 15,
    );
    await tester.pumpAndSettle();

    expect(durak.hitTestable(), findsOneWidget);
    await tester.tap(durak);
    await tester.pumpAndSettle();

    expect(postlar, hasLength(2));
    expect(postlar.last['hedef_durak_kodu'], '13008');
    expect(postlar.last['hedef_turu'], 'durak');
    expect(
      postlar.last['baslangic_koordinati'],
      {'enlem': 38.33, 'boylam': 38.27},
    );

    await tester.pumpWidget(const SizedBox.shrink());
  });
}