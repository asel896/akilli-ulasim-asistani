import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mobil/yolculuk_takibi.dart';

void main() {
  final zaman = DateTime.utc(2026, 12, 2, 12);

  const hedef = {'durak_adi': 'Test İniş', 'enlem': 38.34, 'boylam': 38.29};

  Position konum(DateTime t, {double dogruluk = 10}) => Position(
    latitude: 38.34005,
    longitude: 38.29,
    timestamp: t,
    accuracy: dogruluk,
    hasAccuracy: true,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );

  Widget ekran(YolculukTakibi takip) => MaterialApp(
    home: Scaffold(body: SingleChildScrollView(child: takip)),
  );

  testWidgets('Takip kullanıcı başlatmadan konum dinlemez', (tester) async {
    var cagrilar = 0;

    await tester.pumpWidget(
      ekran(
        YolculukTakibi(
          secenek: const {'inis_duragi': hedef},
          konumAkisi: () {
            cagrilar++;
            return const Stream<Position>.empty();
          },
        ),
      ),
    );

    await tester.pumpAndSettle();
    expect(cagrilar, 0);
  });

  testWidgets('Yaklaşma uyarısı bir kez verilir ve akış kapanır', (
    tester,
  ) async {
    var simdi = zaman;
    var titresimler = 0;
    var iptaller = 0;

    final akis = StreamController<Position>(
      onCancel: () {
        iptaller++;
      },
    );
    addTearDown(akis.close);

    await tester.pumpWidget(
      ekran(
        YolculukTakibi(
          secenek: const {'inis_duragi': hedef},
          konumAkisi: () => akis.stream,
          saat: () => simdi,
          titresim: () async {
            titresimler++;
          },
        ),
      ),
    );

    await tester.tap(find.text('Araca bindim, takibi başlat'));
    await tester.pumpAndSettle();

    akis.add(konum(simdi));
    await tester.pump();
    expect(titresimler, 0);

    simdi = simdi.add(const Duration(seconds: 3));
    akis.add(konum(simdi));
    await tester.pumpAndSettle();

    expect(titresimler, 1);
    expect(iptaller, 1);
    expect(find.text('Konum takibi kapalı'), findsOneWidget);
  });

  testWidgets('Ekran kapanınca dinleme iptal edilir', (tester) async {
    var iptaller = 0;

    final akis = StreamController<Position>(
      onCancel: () {
        iptaller++;
      },
    );
    addTearDown(akis.close);

    await tester.pumpWidget(
      ekran(
        YolculukTakibi(
          secenek: const {'inis_duragi': hedef},
          konumAkisi: () => akis.stream,
        ),
      ),
    );

    await tester.tap(find.text('Araca bindim, takibi başlat'));
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    expect(iptaller, 1);
  });

  testWidgets('Arka plana geçince takip durur', (tester) async {
    var iptaller = 0;

    final akis = StreamController<Position>(
      onCancel: () {
        iptaller++;
      },
    );
    addTearDown(akis.close);

    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );

    await tester.pumpWidget(
      ekran(
        YolculukTakibi(
          secenek: const {'inis_duragi': hedef},
          konumAkisi: () => akis.stream,
        ),
      ),
    );

    await tester.tap(find.text('Araca bindim, takibi başlat'));
    await tester.pumpAndSettle();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    expect(iptaller, 1);
    expect(find.textContaining('Takip duraklatıldı'), findsOneWidget);
  });

  testWidgets('Aktarmadan sonra ikinci etap kendiliğinden başlamaz', (
    tester,
  ) async {
    var simdi = zaman;
    var cagrilar = 0;

    final ilk = StreamController<Position>();
    final ikinci = StreamController<Position>();

    addTearDown(ilk.close);
    addTearDown(ikinci.close);

    await tester.pumpWidget(
      ekran(
        YolculukTakibi(
          secenek: const {
            'birinci_hat': {'hat_kodu': 'A'},
            'ikinci_hat': {'hat_kodu': 'B'},
            'aktarma': {'inilecek_durak': hedef},
            'inis_duragi': hedef,
          },
          konumAkisi: () {
            cagrilar++;
            return cagrilar == 1 ? ilk.stream : ikinci.stream;
          },
          saat: () => simdi,
          titresim: () async {},
        ),
      ),
    );

    await tester.tap(find.text('İlk araca bindim, takibi başlat'));
    await tester.pumpAndSettle();

    ilk.add(konum(simdi));
    await tester.pump();

    simdi = simdi.add(const Duration(seconds: 3));
    ilk.add(konum(simdi));
    await tester.pumpAndSettle();

    expect(cagrilar, 1);

    final dugme = find.text('İkinci araca bindim, takibi başlat');
    await tester.ensureVisible(dugme);
    await tester.tap(dugme);
    await tester.pumpAndSettle();

    expect(cagrilar, 2);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('30 saniye güvenilir ölçüm gelmezse takip durur', (tester) async {
    var simdi = zaman;
    var iptaller = 0;

    final akis = StreamController<Position>(
      onCancel: () {
        iptaller++;
      },
    );
    addTearDown(akis.close);

    await tester.pumpWidget(
      ekran(
        YolculukTakibi(
          secenek: const {'inis_duragi': hedef},
          konumAkisi: () => akis.stream,
          saat: () => simdi,
        ),
      ),
    );

    await tester.tap(find.text('Araca bindim, takibi başlat'));
    await tester.pumpAndSettle();

    simdi = simdi.add(const Duration(seconds: 31));
    await tester.pump(const Duration(seconds: 31));

    expect(find.textContaining('30 saniyedir güvenilir'), findsOneWidget);
    expect(iptaller, 1);
  });

  for (final eskiOlcum in [true, false]) {
    testWidgets(
      eskiOlcum ? 'Eski ölçümler uyarı üretmez, güncel ölçümlerle takip sürer' : 'Doğruluğu düşük ölçümler uyarı üretmez, güvenilir ölçümlerle takip sürer',
      (tester) async {
        var simdi = zaman;
        var titresimler = 0;

        final akis = StreamController<Position>();
        addTearDown(akis.close);

        await tester.pumpWidget(
          ekran(
            YolculukTakibi(
              secenek: const {'inis_duragi': hedef},
              konumAkisi: () => akis.stream,
              saat: () => simdi,
              titresim: () async {
                titresimler++;
              },
            ),
          ),
        );

        await tester.tap(find.text('Araca bindim, takibi başlat'));
        await tester.pumpAndSettle();

        // Hedefe yakın olsa da geçersiz ölçümler uyarı üretmemeli.
        for (var i = 0; i < 2; i++) {
          akis.add(
            konum(
              eskiOlcum ? simdi.subtract(const Duration(seconds: 30)) : simdi,
              dogruluk: eskiOlcum ? 10 : 200,
            ),
          );
          await tester.pump();

          expect(titresimler, 0);

          simdi = simdi.add(const Duration(seconds: 3));
        }

        // İlk güvenilir yakın ölçüm tek başına yeterli değil.
        akis.add(konum(simdi));
        await tester.pump();

        expect(titresimler, 0);

        // İkinci güvenilir yakın ölçümle uyarı verilmeli.
        simdi = simdi.add(const Duration(seconds: 3));
        akis.add(konum(simdi));
        await tester.pumpAndSettle();

        expect(titresimler, 1);
        expect(find.text('Konum takibi kapalı'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets('Her etap yalnız kendi iniş durağına yaklaşınca uyarır', (
    tester,
  ) async {
    var simdi = zaman;
    var titresimler = 0;
    var akisCagrilari = 0;

    const aktarmaDuragi = {
      'durak_adi': 'Test Aktarma',
      'enlem': 38.34,
      'boylam': 38.29,
    };

    const sonDurak = {
      'durak_adi': 'Test Son İniş',
      'enlem': 38.36,
      'boylam': 38.31,
    };

    final ilkAkis = StreamController<Position>();
    final ikinciAkis = StreamController<Position>();

    addTearDown(ilkAkis.close);
    addTearDown(ikinciAkis.close);

    Position durakta(Map<String, Object> durak) => Position(
      latitude: (durak['enlem'] as num).toDouble(),
      longitude: (durak['boylam'] as num).toDouble(),
      timestamp: simdi,
      accuracy: 10,
      hasAccuracy: true,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );

    Future<void> ikiOlcumGonder(
      StreamController<Position> akis,
      Map<String, Object> durak,
    ) async {
      akis.add(durakta(durak));
      await tester.pump();

      simdi = simdi.add(const Duration(seconds: 3));
      akis.add(durakta(durak));
      await tester.pumpAndSettle();

      simdi = simdi.add(const Duration(seconds: 3));
    }

    await tester.pumpWidget(
      ekran(
        YolculukTakibi(
          secenek: const {
            'birinci_hat': {'hat_kodu': 'A'},
            'ikinci_hat': {'hat_kodu': 'B'},
            'aktarma': {'inilecek_durak': aktarmaDuragi},
            'inis_duragi': sonDurak,
          },
          konumAkisi: () {
            akisCagrilari++;
            return akisCagrilari == 1 ? ilkAkis.stream : ikinciAkis.stream;
          },
          saat: () => simdi,
          titresim: () async {
            titresimler++;
          },
        ),
      ),
    );

    await tester.tap(find.text('İlk araca bindim, takibi başlat'));
    await tester.pumpAndSettle();

    expect(find.text('İzlenen durak: Test Aktarma'), findsOneWidget);

    // İlk etapta son iniş durağında olmak uyarı üretmemeli.
    await ikiOlcumGonder(ilkAkis, sonDurak);
    expect(titresimler, 0);

    // Aktarma durağına yaklaşınca ilk uyarı verilmeli.
    await ikiOlcumGonder(ilkAkis, aktarmaDuragi);
    expect(titresimler, 1);
    expect(akisCagrilari, 1);
    expect(ilkAkis.hasListener, isFalse);
    expect(find.text('Konum takibi kapalı'), findsOneWidget);

    // İkinci etap kullanıcı başlatmadan açılmamalı.
    final ikinciDugme = find.text('İkinci araca bindim, takibi başlat');
    expect(ikinciDugme, findsOneWidget);

    await tester.ensureVisible(ikinciDugme);
    await tester.tap(ikinciDugme);
    await tester.pumpAndSettle();

    expect(akisCagrilari, 2);
    expect(find.text('İzlenen durak: Test Son İniş'), findsOneWidget);

    // İkinci etapta eski aktarma durağı uyarı üretmemeli.
    await ikiOlcumGonder(ikinciAkis, aktarmaDuragi);
    expect(titresimler, 1);

    // Son iniş durağına yaklaşınca ikinci uyarı verilmeli.
    await ikiOlcumGonder(ikinciAkis, sonDurak);
    expect(titresimler, 2);
    expect(ikinciAkis.hasListener, isFalse);
    expect(find.text('Konum takibi kapalı'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final hataIleKesilsin in [true, false]) {
    testWidgets(
      hataIleKesilsin
          ? 'Konum akışı hata verince durur ve yeniden başlatılabilir'
          : 'Konum akışı kapanınca durur ve yeniden başlatılabilir',
      (tester) async {
        var simdi = zaman;
        var akisCagrilari = 0;
        var titresimler = 0;

        final ilkAkis = StreamController<Position>();
        final ikinciAkis = StreamController<Position>();

        // İlk akış test sırasında kapatılmış olabilir.
        // Kapalı akışın close() Future'ını temizlikte tekrar bekleme.
        addTearDown(() async {
          if (!ilkAkis.isClosed) {
            await ilkAkis.close();
          }
        });

        addTearDown(() async {
          if (!ikinciAkis.isClosed) {
            await ikinciAkis.close();
          }
        });

        await tester.pumpWidget(
          ekran(
            YolculukTakibi(
              secenek: const {'inis_duragi': hedef},
              konumAkisi: () {
                akisCagrilari++;
                return akisCagrilari == 1 ? ilkAkis.stream : ikinciAkis.stream;
              },
              saat: () => simdi,
              titresim: () async {
                titresimler++;
              },
            ),
          ),
        );

        await tester.tap(find.text('Araca bindim, takibi başlat'));
        await tester.pumpAndSettle();

        expect(akisCagrilari, 1);
        expect(find.text('Konum takibi açık'), findsOneWidget);

        // Kesinti öncesinde yalnız bir yakın ölçüm gönder.
        ilkAkis.add(konum(simdi));
        await tester.pump();

        expect(titresimler, 0);

        if (hataIleKesilsin) {
          ilkAkis.addError(StateError('Kontrollü akış hatası'));
          await tester.pumpAndSettle();
        } else {
          final kapanma = ilkAkis.close();
          await tester.pumpAndSettle();
          await kapanma;
        }

        expect(find.text('Konum takibi kapalı'), findsOneWidget);
        expect(ilkAkis.hasListener, isFalse);
        expect(titresimler, 0);
        expect(akisCagrilari, 1);

        expect(
          find.textContaining(
            hataIleKesilsin ? 'Konum akışı kesildi' : 'Konum akışı bitti',
          ),
          findsOneWidget,
        );

        // Kullanıcı başlatmadan yeni akış açılmamalı.
        final baslatDugmesi = find.text('Araca bindim, takibi başlat');

        await tester.ensureVisible(baslatDugmesi);
        await tester.tap(baslatDugmesi);
        await tester.pumpAndSettle();

        expect(akisCagrilari, 2);
        expect(find.text('Konum takibi açık'), findsOneWidget);

        // Önceki akıştaki yakın ölçüm yeni takibe taşınmamalı.
        simdi = simdi.add(const Duration(seconds: 3));
        ikinciAkis.add(konum(simdi));
        await tester.pump();

        expect(titresimler, 0);

        // Yeni akışın ikinci güvenilir ölçümüyle uyarı verilmeli.
        simdi = simdi.add(const Duration(seconds: 3));
        ikinciAkis.add(konum(simdi));
        await tester.pumpAndSettle();

        expect(titresimler, 1);
        expect(ikinciAkis.hasListener, isFalse);
        expect(find.text('Konum takibi kapalı'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
