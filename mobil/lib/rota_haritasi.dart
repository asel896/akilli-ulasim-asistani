import 'dart:convert';

import 'yolculuk_takibi.dart';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api_ayarlari.dart';

class _TekDunyaMercator extends Epsg3857 {
  const _TekDunyaMercator();

  @override
  bool get replicatesWorldLongitude => false;
}

class HaritaNoktasi {
  const HaritaNoktasi(
    this.ad,
    this.nokta,
    this.renk,
    this.simge, {
    this.altYazi,
  });

  final String ad;
  final LatLng nokta;
  final Color renk;
  final IconData simge;
  final String? altYazi;
}

LatLng? haritaKoordinati(dynamic veri) {
  if (veri is! Map) {
    return null;
  }

  final lat = double.tryParse('${veri['enlem']}');
  final lon = double.tryParse('${veri['boylam']}');

  if (lat == null ||
      lon == null ||
      !lat.isFinite ||
      !lon.isFinite ||
      lat.abs() > 90 ||
      lon.abs() > 180 ||
      (lat == 0 && lon == 0)) {
    return null;
  }

  return LatLng(lat, lon);
}

Map<dynamic, dynamic> _nesne(dynamic veri) => veri is Map ? veri : {};

class RotaHaritasi extends StatefulWidget {
  const RotaHaritasi({
    super.key,
    required this.secenek,
    required this.baslangic,
    required this.hedef,
    this.genisletmeNotu,
  });

  final Map<String, dynamic> secenek;
  final Map<String, dynamic> baslangic;
  final Map<String, dynamic> hedef;
  final String? genisletmeNotu;

  @override
  State<RotaHaritasi> createState() => _RotaHaritasiState();
}

class _RotaHaritasiState extends State<RotaHaritasi> {
  final _kontrol = MapController();
  final _istemci = http.Client();
  final _noktalar = <HaritaNoktasi>[];
  final _eksikler = <String>[];
  final _cizgiler = <Polyline>[];
  final _cizgiNoktalari = <LatLng>[];
  final _cizgiNotlari = <String>[];

  LatLng? _canliKonum;
  bool _cizgiYukleniyor = true;
  bool _haritaHazir = false;
  bool _haritaHatasi = false;
  bool _hataPlanlandi = false;

  @override
  void initState() {
    super.initState();

    void ekle(
      String etiket,
      dynamic veri,
      Color renk,
      IconData simge, {
      bool zorunlu = true,
      String? altYazi,
    }) {
      final nokta = haritaKoordinati(veri);

      if (nokta == null) {
        if (zorunlu) {
          _eksikler.add(etiket);
        }
        return;
      }

      final ad = _nesne(veri)['durak_adi'] ?? _nesne(veri)['bulunan_adres'];

      _noktalar.add(
        HaritaNoktasi(
          ad == null ? etiket : '$etiket: $ad',
          nokta,
          renk,
          simge,
          altYazi: altYazi,
        ),
      );
    }

    String? metreMetni(dynamic deger, String sablon) {
      final sayi = deger is num ? deger.toDouble() : double.tryParse('$deger');
      if (sayi == null || !sayi.isFinite || sayi <= 0) {
        return null;
      }
      return sablon.replaceAll('{m}', '${sayi.round()}');
    }

    final bas = _nesne(widget.baslangic['adres_koordinati']);

    ekle(
      bas['kaynak'] == 'cihaz_konumu' ? 'Başlangıç ölçümü' : 'Başlangıç',
      bas,
      Colors.blueGrey,
      Icons.trip_origin,
      zorunlu: bas.isNotEmpty,
    );

    final binisDuragi = _nesne(widget.secenek['binis_duragi']);
    ekle(
      'Biniş',
      binisDuragi,
      Colors.green,
      Icons.directions_bus,
      altYazi: metreMetni(
        binisDuragi['mesafe_metre'],
        'Biniş durağına ~{m} m yürüme',
      ),
    );

    final aktarmalar = [];
    final hamAktarmalar = widget.secenek['aktarmalar'];
    if (hamAktarmalar is List && hamAktarmalar.isNotEmpty) {
      for (final item in hamAktarmalar) {
        final m = _nesne(item);
        if (m.isNotEmpty) {
          aktarmalar.add(m);
        }
      }
    } else {
      final tekAktarma = _nesne(widget.secenek['aktarma']);
      if (tekAktarma.isNotEmpty) {
        aktarmalar.add(tekAktarma);
      }
    }

    for (var i = 0; i < aktarmalar.length; i++) {
      final ak = aktarmalar[i];
      final no = aktarmalar.length > 1 ? '${i + 1}. ' : '';
      final renk = i == 0 ? Colors.orange : Colors.teal;

      ekle(
        '${no}Aktarma için iniş',
        ak['inilecek_durak'],
        renk,
        Icons.transfer_within_a_station,
      );

      ekle(
        '${no}Sonraki araca biniş',
        ak['binilecek_durak'],
        renk,
        Icons.directions_bus,
        altYazi: metreMetni(
          ak['yaklasik_mesafe_metre'],
          'Aktarma için ~{m} m yürüme',
        ),
      );
    }

    final inisDuragi = _nesne(widget.secenek['inis_duragi']);
    ekle(
      'İniş',
      inisDuragi,
      Colors.red,
      Icons.location_on,
      altYazi: metreMetni(
        inisDuragi['mesafe_metre'],
        'İniş durağından hedefe ~{m} m yürüme',
      ),
    );

    final hedef = _nesne(widget.hedef['adres_koordinati']);

    ekle(
      'Hedefin harita noktası',
      hedef,
      Colors.purple,
      Icons.flag,
      zorunlu: hedef.isNotEmpty,
    );

    _cizgileriYukle();
  }

