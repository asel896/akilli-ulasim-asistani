import 'dart:async';
import 'dart:convert';

import 'konum_kontrolu.dart';
import 'rota_haritasi.dart';
import 'konum_arama_alani.dart';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import 'api_ayarlari.dart';


void main() => runApp(const UlasimApp());

class UlasimApp extends StatelessWidget {
  const UlasimApp({super.key, this.konumSaglayici, this.istemciOlustur});

  final Future<Position> Function()? konumSaglayici;
  final http.Client Function()? istemciOlustur;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Akıllı Ulaşım',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      home: RotaEkrani(
        konumSaglayici: konumSaglayici,
        istemciOlustur: istemciOlustur,
      ),
    );
  }
}

class RotaEkrani extends StatefulWidget {
  const RotaEkrani({super.key, this.konumSaglayici, this.istemciOlustur});

  final Future<Position> Function()? konumSaglayici;
  final http.Client Function()? istemciOlustur;

  @override
  State<RotaEkrani> createState() => _RotaEkraniState();
}

class _RotaEkraniState extends State<RotaEkrani> {
  final _form = GlobalKey<FormState>();
  final _baslangic = TextEditingController();
  final _hedef = TextEditingController();

  bool _yukleniyor = false;
  bool _konumAliniyor = false;
  Map<String, double>? _cihazKonumu;
  Map<String, double>? _baslangicKoordinati;
  Map<String, double>? _hedefKoordinati;
  double? _konumDogrulugu;
  DateTime? _konumAlinmaZamani;
  String? _mesaj;
  Map<String, dynamic>? _sonuc;
  http.Client? _istemci;
  Map<String, dynamic>? _basSecim;
  Map<String, dynamic>? _hedefSecim;

  void _oneriSec(bool baslangic, Map<String, dynamic> aday) {
    if (_yukleniyor || _konumAliniyor) return;

    if (baslangic && _cihazKonumu != null) {
      _konumuBirak(metniTemizle: false);
    }

    setState(() {
      if (baslangic) {
        _baslangicKoordinati = null;
        _basSecim = Map<String, dynamic>.from(aday);
        _baslangic.text = aday['ad'].toString();
      } else {
        _hedefKoordinati = null;
        _hedefSecim = Map<String, dynamic>.from(aday);
        _hedef.text = aday['ad'].toString();
      }

      _sonuc = null;
      _mesaj = null;
    });
  }

  void _durakSec(bool baslangic, Map<String, dynamic> durak) {
    final kod = durak['durak_kodu']?.toString();

    if (kod == null || kod.isEmpty || _yukleniyor || _konumAliniyor) {
      return;
    }

    // Başlangıç seçimi GPS'yi bırakır; hedef seçimi GPS'yi korur.
    _oneriSec(baslangic, {
      'tur': 'durak',
      'durak_kodu': kod,
      'ad': _durakAdi(durak),
    });

    _rotaAra();
  }

  Map<String, dynamic> _nesne(dynamic deger) {
    return deger is Map
        ? Map<String, dynamic>.from(deger)
        : <String, dynamic>{};
  }

  List<dynamic> _liste(dynamic deger) {
    return deger is List ? deger : <dynamic>[];
  }

  String _durakAdi(dynamic deger) {
    final ad = _nesne(deger)['durak_adi']?.toString();

    if (ad == null || ad.trim().isEmpty) {
      return 'Durak bilgisi yok';
    }

    return ad.replaceFirst(RegExp(r'^\s*\d+\s*[-–]\s*'), '').trim();
  }

  String _yon(dynamic deger) {
    return switch (deger) {
      'gidis' => 'Gidiş',
      'donus' => 'Dönüş',
      _ => deger?.toString() ?? '',
    };
  }

  List<Map<String, dynamic>> _secimDuraklari(Map<String, dynamic> konum) {
    final oneriler = _liste(konum['durak_onerileri']);

    final kaynak = oneriler.isNotEmpty
        ? oneriler
        : _liste(konum['ayni_adli_duraklar']);

    return kaynak
        .whereType<Map>()
        .map((d) => _nesne(d))
        .where(
          (d) =>
              d['durak_kodu'] != null &&
              d['durak_adi'] != null &&
              d['durak_adi'].toString().trim().isNotEmpty,
        )
        .toList();
  }

  List<Map<String, dynamic>> _yerAdaylari(Map<String, dynamic> konum) {
    return _liste(konum['yer_adaylari'])
        .whereType<Map>()
        .map((y) => _nesne(y))
        .where(
          (y) =>
              y['yer_id'] != null &&
              y['ad'] != null &&
              y['ad'].toString().trim().isNotEmpty,
        )
        .toList();
  }

  bool _secimGerekiyor(Map<String, dynamic> konum, String tercih, int? yerId) {
    if (yerId == null &&
        konum['cozum_turu'] == 'yer_secimi_gerekli' &&
        _yerAdaylari(konum).isNotEmpty) {
      return true;
    }

    if (tercih != 'otomatik' ||
        konum['cozum_turu'] == 'geocoding' ||
        konum['cozum_turu'] == 'durak_eslesmesi') {
      return false;
    }

    return _secimDuraklari(konum).isNotEmpty;
  }

