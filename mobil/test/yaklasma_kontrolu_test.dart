import 'package:flutter_test/flutter_test.dart';
import 'package:mobil/yaklasma_kontrolu.dart';

void main() {
  final zaman = DateTime.utc(2026, 12, 2, 12);
  YaklasmaSonucu olc(
    YaklasmaKontrolu k,
    int saniye, {
    double lat = 38.34005,
    double? dogruluk = 10,
    int? yas,
  }) {
    final simdi = zaman.add(Duration(seconds: saniye));
    return k.degerlendir(
      enlem: lat,
      boylam: 38.29,
      dogruluk: dogruluk,
      olcumZamani: simdi.subtract(Duration(seconds: yas ?? 0)),
      simdi: simdi,
    );
  }

  test('İlk yakın ölçüm tek başına uyarmaz', () {
    expect(olc(YaklasmaKontrolu(38.34, 38.29), 0).uyari, isFalse);
  });
  test('İkinci güncel ölçümle bir kez uyarır', () {
    final k = YaklasmaKontrolu(38.34, 38.29);
    olc(k, 0);
    expect(olc(k, 3).uyari, isTrue);
    expect(olc(k, 6).uyari, isFalse);
  });
  test('İki ölçüm arasında en az üç saniye gerekir', () {
    final k = YaklasmaKontrolu(38.34, 38.29);
    olc(k, 0);
    expect(olc(k, 2).uyari, isFalse);
    expect(olc(k, 3).uyari, isTrue);
  });
  test('Konum belirsizliği mesafeye eklenir', () {
    final k = YaklasmaKontrolu(38.34, 38.29);
    olc(k, 0, lat: 38.3418, dogruluk: 100);
    expect(olc(k, 3, lat: 38.3418, dogruluk: 100).uyari, isFalse);
  });
  test('Eski ölçüm uyarmaz', () {
    final k = YaklasmaKontrolu(38.34, 38.29);
    expect(olc(k, 0, yas: 16).kabul, isFalse);
    expect(olc(k, 3, yas: 16).uyari, isFalse);
  });
  test('Belirsizliği yüksek ölçüm uyarmaz', () {
    final k = YaklasmaKontrolu(38.34, 38.29);
    expect(olc(k, 0, dogruluk: 151).kabul, isFalse);
  });
  test('Bilinmeyen doğruluk uyarmaz', () {
    expect(
      olc(YaklasmaKontrolu(38.34, 38.29), 0, dogruluk: null).kabul,
      isFalse,
    );
  });
  test('Geçersiz doğruluk uyarmaz', () {
    for (final d in [double.nan, double.infinity, -1.0]) {
      expect(
        olc(YaklasmaKontrolu(38.34, 38.29), 0, dogruluk: d).kabul,
        isFalse,
      );
    }
  });
  test('Uzaklaşma yakın ölçüm sayacını sıfırlar', () {
    final k = YaklasmaKontrolu(38.34, 38.29);
    olc(k, 0);
    olc(k, 3, lat: 38.35);
    expect(olc(k, 6).uyari, isFalse);
    expect(olc(k, 9).uyari, isTrue);
  });
  test('Aynı ölçüm tekrar sayılmaz', () {
    final k = YaklasmaKontrolu(38.34, 38.29);
    olc(k, 0);
    final r = k.degerlendir(
      enlem: 38.34005,
      boylam: 38.29,
      dogruluk: 10,
      olcumZamani: zaman,
      simdi: zaman.add(const Duration(seconds: 4)),
    );
    expect(r.kabul, isFalse);
    expect(r.uyari, isFalse);
  });
  test('Gelecekteki ölçüm reddedilir', () {
    expect(olc(YaklasmaKontrolu(38.34, 38.29), 0, yas: -6).kabul, isFalse);
  });
  test('Geçersiz koordinat reddedilir', () {
    expect(
      olc(YaklasmaKontrolu(38.34, 38.29), 0, lat: double.nan).kabul,
      isFalse,
    );
  });
  test('Hedef koordinatı geçerli olmalı', () {
    expect(() => YaklasmaKontrolu(91, 38), throwsArgumentError);
  });
  test('Haversine aynı nokta için sıfır verir', () {
    expect(takipMesafesi(38.34, 38.29, 38.34, 38.29), 0);
  });
  test('Bozuk ölçüm iki yakın ölçümün arasını keser', () {
    final k = YaklasmaKontrolu(38.34, 38.29);
    olc(k, 0);
    olc(k, 2, dogruluk: null);
    expect(olc(k, 4).uyari, isFalse);
    expect(olc(k, 7).uyari, isTrue);
  });
}
