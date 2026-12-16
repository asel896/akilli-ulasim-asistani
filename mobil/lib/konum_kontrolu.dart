import 'package:geolocator/geolocator.dart';

bool konumZamaniGecerli(DateTime olcum, DateTime simdi) {
  final yas = simdi.toUtc().difference(olcum.toUtc());
  return yas <= const Duration(seconds: 60) &&
      yas >= const Duration(seconds: -5);
}

void konumOlcumunuDogrula(Position konum, DateTime simdi) {
  final lat = konum.latitude;
  final lon = konum.longitude;
  if (!lat.isFinite ||
      !lon.isFinite ||
      lat.abs() > 90 ||
      lon.abs() > 180 ||
      (lat == 0 && lon == 0)) {
    throw Exception(
      'Geçerli konum alınamadı. Yeniden dene veya başlangıcı elle yaz.',
    );
  }
  if (!konumZamaniGecerli(konum.timestamp, simdi)) {
    throw Exception(
      'Konum ölçümü güncel değil. Cihaz saatini kontrol edip '
      'Konumumu kullan düğmesiyle yeniden dene.',
    );
  }
}

double? bildirilenKonumDogrulugu(Position konum, {required bool web}) {
  final deger = konum.accuracy;
  if (!deger.isFinite || deger < 0) return null;
  if (konum.hasAccuracy || (web && deger > 0)) return deger;
  return null;
}