  List<Map<String, dynamic>> _ayniAdliDurakGruplari(
    List<Map<String, dynamic>> duraklar,
  ) {
    String adAnahtari(String ad) {
      var temiz = ad.replaceAll('İ', 'i').replaceAll('I', 'i').toLowerCase();

      const donusumler = {
        'ı': 'i',
        'ş': 's',
        'ğ': 'g',
        'ü': 'u',
        'ö': 'o',
        'ç': 'c',
      };

      for (final donusum in donusumler.entries) {
        temiz = temiz.replaceAll(donusum.key, donusum.value);
      }

      // Sayılar korunur; farklı numaralı duraklar birleştirilmez.
      return temiz
          .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
          .trim()
          .replaceAll(RegExp(r'\s+'), ' ');
    }

    final gruplar = <String, Map<String, dynamic>>{};

    for (final durak in duraklar) {
      final kod = durak['durak_kodu']?.toString() ?? '';
      final ad = _durakAdi(durak);
      final anahtar = adAnahtari(ad);

      if (!RegExp(r'^[0-9]{5}$').hasMatch(kod) || anahtar.isEmpty) {
        continue;
      }

      final grup = gruplar.putIfAbsent(
        anahtar,
        () => {'ad': ad, 'durak_kodlari': <String>[]},
      );

      final kodlar = grup['durak_kodlari'] as List<String>;

      if (!kodlar.contains(kod)) {
        kodlar.add(kod);
      }
    }

    return gruplar.values.where((grup) {
      final kodlar = grup['durak_kodlari'] as List<String>;
      return kodlar.length >= 2 && kodlar.length <= 50;
    }).toList();
  }

