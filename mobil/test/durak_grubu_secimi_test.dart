import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobil/main.dart';

http.Response yanit(Object veri) => http.Response(
  jsonEncode(veri),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

const baslangicSonucu = {
  'anlasilan_yer': 'Üniversite',
  'cozum_turu': 'durak_eslesmesi',
};

const duraklar = [
  {'durak_kodu': '10947', 'durak_adi': '10947- BATTALGAZİ ERKEK YURDU'},
  {'durak_kodu': '11028', 'durak_adi': '11028- BATTALGAZİ ERKEK YURDU'},
];

Map<String, dynamic> secimYaniti() => {
  'basarili': false,
  'sonuc_turu': null,
  'secenekler': [],
  'baslangic': baslangicSonucu,
  'hedef': {
    'anlasilan_yer': 'Battalgazi erkek yurdu',
    'cozum_turu': 'konum_secimi_gerekli',
    'durak_onerileri': duraklar,
  },
  'hatalar': ['Hedef: Gitmek istediğin durakları seç.'],
};

Map<String, dynamic> rotaYaniti({bool kartGoster = false}) => {
  'basarili': true,
  'sonuc_turu': 'dogrudan',
  'mesaj': 'Aktarmasız seçenekler bulundu.',
  'baslangic': baslangicSonucu,
  'hedef': {
    'anlasilan_yer': 'BATTALGAZİ ERKEK YURDU',
    'cozum_turu': 'durak_eslesmesi',
    'durak_grubu_secildi': true,
  },
  'hatalar': [],
  'secenekler': [
    if (kartGoster)
      {
        'hat_kodu': 'TEST',
        'yon': 'gidis',
        'binis_duragi': {'durak_kodu': '10951', 'durak_adi': 'Üniversite'},
        'inis_duragi': duraklar[1],
        'uygun_inis_duraklari': duraklar,
      },
  ],
};

Future<void> yaz(
  WidgetTester tester,
  String metin, {
  required int index,
}) async {
  final kutu = find.byType(TextFormField).at(index);
  await tester.ensureVisible(kutu);
  await tester.pumpAndSettle();
  await tester.enterText(kutu, metin);
  await tester.pumpAndSettle();
}

Future<void> rotaBul(WidgetTester tester) async {
  final dugme = find.text('Rota bul');

  // Düğme ekranın yukarısında kaldıysa bulunana kadar yukarı kaydır.
  if (dugme.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      dugme,
      -300,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 40,
    );
  }

  expect(dugme, findsOneWidget);

  await tester.ensureVisible(dugme);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));

  await tester.tap(dugme);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> grubuSec(WidgetTester tester) async {
  final dugme = find.text('Bu duraklarla rota ara');

  expect(find.byType(AlertDialog), findsOneWidget);
  expect(dugme, findsOneWidget);

  await tester.ensureVisible(dugme);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));

  await tester.tap(dugme);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void grupIsteginiKontrolEt(Map<String, dynamic> istek) {
  expect(istek['hedef_durak_kodlari'], unorderedEquals(['10947', '11028']));
  expect(istek['hedef_durak_kodu'], isNull);
  expect(istek['hedef_yer_id'], isNull);
  expect(istek['hedef_turu'], 'durak');
}

void main() {
  testWidgets('Hedef grubu iki kodla gönderilir ve cihaz konumu korunur', (
    tester,
  ) async {
    final postlar = <Map<String, dynamic>>[];

    await tester.pumpWidget(
      UlasimApp(
        istemciOlustur: () => MockClient((r) async {
          expect(r.method, 'POST');
          expect(r.url.path, '/rota/dogal-dil');

          final istek = Map<String, dynamic>.from(jsonDecode(r.body) as Map);
          postlar.add(istek);

          return yanit(postlar.length == 1 ? secimYaniti() : rotaYaniti());
        }),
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

    await yaz(tester, 'Battalgazi erkek yurdu', index: 1);
    await rotaBul(tester);

    expect(postlar, hasLength(1));
    expect(find.byType(AlertDialog), findsOneWidget);

    await grubuSec(tester);

    expect(postlar, hasLength(2));
    grupIsteginiKontrolEt(postlar.last);
    expect(postlar.last['baslangic_koordinati'], {
      'enlem': 38.33,
      'boylam': 38.27,
    });
    expect(postlar.last['baslangic_durak_kodlari'], isNull);
    expect(postlar.last['baslangic_durak_kodu'], isNull);
    expect(find.byType(AlertDialog), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Tekrar rota arandığında durak grubu korunur', (tester) async {
    final postlar = <Map<String, dynamic>>[];

    await tester.pumpWidget(
      UlasimApp(
        istemciOlustur: () => MockClient((r) async {
          final istek = Map<String, dynamic>.from(jsonDecode(r.body) as Map);
          postlar.add(istek);

          return yanit(postlar.length == 1 ? secimYaniti() : rotaYaniti());
        }),
      ),
    );

    await yaz(tester, 'Üniversite', index: 0);
    await yaz(tester, 'Battalgazi erkek yurdu', index: 1);

    await rotaBul(tester);
    await grubuSec(tester);

    expect(postlar, hasLength(2));
    grupIsteginiKontrolEt(postlar.last);

    await rotaBul(tester);

    expect(postlar, hasLength(3));
    grupIsteginiKontrolEt(postlar.last);
    expect(find.byType(AlertDialog), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Gruptan sonra belirli iniş seçilince yalnız o kod gönderilir', (
    tester,
  ) async {
    final postlar = <Map<String, dynamic>>[];

    await tester.pumpWidget(
      UlasimApp(
        istemciOlustur: () => MockClient((r) async {
          final istek = Map<String, dynamic>.from(jsonDecode(r.body) as Map);
          postlar.add(istek);

          return yanit(
            postlar.length == 1 ? secimYaniti() : rotaYaniti(kartGoster: true),
          );
        }),
      ),
    );

    await yaz(tester, 'Üniversite', index: 0);
    await yaz(tester, 'Battalgazi erkek yurdu', index: 1);

    await rotaBul(tester);
    await grubuSec(tester);

    expect(postlar, hasLength(2));
    grupIsteginiKontrolEt(postlar.last);

    final baslik = find.text('Bu hatla ulaşılabilen hedef durakları');

    await tester.scrollUntilVisible(
      baslik,
      180,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 30,
    );
    await tester.pumpAndSettle();
    await tester.tap(baslik);
    await tester.pumpAndSettle();

    final tekDurak = find.text('BATTALGAZİ ERKEK YURDU · 10947');

    await tester.scrollUntilVisible(
      tekDurak,
      120,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 20,
    );
    await tester.pumpAndSettle();
    await tester.tap(tekDurak);
    await tester.pumpAndSettle();

    expect(postlar, hasLength(3));
    expect(postlar.last['hedef_durak_kodu'], '10947');
    expect(postlar.last['hedef_durak_kodlari'], isNull);
    expect(postlar.last['hedef_yer_id'], isNull);
    expect(postlar.last['hedef_turu'], 'durak');

    // Tek durak seçimi sonraki aramada da korunmalı.
    await rotaBul(tester);

    expect(postlar, hasLength(4));
    expect(postlar.last['hedef_durak_kodu'], '10947');
    expect(postlar.last['hedef_durak_kodlari'], isNull);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