  Future<void> _cizgileriYukle() async {
    final secenek = widget.secenek;
    final etaplar = secenek['birinci_hat'] is Map
        ? [
            _nesne(secenek['birinci_hat']),
            _nesne(secenek['ikinci_hat']),
            if (secenek['ucuncu_hat'] is Map) _nesne(secenek['ucuncu_hat']),
          ]
        : [secenek];

    const renkler = [Colors.indigo, Colors.deepOrange, Colors.teal];
    const renkAdlari = ['mavi', 'turuncu', 'yeşil'];

    for (var i = 0; i < etaplar.length; i++) {
      final etap = etaplar[i];
      final kod = etap['hat_kodu']?.toString() ?? '';
      final yon = etap['yon']?.toString() ?? '';

      if (kod.isEmpty || !['gidis', 'donus'].contains(yon)) {
        _cizgiNotlari.add('Etap bilgisi eksik; çizgi gösterilemedi.');
        continue;
      }

      final basSira = int.tryParse('${etap['binis_sirasi']}');
      final sonSira = int.tryParse('${etap['inis_sirasi']}');

      if (basSira == null || sonSira == null || basSira >= sonSira) {
        _cizgiNotlari.add('$kod: biniş–iniş sırası eksik; bölüm çizilmedi.');
        continue;
      }

      try {
        final uri =
            apiUri('/hatlar/${Uri.encodeComponent(kod)}/harita-guzergahi')
                .replace(
                  queryParameters: {
                    'yon': yon,
                    'binis_sirasi': '$basSira',
                    'inis_sirasi': '$sonSira',
                  },
                );

        final yanit = await _istemci
            .get(uri)
            .timeout(const Duration(seconds: 20));

        if (!mounted) {
          return;
        }

        if (yanit.statusCode != 200) {
          throw Exception('HTTP ${yanit.statusCode}');
        }

        final veri = _nesne(jsonDecode(utf8.decode(yanit.bodyBytes)));

        final bolum =
            veri['durum'] == 'bulundu' &&
            veri['kapsam'] == 'binis_inis_araligi';

        final tamHat =
            veri['durum'] == 'bolum_dogrulanamadi' &&
            veri['kapsam'] == 'hattin_tum_yonu';

        if (!bolum && !tamHat) {
          _cizgiNotlari.add('$kod / $yon: uygun güzergâh bulunamadı.');
          continue;
        }

        final hamParcalar = veri['parcalar'];
        final parcalar = <List<LatLng>>[];
        final hamListe = hamParcalar is List ? hamParcalar : [veri['noktalar']];

        for (final ham in hamListe) {
          if (ham is! List) {
            continue;
          }

          final noktalar = ham
              .map(haritaKoordinati)
              .whereType<LatLng>()
              .toList();

          if (noktalar.length >= 2) {
            parcalar.add(noktalar);
          }
        }

        if (parcalar.isEmpty) {
          _cizgiNotlari.add('$kod: çizgi koordinatları eksik.');
          continue;
        }

        debugPrint(
          'Harita: $kod/$yon, '
          '${parcalar.length} parca, '
          '${parcalar.fold<int>(0, (toplam, p) => toplam + p.length)} nokta',
        );

        final renk = tamHat ? Colors.grey : renkler[i % renkler.length];

        for (final noktalar in parcalar) {
          _cizgiNoktalari.addAll(noktalar);
          _cizgiler.add(
            Polyline(points: noktalar, color: renk, strokeWidth: 4),
          );
        }

        final eksik = veri['cizilmeyen_birlesim_mesafesi_metre'];

        if (eksik is num && eksik > 1) {
          _cizgiNotlari.add(
            '$kod: kaynak çizgisindeki yaklaşık '
            '${eksik.round()} m birleşim boşluğu çizilmedi.',
          );
        }

        _cizgiNotlari.add(
          tamHat
              ? '$kod / $yon: bölüm doğrulanamadı. '
                    'GRİ ÇİZGİ HATTIN TAMAMI. '
                    '${veri['mesaj'] ?? ''}'
              : '$kod / $yon: '
                    '${renkAdlari[i % renkAdlari.length]} yolculuk bölümü.',
        );
      } catch (hata, iz) {
        debugPrint('Harita cizgi hatasi: $hata');
        debugPrintStack(stackTrace: iz);

        if (!mounted) {
          return;
        }

        _cizgiNotlari.add(
          '$kod çizgisi yüklenemedi. '
          'Durak işaretleri kullanılabilir.',
        );
      }
    }

    if (!mounted) {
      return;
    }

    setState(() {
      _cizgiYukleniyor = false;
    });

    if (_haritaHazir) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _sigdir();
        }
      });
    }
  }

  void _sigdir() {
    if (!_haritaHazir || _noktalar.isEmpty) {
      return;
    }

    final noktalar = [
      ..._noktalar.map((n) => n.nokta),
      ..._cizgiNoktalari,
      ?_canliKonum,
    ];

    if (noktalar.every((n) => n == noktalar.first)) {
      _kontrol.move(noktalar.first, 16);
    } else {
      _kontrol.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(noktalar),
          padding: const EdgeInsets.all(48),
          maxZoom: 16,
        ),
      );
    }
  }

  void _karoHatasi() {
    if (_haritaHatasi || _hataPlanlandi || !mounted) {
      return;
    }

    _hataPlanlandi = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        setState(() {
          _haritaHatasi = true;
        });
      }
    });
  }

  void _noktayaGit(LatLng nokta) {
    if (_haritaHazir) {
      _kontrol.move(nokta, 16);
    }
  }

  void _yakinlastir(double fark) {
    if (!_haritaHazir) {
      return;
    }

    final kamera = _kontrol.camera;
    final yeniZoom = (kamera.zoom + fark).clamp(5.0, 19.0).toDouble();
    _kontrol.move(kamera.center, yeniZoom);
  }

  @override
  void dispose() {
    _istemci.close();
    _kontrol.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cihaz = _nesne(widget.baslangic['adres_koordinati']);
    final cihazNoktasi = haritaKoordinati(cihaz);

    return Scaffold(
      appBar: AppBar(title: const Text('Konum ve duraklar')),
      body: Column(
        children: [
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text(
              'Renkli çizgi: biniş–iniş bölümü. '
              'Gri çizgi: bölüm doğrulanamadığı için hattın tamamı. '
              'Durak–çizgi eşleşmesi yaklaşık hesaplanır. '
              'Yürüyüş yolu gösterilmez.',
            ),
          ),
          if (_cizgiYukleniyor) const LinearProgressIndicator(),
          if (_cizgiNotlari.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(_cizgiNotlari.join('  ')),
            ),
          if ((widget.genisletmeNotu ?? '').isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Text(
                widget.genisletmeNotu!,
                style: const TextStyle(color: Colors.indigo),
              ),
            ),
          if (_eksikler.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                'Koordinatı bulunamadığı için gösterilemeyen: '
                '${_eksikler.join(', ')}',
              ),
            ),
          if (_haritaHatasi)
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text(
                'Harita zemini yüklenemedi. '
                'İnternet bağlantını kontrol edip haritayı yeniden aç. '
                'Durak listesi aşağıda kullanılabilir.',
              ),
            ),
          Expanded(
            key: const ValueKey('rota-harita-alani'),
            child: _noktalar.isEmpty
                ? const Center(
                    child: Text(
                      'Bu rota için gösterilebilir koordinat bulunamadı.',
                    ),
                  )
                : Stack(
                    children: [
                      FlutterMap(
                        mapController: _kontrol,
                        options: MapOptions(
                          crs: const _TekDunyaMercator(),
                          initialCenter: _noktalar.first.nokta,
                          initialZoom: 13,
                          minZoom: 5,
                          maxZoom: 19,
                          onMapReady: () {
                            _haritaHazir = true;

                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (mounted) {
                                _sigdir();
                              }
                            });
                          },
                        ),
                        children: [
                          TileLayer(
                            urlTemplate:
                                'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                            userAgentPackageName: 'tr.akilliulasim.mobil',
                            maxNativeZoom: 19,
                            errorTileCallback: (tile, error, stackTrace) =>
                                _karoHatasi(),
                          ),
                          if (cihaz['kaynak'] == 'cihaz_konumu' &&
                              cihazNoktasi != null)
                            CircleLayer(
                              circles: [
                                CircleMarker(
                                  point: cihazNoktasi,
                                  radius: 400,
                                  useRadiusInMeter: true,
                                  color: const Color(0x123498DB),
                                  borderColor: Colors.blue,
                                  borderStrokeWidth: 1,
                                ),
                              ],
                            ),
                          PolylineLayer(
                            polylines: List<Polyline>.of(_cizgiler),
                          ),
                          MarkerLayer(
                            markers: [
                              if (_canliKonum != null)
                                Marker(
                                  point: _canliKonum!,
                                  width: 48,
                                  height: 48,
                                  child: const Tooltip(
                                    message: 'Son takip konumu',
                                    child: Icon(
                                      Icons.my_location,
                                      color: Colors.blue,
                                      size: 36,
                                    ),
                                  ),
                                ),
                              for (final n in _noktalar)
                                Marker(
                                  point: n.nokta,
                                  width: 48,
                                  height: 48,
                                  child: Tooltip(
                                    message: n.ad,
                                    child: IconButton(
                                      onPressed: () => showDialog<void>(
                                        context: context,
                                        builder: (dialogContext) => AlertDialog(
                                          title: Text(n.ad),
                                          content: Text(
                                            '${n.nokta.latitude.toStringAsFixed(6)}, '
                                            '${n.nokta.longitude.toStringAsFixed(6)}',
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(dialogContext),
                                              child: const Text('Kapat'),
                                            ),
                                          ],
                                        ),
                                      ),
                                      icon: Icon(
                                        n.simge,
                                        color: n.renk,
                                        size: 34,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          RichAttributionWidget(
                            attributions: [
                              TextSourceAttribution(
                                'OpenStreetMap contributors',
                                onTap: () async {
                                  await launchUrl(
                                    Uri.parse(
                                      'https://www.openstreetmap.org/copyright',
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                      Positioned(
                        right: 12,
                        bottom: 12,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            FloatingActionButton.small(
                              heroTag: 'rota-harita-arti',
                              tooltip: 'Yakınlaştır',
                              onPressed: () => _yakinlastir(1),
                              child: const Icon(Icons.add),
                            ),
                            const SizedBox(height: 8),
                            FloatingActionButton.small(
                              heroTag: 'rota-harita-eksi',
                              tooltip: 'Uzaklaştır',
                              onPressed: () => _yakinlastir(-1),
                              child: const Icon(Icons.remove),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
          if (cihaz['kaynak'] == 'cihaz_konumu' && cihazNoktasi != null)
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text(
                'Mavi çember: ilk rota aramasındaki 400 m çevre; '
                'konum doğruluğu veya canlı takip alanı değildir.',
              ),
            ),
          SizedBox(
            key: const ValueKey('rota-takip-alani'),
            height: (MediaQuery.sizeOf(context).height * 0.36)
                .clamp(160.0, 300.0)
                .toDouble(),
            child: SingleChildScrollView(
              child: Column(
                children: [
                  YolculukTakibi(
                    key: const ValueKey('harita-yolculuk-takibi'),
                    secenek: widget.secenek,
                    onKonum: (konum) {
                      if (!mounted) {
                        return;
                      }

                      setState(() {
                        _canliKonum = konum == null
                            ? null
                            : LatLng(konum.latitude, konum.longitude);
                      });
                    },
                  ),
                  if (_canliKonum != null)
                    ListTile(
                      leading: const Icon(
                        Icons.my_location,
                        color: Colors.blue,
                      ),
                      title: const Text('Son takip konumuna git'),
                      onTap: () => _noktayaGit(_canliKonum!),
                    ),
                  for (final n in _noktalar)
                    ListTile(
                      leading: Icon(n.simge, color: n.renk),
                      title: Text(n.ad),
                      subtitle: n.altYazi == null ? null : Text(n.altYazi!),
                      onTap: () => _noktayaGit(n.nokta),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: _noktalar.isEmpty
          ? null
          : FloatingActionButton(
              onPressed: _haritaHazir ? _sigdir : null,
              tooltip: 'Tüm noktaları göster',
              child: const Icon(Icons.center_focus_strong),
            ),
    );
  }
}

class HaritadanKonumSecEkrani extends StatefulWidget {
  const HaritadanKonumSecEkrani({
    super.key,
    this.baslangicMerkezi,
    this.baslik = 'Haritadan hedef seç',
  });

  final LatLng? baslangicMerkezi;
  final String baslik;

  @override
  State<HaritadanKonumSecEkrani> createState() =>
      _HaritadanKonumSecEkraniState();
}

class _HaritadanKonumSecEkraniState extends State<HaritadanKonumSecEkrani> {
  final _kontrol = MapController();
  LatLng? _secilen;

  void _yakinlastir(double fark) {
    final kamera = _kontrol.camera;
    final yeniZoom = (kamera.zoom + fark).clamp(5.0, 19.0).toDouble();
    _kontrol.move(kamera.center, yeniZoom);
  }

  @override
  void dispose() {
    _kontrol.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final merkez =
        widget.baslangicMerkezi ?? const LatLng(38.3489, 38.3095);

    return Scaffold(
      appBar: AppBar(title: Text(widget.baslik)),
      body: Column(
        children: [
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text(
              'Haritada bir noktaya dokun, sonra alttan onayla.',
            ),
          ),
          Expanded(
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _kontrol,
                  options: MapOptions(
                    crs: const _TekDunyaMercator(),
                    initialCenter: merkez,
                    initialZoom: 13.5,
                    minZoom: 5,
                    maxZoom: 19,
                    onTap: (_, nokta) {
                      setState(() {
                        _secilen = nokta;
                      });
                    },
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'tr.akilliulasim.mobil',
                      maxNativeZoom: 19,
                    ),
                    if (_secilen != null)
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: _secilen!,
                            width: 48,
                            height: 48,
                            child: const Icon(
                              Icons.flag,
                              color: Colors.purple,
                              size: 40,
                            ),
                          ),
                        ],
                      ),
                    RichAttributionWidget(
                      attributions: [
                        TextSourceAttribution(
                          'OpenStreetMap contributors',
                          onTap: () async {
                            await launchUrl(
                              Uri.parse(
                                'https://www.openstreetmap.org/copyright',
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ],
                ),
                Positioned(
                  right: 12,
                  bottom: 12,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FloatingActionButton.small(
                        heroTag: 'hedef-harita-arti',
                        tooltip: 'Yakınlaştır',
                        onPressed: () => _yakinlastir(1),
                        child: const Icon(Icons.add),
                      ),
                      const SizedBox(height: 8),
                      FloatingActionButton.small(
                        heroTag: 'hedef-harita-eksi',
                        tooltip: 'Uzaklaştır',
                        onPressed: () => _yakinlastir(-1),
                        child: const Icon(Icons.remove),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _secilen == null
                          ? 'Henüz nokta seçilmedi.'
                          : 'Seçilen: '
                              '${_secilen!.latitude.toStringAsFixed(6)}, '
                              '${_secilen!.longitude.toStringAsFixed(6)}',
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: _secilen == null
                        ? null
                        : () => Navigator.pop(context, _secilen),
                    icon: const Icon(Icons.check),
                    label: const Text('Bu konumu seç'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}