  Future<String?> _konumSec(String baslik, Map<String, dynamic> konum) {
    final ad = konum['anlasilan_yer']?.toString() ?? 'Bu yer';

    final koordinat = _nesne(konum['adres_koordinati']);
    final lat = koordinat['enlem'];
    final lon = koordinat['boylam'];

    final adresVar =
        lat is num &&
        lon is num &&
        lat.isFinite &&
        lon.isFinite &&
        lat >= -90 &&
        lat <= 90 &&
        lon >= -180 &&
        lon <= 180;

    final bulunanAdres = koordinat['bulunan_adres']?.toString();
    final secimDuraklari = _secimDuraklari(konum);
    final yerAdaylari = _yerAdaylari(konum);

    if (yerAdaylari.isNotEmpty && secimDuraklari.isEmpty) {
      final tekAday = yerAdaylari.length == 1;

      return showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: Text(
            tekAday
                ? 'Bunu mu demek istedin?'
                : '$baslik için hangi yeri kastettin?',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Yazdığın: $ad'),
                const SizedBox(height: 12),
                Text(
                  tekAday
                      ? yerAdaylari.first['ad'].toString()
                      : 'Gitmek istediğin yeri seç.',
                ),
                if (tekAday &&
                    (yerAdaylari.first['adres']?.toString() ?? '')
                        .isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(yerAdaylari.first['adres'].toString()),
                ],
                const SizedBox(height: 12),
                const Text(
                  'Onayından sonra seçilen yer için '
                  'rota hesaplanacak.',
                ),
                if (!tekAday) ...[
                  const SizedBox(height: 16),
                  for (final yer in yerAdaylari)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(
                          dialogContext,
                          'yer|${yer['yer_id']}',
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(yer['ad'].toString()),
                            if ((yer['adres']?.toString() ?? '').isNotEmpty)
                              Text(yer['adres'].toString()),
                          ],
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Vazgeç'),
            ),
            if (tekAday)
              FilledButton(
                onPressed: () => Navigator.pop(
                  dialogContext,
                  'yer|${yerAdaylari.first['yer_id']}',
                ),
                child: const Text('Evet, bunu kullan'),
              ),
          ],
        ),
      );
    }

    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: Text('$baslik için konum seç'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Aranan yer: $ad'),
              const SizedBox(height: 12),
              Text(
                yerAdaylari.isNotEmpty
                    ? 'Yer ve durak seçeneklerinden gitmek istediğini seç.'
                    : adresVar
                    ? 'Bulunan duraklardan birini veya '
                          'yerin adresini seçebilirsin.'
                    : 'Bu ad için adres konumu bulunamadı. '
                          'Aşağıdaki duraklardan biri gitmek '
                          'istediğin yerse onu seçebilirsin.',
              ),
              if (yerAdaylari.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text('Eşleşen yerler:'),
                const SizedBox(height: 8),
                for (final yer in yerAdaylari)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: FilledButton(
                      onPressed: () {
                        Navigator.pop(dialogContext, 'yer|${yer['yer_id']}');
                      },
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(yer['ad'].toString()),
                          if ((yer['adres']?.toString() ?? '').isNotEmpty)
                            Text(yer['adres'].toString()),
                        ],
                      ),
                    ),
                  ),
              ],
              if (secimDuraklari.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text('Bulunan otobüs durakları:'),
                const SizedBox(height: 8),
                for (final grup in _ayniAdliDurakGruplari(secimDuraklari))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: FilledButton(
                      onPressed: () {
                        Navigator.pop(
                          dialogContext,
                          'grup|${jsonEncode(grup)}',
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(grup['ad'].toString()),
                            const SizedBox(height: 4),
                            const Text('Bu duraklarla rota ara'),
                            const Text(
                              'Aynı adlı duraklar birlikte değerlendirilir. '
                              'Kullanılacak durak rota sonucunda gösterilir.',
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                const Text(
                  'Belirli bir durağı kullanmak istersen aşağıdan seç:',
                ),
                const SizedBox(height: 8),
                for (final durak in secimDuraklari)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.pop(
                          dialogContext,
                          "durak|${durak['durak_kodu']}",
                        );
                      },
                      child: Text(
                        '${_durakAdi(durak)} · ${durak['durak_kodu']}',
                      ),
                    ),
                  ),
              ],
              if (yerAdaylari.isEmpty) ...[
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: adresVar
                      ? () {
                          Navigator.pop(dialogContext, 'adres');
                        }
                      : null,
                  child: Text(
                    adresVar
                        ? 'Yerin kendisi / adresi'
                        : 'Adres konumu bulunamadı',
                  ),
                ),
                if (adresVar &&
                    bulunanAdres != null &&
                    bulunanAdres.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text('Haritada bulunan yer:\n$bulunanAdres'),
                ],
                if (!adresVar) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'Hiçbiri doğru değilse vazgeçip '
                    'yer adını daha ayrıntılı yaz.',
                  ),
                ],
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
            },
            child: const Text('Vazgeç'),
          ),
        ],
      ),
    );
  }

  Future<Position> _cihazdanKonumAl() async {
    if (!kIsWeb) {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw Exception('Cihazın konum hizmeti kapalı. Açıp tekrar dene.');
      }

      var izin = await Geolocator.checkPermission();

      if (izin == LocationPermission.denied) {
        izin = await Geolocator.requestPermission();
      }

      if (izin == LocationPermission.denied ||
          izin == LocationPermission.deniedForever) {
        throw Exception(
          'Konum izni verilmedi. İzin verebilir veya başlangıcı elle yazabilirsin.',
        );
      }
    }

    return Geolocator.getCurrentPosition(
      locationSettings: kIsWeb
          ? WebSettings(
              accuracy: LocationAccuracy.high,
              maximumAge: Duration.zero,
              timeLimit: const Duration(seconds: 20),
            )
          : const LocationSettings(
              accuracy: LocationAccuracy.high,
              timeLimit: Duration(seconds: 20),
            ),
    );
  }

  Future<void> _konumumuAl() async {
    if (_yukleniyor || _konumAliniyor) return;

    FocusScope.of(context).unfocus();

    setState(() {
      if (_cihazKonumu != null) _baslangic.clear();

      _cihazKonumu = null;
      _baslangicKoordinati = null;
      _basSecim = null;
      _konumDogrulugu = null;
      _konumAlinmaZamani = null;
      _konumAliniyor = true;
      _mesaj = null;
      _sonuc = null;
    });

    try {
      final saglayici = widget.konumSaglayici ?? _cihazdanKonumAl;
      final konum = await saglayici().timeout(const Duration(seconds: 25));

      if (!mounted) return;

      konumOlcumunuDogrula(konum, DateTime.now());

      final lat = konum.latitude;
      final lon = konum.longitude;
      final dogruluk = bildirilenKonumDogrulugu(konum, web: kIsWeb);

      if (dogruluk == null || dogruluk > 400) {
        final kabul = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Konumunu kontrol et'),
            content: Text(
              dogruluk == null
                  ? 'Cihaz doğruluk bildirmedi. Yakındaki duraklar gerçek '
                        'konumuna uygun olmayabilir. Bu konumu kullanmak ister misin?'
                  : 'Cihaz yaklaşık ±${dogruluk.ceil()} m doğruluk bildirdi. '
                        'Arama çevresi 400 m olduğu için uygun biniş durağı '
                        'bulunamayabilir. Bu konumu kullanmak ister misin?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Vazgeç'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Bu konumu kullan'),
              ),
            ],
          ),
        );

        if (!mounted || kabul != true) return;

        konumOlcumunuDogrula(konum, DateTime.now());
      }

      setState(() {
        _cihazKonumu = {'enlem': lat, 'boylam': lon};
        _konumDogrulugu = dogruluk;
        _konumAlinmaZamani = konum.timestamp.toLocal();
        _baslangic.text = 'Konumum';
      });
    } on TimeoutException {
      _hataGoster(
        'Konum zamanında alınamadı. Yeniden dene veya başlangıcı elle yaz.',
      );
    } on PermissionDeniedException {
      _hataGoster(
        'Konum izni verilmedi. Tarayıcı veya cihaz izinlerini kontrol et; başlangıcı elle de yazabilirsin.',
      );
    } on LocationServiceDisabledException {
      _hataGoster('Cihazın konum hizmeti kapalı. Açıp tekrar dene.');
    } catch (hata) {
      _hataGoster(hata.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) {
        setState(() => _konumAliniyor = false);
      }
    }
  }

  void _konumuBirak({bool metniTemizle = true}) {
    if (_yukleniyor || _konumAliniyor) return;

    setState(() {
      _cihazKonumu = null;
      _konumDogrulugu = null;
      _konumAlinmaZamani = null;

      if (metniTemizle) {
        _baslangic.clear();
        _basSecim = null;
      }

      _sonuc = null;
      _mesaj = null;
    });
  }

  Widget _konumKontrolleri() {
    final nokta = _cihazKonumu;
    final dogruluk = _konumDogrulugu;
    final zaman = _konumAlinmaZamani;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: _yukleniyor || _konumAliniyor ? null : _konumumuAl,
          icon: const Icon(Icons.my_location),
          label: Text(
            _konumAliniyor
                ? 'Konum alınıyor…'
                : nokta == null
                ? 'Konumumu kullan'
                : 'Konumumu yenile',
          ),
        ),
        if (nokta != null) ...[
          const SizedBox(height: 6),
          Text(
            'Konum: ${nokta['enlem']!.toStringAsFixed(6)}, '
            '${nokta['boylam']!.toStringAsFixed(6)}',
          ),
          Text(
            dogruluk == null
                ? 'Konum doğruluğu bildirilmedi.'
                : 'Bildirilen konum doğruluğu: yaklaşık ±${dogruluk.ceil()} m.',
          ),
          if (zaman != null)
            Text(
              'Ölçüm saati: ${zaman.hour.toString().padLeft(2, '0')}:'
              '${zaman.minute.toString().padLeft(2, '0')}. '
              'Hareket ettiysen konumunu yenile.',
            ),
          if (dogruluk == null || dogruluk > 400)
            const Text(
              'Konum belirsizliği yüksek olabilir. 400 m arama çevresi '
              'gerçek konumunu kapsamıyor olabilir; konumu yenileyebilir '
              'veya başlangıcı elle yazabilirsin.',
            ),
          TextButton(
            onPressed: _yukleniyor || _konumAliniyor
                ? null
                : () => _konumuBirak(),
            child: const Text('Konumu kaldır, başlangıcı elle yaz'),
          ),
        ],
      ],
    );
  }


