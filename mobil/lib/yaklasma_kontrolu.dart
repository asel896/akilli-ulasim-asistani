import 'dart:math' as math;

class YaklasmaSonucu {
  const YaklasmaSonucu({
    required this.kabul,
    required this.mesaj,
    this.mesafe,
    this.uyari = false,
  });
  final bool kabul;
  final String mesaj;
  final double? mesafe;
  final bool uyari;
}

bool gecerliTakipKoordinati(double lat, double lon) =>
    lat.isFinite &&
    lon.isFinite &&
    lat.abs() <= 90 &&
    lon.abs() <= 180 &&
    (lat != 0 || lon != 0);

double takipMesafesi(double lat1, double lon1, double lat2, double lon2) {
  final r = math.pi / 180;
  final a =
      math.pow(math.sin((lat2 - lat1) * r / 2), 2) +
      math.cos(lat1 * r) *
          math.cos(lat2 * r) *
          math.pow(math.sin((lon2 - lon1) * r / 2), 2);
  return 6371008.8 * 2 * math.asin(math.sqrt(a.clamp(0, 1)));
}

class YaklasmaKontrolu {
  YaklasmaKontrolu(this.hedefEnlem, this.hedefBoylam) {
    if (!gecerliTakipKoordinati(hedefEnlem, hedefBoylam)) {
      throw ArgumentError('Hedef koordinatı geçersiz.');
    }
  }
  final double hedefEnlem;
  final double hedefBoylam;
  DateTime? _sonOlcum;
  DateTime? _ilkYakinOlcum;
  DateTime? _ilkYakinGelisi;
  bool _bildirildi = false;

  void _yakinligiSifirla() {
    _ilkYakinOlcum = null;
    _ilkYakinGelisi = null;
  }

  YaklasmaSonucu degerlendir({
    required double enlem,
    required double boylam,
    required double? dogruluk,
    required DateTime olcumZamani,
    required DateTime simdi,
  }) {
    final yas = simdi.toUtc().difference(olcumZamani.toUtc());
    if (!gecerliTakipKoordinati(enlem, boylam) ||
        yas > const Duration(seconds: 15) ||
        yas < const Duration(seconds: -5)) {
      _yakinligiSifirla();
      return const YaklasmaSonucu(
        kabul: false,
        mesaj: 'Güncel ve geçerli konum bekleniyor.',
      );
    }
    if (dogruluk == null ||
        !dogruluk.isFinite ||
        dogruluk < 0 ||
        dogruluk > 150) {
      _yakinligiSifirla();
      return const YaklasmaSonucu(
        kabul: false,
        mesaj: 'Konum belirsizliği yüksek veya bilinmiyor. Yaklaşma uyarısı bekletiliyor.',
      );
    }
    if (_sonOlcum != null && !olcumZamani.isAfter(_sonOlcum!)) {
      return const YaklasmaSonucu(
        kabul: false,
        mesaj: 'Yeni konum ölçümü bekleniyor.',
      );
    }
    _sonOlcum = olcumZamani;
    final mesafe = takipMesafesi(enlem, boylam, hedefEnlem, hedefBoylam);
    if (mesafe + dogruluk > 250) {
      _yakinligiSifirla();
      return YaklasmaSonucu(
        kabul: true,
        mesafe: mesafe,
        mesaj: 'İzlenen durağa yaklaşık ${mesafe.round()} m (kuş uçuşu).',
      );
    }
    _ilkYakinOlcum ??= olcumZamani;
    _ilkYakinGelisi ??= simdi;
    final teyit =
        olcumZamani.difference(_ilkYakinOlcum!) >= const Duration(seconds: 3) &&
        simdi.difference(_ilkYakinGelisi!) >= const Duration(seconds: 3);
    final uyari = teyit && !_bildirildi;
    if (uyari) _bildirildi = true;
    return YaklasmaSonucu(
      kabul: true,
      mesafe: mesafe,
      uyari: uyari,
      mesaj: uyari
          ? 'Durağa yaklaşıyorsun. Durağı kontrol et.'
          : 'Durağa yakın konum alındı; yeni ölçümle kontrol ediliyor.',
    );
  }
}