Future<void> _haritadanBaslangicSec() async {
    if (_yukleniyor || _konumAliniyor) return;

    FocusScope.of(context).unfocus();

    final merkez = _cihazKonumu != null
        ? LatLng(_cihazKonumu!['enlem']!, _cihazKonumu!['boylam']!)
        : _baslangicKoordinati != null
        ? LatLng(
            _baslangicKoordinati!['enlem']!,
            _baslangicKoordinati!['boylam']!,
          )
        : null;

    final secilen = await Navigator.of(context).push<LatLng>(
      MaterialPageRoute<LatLng>(
        builder: (_) => HaritadanKonumSecEkrani(
          baslangicMerkezi: merkez,
          baslik: 'Haritadan başlangıç seç',
        ),
      ),
    );

    if (!mounted || secilen == null) return;

    setState(() {
      _cihazKonumu = null;
      _konumDogrulugu = null;
      _konumAlinmaZamani = null;
      _basSecim = null;
      _baslangicKoordinati = {
        'enlem': secilen.latitude,
        'boylam': secilen.longitude,
      };
      _baslangic.text = 'Haritadan seçilen başlangıç';
      _sonuc = null;
      _mesaj = null;
    });
  }

Future<void> _haritadanHedefSec() async {
    if (_yukleniyor || _konumAliniyor) return;

    FocusScope.of(context).unfocus();

    final merkez = _cihazKonumu == null
        ? null
        : LatLng(_cihazKonumu!['enlem']!, _cihazKonumu!['boylam']!);

    final secilen = await Navigator.of(context).push<LatLng>(
      MaterialPageRoute<LatLng>(
        builder: (_) => HaritadanKonumSecEkrani(baslangicMerkezi: merkez),
      ),
    );

    if (!mounted || secilen == null) return;

    setState(() {
      _hedefKoordinati = {
        'enlem': secilen.latitude,
        'boylam': secilen.longitude,
      };
      _hedefSecim = null;
      _hedef.text = 'Haritadan seçilen hedef';
      _sonuc = null;
      _mesaj = null;
    });
  }

  @override
  void dispose() {
    _istemci?.close();
    _baslangic.dispose();
    _hedef.dispose();
    super.dispose();
  }

  void _yerDegistir() {
    if (_yukleniyor || _konumAliniyor) return;

    FocusScope.of(context).unfocus();

    final eskiBasMetin = _baslangic.text;
    final eskiHedefMetin = _hedef.text;
    final eskiBasSecim = _basSecim;
    final eskiHedefSecim = _hedefSecim;
    final eskiBasKoord = _cihazKonumu != null
        ? Map<String, double>.from(_cihazKonumu!)
        : _baslangicKoordinati;
    final eskiHedefKoord = _hedefKoordinati;

    setState(() {
      _cihazKonumu = null;
      _konumDogrulugu = null;
      _konumAlinmaZamani = null;

      _baslangic.text = eskiHedefMetin;
      _hedef.text = eskiBasMetin.trim().isEmpty && eskiBasKoord != null
          ? 'Mevcut konumum'
          : eskiBasMetin;

      _basSecim = eskiHedefSecim;
      _hedefSecim = eskiBasSecim;

      _baslangicKoordinati = eskiHedefKoord;
      _hedefKoordinati = eskiBasKoord;

      _sonuc = null;
      _mesaj = null;
    });
  }

  Future<void> _rotaAra() async {
    if (_yukleniyor || _konumAliniyor) {
      return;
    }

    final formGecerli = _form.currentState?.validate();
    final baslangicBos = _baslangic.text.trim().isEmpty;
    final hedefBos = _hedef.text.trim().isEmpty;

    if (formGecerli == false) {
      return;
    }

    if (baslangicBos || hedefBos) {
      _hataGoster(baslangicBos ? 'Başlangıç yerini yaz.' : 'Hedef yerini yaz.');
      return;
    }

    if (_cihazKonumu != null &&
        (_konumAlinmaZamani == null ||
            !konumZamaniGecerli(_konumAlinmaZamani!, DateTime.now()))) {
      _konumuBirak();
      _hataGoster(
        'Konum ölçümü eskidi. Konumumu kullan düğmesiyle yenile '
        'veya başlangıcı elle yaz.',
      );
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _yukleniyor = true;
      _mesaj = null;
      _sonuc = null;
    });

    final cihazKonumu = _cihazKonumu == null
        ? null
        : Map<String, double>.from(_cihazKonumu!);

    final konumDogrulugu = _konumDogrulugu;

    final baslangicKoordinati = _baslangicKoordinati == null
        ? null
        : Map<String, double>.from(_baslangicKoordinati!);

    final hedefKoordinati = _hedefKoordinati == null
        ? null
        : Map<String, double>.from(_hedefKoordinati!);

    var basAd = _baslangic.text.trim();
    var hedefAd = _hedef.text.trim();

    var basDurakKodu = _basSecim?['tur'] == 'durak'
        ? _basSecim!['durak_kodu']?.toString()
        : null;

    var hedefDurakKodu = _hedefSecim?['tur'] == 'durak'
        ? _hedefSecim!['durak_kodu']?.toString()
        : null;

    List<String>? basDurakKodlari = _basSecim?['tur'] == 'durak_grubu'
        ? _liste(_basSecim?['durak_kodlari'])
              .map((kod) => kod.toString())
              .toList()
        : null;

    List<String>? hedefDurakKodlari = _hedefSecim?['tur'] == 'durak_grubu'
        ? _liste(_hedefSecim?['durak_kodlari'])
              .map((kod) => kod.toString())
              .toList()
        : null;

    int? basYerId = _basSecim?['tur'] == 'yer'
        ? _basSecim!['yer_id'] as int?
        : null;

    int? hedefYerId = _hedefSecim?['tur'] == 'yer'
        ? _hedefSecim!['yer_id'] as int?
        : null;

    var basTercih = basDurakKodu != null || basDurakKodlari != null
        ? 'durak'
        : basYerId != null
        ? 'adres'
        : 'otomatik';

    var hedefTercih = hedefDurakKodu != null || hedefDurakKodlari != null
        ? 'durak'
        : hedefYerId != null
        ? 'adres'
        : 'otomatik';

    final istemci = (widget.istemciOlustur ?? http.Client.new)();
    _istemci = istemci;

    try {
      while (true) {
        if (cihazKonumu != null &&
            (_konumAlinmaZamani == null ||
                !konumZamaniGecerli(_konumAlinmaZamani!, DateTime.now()))) {
          throw Exception(
            'Konum ölçümü eskidi. Konumunu yenileyip tekrar ara.',
          );
        }

        final cevap = await istemci
            .post(
              apiUri('/rota/dogal-dil'),
              headers: {'Content-Type': 'application/json; charset=utf-8'},
              body: jsonEncode({
                'soru':
                    '$basAd konumundan '
                    '$hedefAd konumuna nasıl giderim?',
                if (cihazKonumu != null) ...{
                  'baslangic_koordinati': cihazKonumu,
                  'baslangic_dogruluk_metre': konumDogrulugu,
                },
                if (cihazKonumu == null && baslangicKoordinati != null)
                  'baslangic_koordinati': baslangicKoordinati,
                if (cihazKonumu == null && baslangicKoordinati == null)
                  'baslangic_metni': basAd,
                if (hedefKoordinati != null)
                  'hedef_koordinati': hedefKoordinati,
                if (hedefKoordinati == null) 'hedef_metni': hedefAd,
                if (basDurakKodu != null) 'baslangic_durak_kodu': basDurakKodu,
                if (hedefDurakKodu != null) 'hedef_durak_kodu': hedefDurakKodu,
                if (basDurakKodlari != null)
                  'baslangic_durak_kodlari': basDurakKodlari,
                if (hedefDurakKodlari != null)
                  'hedef_durak_kodlari': hedefDurakKodlari,
                'baslangic_turu': basTercih,
                'hedef_turu': hedefTercih,
                'baslangic_yer_id': basYerId,
                'hedef_yer_id': hedefYerId,
                'yaricap_metre': 400,
                'aday_limiti': 10,
                'sonuc_limiti': 15,
              }),
            )
            .timeout(const Duration(seconds: 45));

        if (cevap.statusCode == 429) {
          throw Exception(
            'Adres çözümleme servisinin kullanım sınırına '
            'ulaşıldı. Daha sonra tekrar dene.',
          );
        }

        if (cevap.statusCode == 503) {
          throw Exception('Servis şu an kullanılamıyor. Tekrar dene.');
        }

        if (cevap.statusCode != 200) {
          throw Exception(
            'İstek tamamlanamadı '
            '(HTTP ${cevap.statusCode}).',
          );
        }

        final veri = jsonDecode(utf8.decode(cevap.bodyBytes));

        if (veri is! Map<String, dynamic>) {
          throw const FormatException();
        }

        if (!mounted) return;

        final basKonum = _nesne(veri['baslangic']);
        final hedefKonum = _nesne(veri['hedef']);
        var yenidenAra = false;

        if (_secimGerekiyor(basKonum, basTercih, basYerId)) {
          final secim = await _konumSec('Başlangıç', basKonum);

          if (!mounted) return;

          if (secim == null) {
            setState(() {
              _mesaj = 'Arama iptal edildi.';
            });
            return;
          }

          if (secim.startsWith('grup|')) {
            final grup = _nesne(jsonDecode(secim.substring(5)));

            basDurakKodlari = _liste(grup['durak_kodlari'])
                .map((kod) => kod.toString())
                .toList();

            basDurakKodu = null;
            basYerId = null;
            basTercih = 'durak';
            basAd = grup['ad'].toString();
          } else if (secim.startsWith('yer|')) {
            basYerId = int.tryParse(secim.substring(4));
            basDurakKodu = null;
            basDurakKodlari = null;
            basTercih = 'adres';
          } else if (secim.startsWith('durak|')) {
            basYerId = null;
            basDurakKodlari = null;
            basTercih = 'durak';
            basDurakKodu = secim.substring(6);
            basAd = '$basDurakKodu kodlu durak';
          } else {
            basYerId = null;
            basDurakKodu = null;
            basDurakKodlari = null;
            basTercih = 'adres';
            basAd = basKonum['anlasilan_yer']?.toString() ?? basAd;
          }

          yenidenAra = true;
        }

        if (_secimGerekiyor(hedefKonum, hedefTercih, hedefYerId)) {
          final secim = await _konumSec('Hedef', hedefKonum);

          if (!mounted) return;

          if (secim == null) {
            setState(() {
              _mesaj = 'Arama iptal edildi.';
            });
            return;
          }

          if (secim.startsWith('grup|')) {
            final grup = _nesne(jsonDecode(secim.substring(5)));

            hedefDurakKodlari = _liste(grup['durak_kodlari'])
                .map((kod) => kod.toString())
                .toList();

            hedefDurakKodu = null;
            hedefYerId = null;
            hedefTercih = 'durak';
            hedefAd = grup['ad'].toString();
          } else if (secim.startsWith('yer|')) {
            hedefYerId = int.tryParse(secim.substring(4));
            hedefDurakKodu = null;
            hedefDurakKodlari = null;
            hedefTercih = 'adres';
          } else if (secim.startsWith('durak|')) {
            hedefYerId = null;
            hedefDurakKodlari = null;
            hedefTercih = 'durak';
            hedefDurakKodu = secim.substring(6);
            hedefAd = '$hedefDurakKodu kodlu durak';
          } else {
            hedefYerId = null;
            hedefDurakKodu = null;
            hedefDurakKodlari = null;
            hedefTercih = 'adres';
            hedefAd = hedefKonum['anlasilan_yer']?.toString() ?? hedefAd;
          }

          yenidenAra = true;
        }

        if (yenidenAra) {
          setState(() {
            _basSecim = basDurakKodlari != null
                ? {
                    'tur': 'durak_grubu',
                    'durak_kodlari': List<String>.from(
                      basDurakKodlari ?? const <String>[],
                    ),
                    'ad': basAd,
                  }
                : basDurakKodu != null
                ? {'tur': 'durak', 'durak_kodu': basDurakKodu, 'ad': basAd}
                : basYerId != null
                ? {'tur': 'yer', 'yer_id': basYerId, 'ad': basAd}
                : null;

            _hedefSecim = hedefDurakKodlari != null
                ? {
                    'tur': 'durak_grubu',
                    'durak_kodlari': List<String>.from(
                      hedefDurakKodlari ?? const <String>[],
                    ),
                    'ad': hedefAd,
                  }
                : hedefDurakKodu != null
                ? {'tur': 'durak', 'durak_kodu': hedefDurakKodu, 'ad': hedefAd}
                : hedefYerId != null
                ? {'tur': 'yer', 'yer_id': hedefYerId, 'ad': hedefAd}
                : null;
          });

          continue;
        }

        final hatalar = _liste(veri['hatalar']).join('\n');

        setState(() {
          _sonuc = veri;

          _mesaj = cihazKonumu != null && veri['baslangic_aday_sayisi'] == 0
              ? 'Alınan konumun 400 m çevresinde kayıtlı durak bulunamadı. '
                    'Konumunu kontrol et veya Malatya’da bir başlangıç yeri yaz.'
              : hatalar.isNotEmpty
              ? hatalar
              : veri['mesaj']?.toString() ?? 'Arama tamamlandı.';
        });

        break;
      }
    } on TimeoutException {
      _hataGoster('Yanıt zaman aşımına uğradı. Tekrar dene.');
    } on http.ClientException {
      _hataGoster(
        'Sunucuya bağlanılamadı. '
        'FastAPI’nin açık olduğunu kontrol et.',
      );
    } on FormatException {
      _hataGoster('Sunucudan beklenen biçimde yanıt alınamadı.');
    } catch (hata) {
      _hataGoster(hata.toString().replaceFirst('Exception: ', ''));
    } finally {
      istemci.close();

      if (identical(_istemci, istemci)) {
        _istemci = null;
      }

      if (mounted) {
        setState(() {
          _yukleniyor = false;
        });
      }
    }
  }

  void _hataGoster(String mesaj) {
    if (!mounted) return;

    setState(() {
      _mesaj = mesaj;
    });
  }

  Widget _anlasilanKonum(String alan, String baslik) {
    final konum = _nesne(_sonuc?[alan]);
    final adres = _nesne(konum['adres_koordinati']);
    final cozum = konum['cozum_turu'];

    final satirlar = <String>[
      '$baslik: '
          '${konum['anlasilan_yer'] ?? 'Belirlenemedi'}',
    ];

    if (cozum == 'geocoding') {
      satirlar.add(
        adres['kaynak'] == 'cihaz_konumu'
            ? 'Cihazdan alınan başlangıç konumu kullanılıyor.'
            : 'Yer/adres konumu kullanılıyor.',
      );

      final bulunan = adres['bulunan_adres']?.toString();

      if (bulunan != null && bulunan.isNotEmpty) {
        satirlar.add(bulunan);
      }

      final kapsam = konum['arama_kapsami']?.toString();

      if (kapsam != null && kapsam.isNotEmpty) {
        satirlar.add(kapsam);
      }
    } else if (cozum == 'durak_eslesmesi') {
      satirlar.add(
        konum['durak_grubu_secildi'] == true
            ? 'Seçtiğin aynı adlı duraklar birlikte değerlendiriliyor. '
                  'Kullanılacak durak rota kartında gösterilir.'
            : 'Durak eşleşmesi kullanılıyor.',
      );
    } else {
      satirlar.add('Konum çözümlenemedi.');
    }

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(satirlar.join('\n')),
    );
  }

  Widget _erisimMesafesi(Map<String, dynamic> durak, String aciklama) {
    if (durak['alan_icinde'] == true) {
      return const Padding(
        padding: EdgeInsets.only(top: 6),
        child: Text(
          'Durak, seçilen yerin harita alanı içinde. '
          'Belirli binaya yürüyüş mesafesi hesaplanmadı.',
        ),
      );
    }

    final mesafe = durak['mesafe_metre'];

    if (mesafe is! num || !mesafe.isFinite || mesafe < 0) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        '$aciklama yaklaşık ${mesafe.round()} m '
        '(kuş uçuşu; yürüyüş mesafesi değildir).',
      ),
    );
  }

  Widget _binisSecenekleri(Map<String, dynamic> secenek) {
    final adaylar = _liste(secenek['uygun_binis_duraklari'])
        .whereType<Map>()
        .map((d) => _nesne(d))
        .where((d) => (d['durak_kodu']?.toString() ?? '').isNotEmpty)
        .toList();

    if (adaylar.length < 2) {
      return const SizedBox.shrink();
    }

    final secili = _nesne(secenek['binis_duragi']);
    final aktarmali = secenek['birinci_hat'] is Map;

    final seciliSira = aktarmali
        ? _nesne(secenek['birinci_hat'])['binis_sirasi']
        : secenek['binis_sirasi'];

    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: const Text('Binebileceğin diğer duraklar'),
      subtitle: Text(
        aktarmali
            ? 'Karttaki aktarma noktasına ulaşabilen duraklar.'
            : 'Karttaki iniş durağına ulaşabilen duraklar.',
      ),
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: Text(
            'Başlangıç alanına uyan duraklar listelenir. '
            'Bir durak seçersen rota yeniden hesaplanır.',
          ),
        ),
        for (final d in adaylar)
          ListTile(
            leading: const Icon(Icons.location_on_outlined),
            title: Text(_durakAdi(d)),
            subtitle:
                d['durak_kodu'].toString() ==
                        secili['durak_kodu']?.toString() &&
                    d['binis_sirasi'] == seciliSira
                ? const Text('Kartta gösterilen biniş durağı')
                : null,
            trailing: const Icon(Icons.chevron_right),
            onTap: _yukleniyor || _konumAliniyor
                ? null
                : () => _durakSec(true, d),
          ),
      ],
    );
  }

  Widget _rotaKarti(Map<String, dynamic> secenek) {
    final aktarmali = _sonuc?['sonuc_turu'] == 'tek_aktarma';
    final birinci = _nesne(secenek['birinci_hat']);
    final ikinci = _nesne(secenek['ikinci_hat']);
    final aktarma = _nesne(secenek['aktarma']);
    final binis = _nesne(secenek['binis_duragi']);
    final inis = _nesne(secenek['inis_duragi']);
    final mesafe = aktarma['yaklasik_mesafe_metre'];

    final uygunInisler = _liste(secenek['uygun_inis_duraklari'])
        .whereType<Map>()
        .map((d) => _nesne(d))
        .toList();

    final baslik = aktarmali
        ? '${birinci['hat_kodu']} → ${ikinci['hat_kodu']}'
        : secenek['hat_kodu']?.toString() ?? 'Hat';

    String durakEtiketi(dynamic deger) {
      final durak = _nesne(deger);
      final kod = durak['durak_kodu']?.toString();
      final ad = _durakAdi(durak);

      if (kod == null || kod.isEmpty) {
        return ad;
      }

      if (ad == 'DK$kod' || ad == 'Durak bilgisi yok') {
        return 'Adı kayıtlı olmayan durak · $kod';
      }

      return '$ad · $kod';
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(baslik, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(aktarmali ? 'Tek aktarmalı yolculuk' : 'Aktarmasız yolculuk'),
            const SizedBox(height: 8),
            const Text(
              'Bu seçenek aşağıdaki biniş ve iniş duraklarını kullanır. '
              'Hat, yazdığın yerin önünden geçmeyebilir. '
              'Duraklara erişim için yürümen gerekebilir.',
            ),
            const SizedBox(height: 16),
            Text('1. Biniş durağına git: ${durakEtiketi(binis)}'),
            _erisimMesafesi(binis, 'Başlangıcın harita noktasından bu durağa'),
            const SizedBox(height: 12),
            Text(
              aktarmali
                  ? '2. ${birinci['hat_kodu']} hattına bin '
                        '— ${_yon(birinci['yon'])}'
                  : '2. $baslik hattına bin '
                        '— ${_yon(secenek['yon'])}',
            ),
            if (aktarmali) ...[
              const SizedBox(height: 12),
              Text(
                '3. Aktarma için in: '
                '${durakEtiketi(aktarma['inilecek_durak'])}',
              ),
              const SizedBox(height: 12),
              Text(
                '4. İkinci biniş durağına git: '
                '${durakEtiketi(aktarma['binilecek_durak'])}',
              ),
              if (mesafe is num && mesafe.isFinite && mesafe >= 0)
                Text(
                  'Duraklar arası yaklaşık ${mesafe.round()} m '
                  '(kuş uçuşu; yürüyüş yolu doğrulanmadı).',
                ),
              const SizedBox(height: 12),
              Text(
                '5. ${ikinci['hat_kodu']} hattına bin '
                '— ${_yon(ikinci['yon'])}',
              ),
            ],
            const SizedBox(height: 12),
            Text(
              '${aktarmali ? 6 : 3}. İniş durağında in: '
              '${durakEtiketi(inis)}',
            ),
            const SizedBox(height: 12),
            Text('${aktarmali ? 7 : 4}. İniş durağından hedefe devam et.'),
            _erisimMesafesi(inis, 'Bu duraktan hedefin harita noktasına'),
            const SizedBox(height: 12),
            const Text(
              'Gösterilen mesafeler yürüyüş rotası değildir. '
              'Yaya geçitleri, girişler ve yol engelleri hesaplanmadı.',
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.map_outlined),
              label: const Text('Haritada göster'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => RotaHaritasi(
                    secenek: secenek,
                    baslangic: _nesne(_sonuc?['baslangic']),
                    hedef: _nesne(_sonuc?['hedef']),
                  ),
                ),
              ),
            ),
            _binisSecenekleri(secenek),
            if (uygunInisler.length > 1)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('Bu hatla ulaşılabilen hedef durakları'),
                children: [
                  for (final d in uygunInisler)
                    ListTile(
                      leading: const Icon(Icons.location_on_outlined),
                      title: Text(durakEtiketi(d)),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (d['durak_kodu']?.toString() ==
                              inis['durak_kodu']?.toString())
                            const Text('Kartta gösterilen iniş durağı'),
                          _erisimMesafesi(
                            d,
                            'Bu duraktan hedefin harita noktasına',
                          ),
                        ],
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _yukleniyor || _konumAliniyor
                          ? null
                          : () => _durakSec(false, d),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final liste = _liste(_sonuc?['secenekler']);

    final anaSecenekler = liste
        .where(
          (s) =>
              _nesne(_nesne(s)['binis_duragi'])['baska_binis_duragi'] != true,
        )
        .toList();

    final digerBinisler = liste
        .where(
          (s) =>
              _nesne(_nesne(s)['binis_duragi'])['baska_binis_duragi'] == true,
        )
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Akıllı Ulaşım Asistanı')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  'Nereye gitmek istiyorsun?',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Yer veya durak adını yaz. '
                  'Tam adres bilmen gerekmiyor.',
                ),
                const SizedBox(height: 20),
                Form(
                  key: _form,
                  child: Column(
                    children: [
                      KonumAramaAlani(
                        key: const ValueKey('baslangic-arama'),
                        controller: _baslangic,
                        baslik: 'Başlangıç',
                        ipucu: 'Yer veya durak ara',
                        ikon: Icons.trip_origin,
                        secili: _basSecim,
                        istemciOlustur: widget.istemciOlustur,
                        enabled: !_yukleniyor && !_konumAliniyor,
                        onChanged: (_) {
                          _baslangicKoordinati = null;
                          if (_cihazKonumu != null) {
                            _konumuBirak(metniTemizle: false);
                          }

                          setState(() {
                            _basSecim = null;
                            _sonuc = null;
                            _mesaj = null;
                          });
                        },
                        onSec: (aday) => _oneriSec(true, aday),
                        validator: (v) => v == null || v.trim().isEmpty
                            ? 'Başlangıç yerini yaz.'
                            : null,
                      ),
                      const SizedBox(height: 8),
                      _konumKontrolleri(),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _yukleniyor || _konumAliniyor
                              ? null
                              : _haritadanBaslangicSec,
                          icon: const Icon(Icons.map_outlined),
                          label: Text(
                            _baslangicKoordinati == null
                                ? 'Haritadan başlangıç seç'
                                : 'Haritadan seçilen başlangıcı değiştir',
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.center,
                        child: TextButton.icon(
                          onPressed: _yukleniyor || _konumAliniyor
                              ? null
                              : _yerDegistir,
                          icon: const Icon(Icons.swap_vert),
                          label: const Text('Başlangıç ve hedefi değiştir'),
                        ),
                      ),
                      const SizedBox(height: 16),
                      KonumAramaAlani(
                        key: const ValueKey('hedef-arama'),
                        controller: _hedef,
                        baslik: 'Hedef',
                        ipucu: 'Örnek: yurt, hastane, durak',
                        ikon: Icons.place_outlined,
                        secili: _hedefSecim,
                        istemciOlustur: widget.istemciOlustur,
                        enabled: !_yukleniyor && !_konumAliniyor,
                        onChanged: (_) => setState(() {
                          _hedefKoordinati = null;
                          _hedefSecim = null;
                          _sonuc = null;
                          _mesaj = null;
                        }),
                        onSec: (aday) => _oneriSec(false, aday),
                        textInputAction: TextInputAction.search,
                        onFieldSubmitted: (_) => _rotaAra(),
                        validator: (v) => v == null || v.trim().isEmpty
                            ? 'Hedef yerini yaz.'
                            : null,
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _yukleniyor || _konumAliniyor
                              ? null
                              : _haritadanHedefSec,
                          icon: const Icon(Icons.map_outlined),
                          label: Text(
                            _hedefKoordinati == null
                                ? 'Haritadan hedef seç'
                                : 'Haritadan seçilen hedefi değiştir',
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _yukleniyor || _konumAliniyor
                              ? null
                              
                              : _rotaAra,
                          icon: const Icon(Icons.route),
                          label: Text(_yukleniyor ? 'Aranıyor…' : 'Rota bul'),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_yukleniyor) ...[
                  const SizedBox(height: 16),
                  const LinearProgressIndicator(),
                ],
                if (_mesaj != null) ...[
                  const SizedBox(height: 20),
                  Text(_mesaj!),
                ],
                if (_sonuc != null) ...[
                  _anlasilanKonum('baslangic', 'Anlaşılan başlangıç'),
                  _anlasilanKonum('hedef', 'Anlaşılan hedef'),
                ],
                const SizedBox(height: 12),
                ...anaSecenekler.map((s) => _rotaKarti(_nesne(s))),
                if (anaSecenekler.isEmpty && digerBinisler.isNotEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'Yer adıyla eşleşen biniş duraklarından seçenek '
                      'bulunamadı. Diğer biniş duraklarını aşağıdan '
                      'inceleyebilirsin.',
                    ),
                  ),
                if (digerBinisler.isNotEmpty)
                  ExpansionTile(
                    title: const Text('Başka duraktan binilen seçenekler'),
                    subtitle: const Text(
                      'Başlangıç yeriyle aynı adı taşımayan bir durağa '
                      'gitmeyi gerektirir. Yürüyüş yolu doğrulanmadı.',
                    ),
                    children: [
                      ...digerBinisler.map((s) => _rotaKarti(_nesne(s))),
                    ],
                  ),
                if (liste.isNotEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: Text(
                      'Harita alanı veya noktası, özellikle '
                      'geniş yerlerde gitmek istediğin binayı '
                      'kesin olarak belirtmez. Belirli bir bina '
                      'veya fakülte için adını açıkça yaz.\n\n'
                      'Sefer saatlerinin aktarmaya uygunluğu '
                      'hesaplanmaz. Listelenen seçenekler '
                      'en hızlı rota garantisi vermez.',
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
