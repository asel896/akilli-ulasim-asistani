import 'package:vibration/vibration.dart';

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';

import 'konum_kontrolu.dart';
import 'yaklasma_kontrolu.dart';

class YolculukTakibi extends StatefulWidget {
  const YolculukTakibi({
    super.key,
    required this.secenek,
    this.onKonum,
    this.konumAkisi,
    this.saat,
    this.titresim,
  });
  final Map<String, dynamic> secenek;
  final ValueChanged<Position?>? onKonum;
  final Stream<Position> Function()? konumAkisi;
  final DateTime Function()? saat;
  final Future<void> Function()? titresim;

  @override
  State<YolculukTakibi> createState() => _YolculukTakibiState();
}

class _YolculukTakibiState extends State<YolculukTakibi>
    with WidgetsBindingObserver {
  StreamSubscription<Position>? _abonelik;
  Timer? _kontrol;
  YaklasmaKontrolu? _yaklasma;
  DateTime? _sonIyiKonum;
  bool _aktif = false;
  bool _baslatiliyor = false;
  bool _aktarmaBekleniyor = false;
  bool _tamamlandi = false;
  int _etap = 0;
  int _nesil = 0;
  String _bilgi = 'Yalnızca araca bindikten sonra başlat.';

  DateTime get _simdi => (widget.saat ?? DateTime.now)();
  Map _nesne(dynamic v) => v is Map ? v : {};
  bool get _aktarmali => widget.secenek['birinci_hat'] is Map;
  Map get _hedef => _aktarmali && _etap == 0
      ? _nesne(_nesne(widget.secenek['aktarma'])['inilecek_durak'])
      : _nesne(widget.secenek['inis_duragi']);
  String get _hedefAdi => '${_hedef['durak_adi'] ?? 'İniş durağı'}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  Future<void> _aboneligiKapat() async {
    _nesil++;
    _kontrol?.cancel();
    _kontrol = null;
    final eski = _abonelik;
    _abonelik = null;
    try {
      await eski?.cancel();
    } catch (_) {}
  }

  void _duraklat(String mesaj) {
    unawaited(_aboneligiKapat());
    if (!mounted) return;
    setState(() {
      _aktif = false;
      _baslatiliyor = false;
      _bilgi = mesaj;
    });
    widget.onKonum?.call(null);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final gizli =
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached;
    if ((_aktif && state != AppLifecycleState.resumed && (!kIsWeb || gizli)) ||
        (_baslatiliyor && gizli)) {
      _duraklat('Takip duraklatıldı. Ekrana dönünce yeniden başlat.');
    }
  }

  Future<Stream<Position>> _akisiHazirla() async {
    if (widget.konumAkisi != null) return widget.konumAkisi!();
    if (!kIsWeb) {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw Exception('Cihazın konum hizmetini açıp yeniden dene.');
      }
      var izin = await Geolocator.checkPermission();
      if (izin == LocationPermission.denied) {
        izin = await Geolocator.requestPermission();
      }
      if (izin == LocationPermission.denied ||
          izin == LocationPermission.deniedForever) {
        throw Exception('Konum izni verilmedi. Cihaz izinlerini kontrol et.');
      }
    }
    return Geolocator.getPositionStream(
      locationSettings: kIsWeb
          ? WebSettings(
              accuracy: LocationAccuracy.high,
              distanceFilter: 0,
              maximumAge: Duration.zero,
            )
          : const LocationSettings(
              accuracy: LocationAccuracy.high,
              distanceFilter: 0,
            ),
    );
  }

  Future<void> _baslat() async {
    debugPrint('Takip: baslat dugmesine basildi.');
    if (_aktif || _baslatiliyor) return;
    if (_tamamlandi) {
      _etap = 0;
      _tamamlandi = false;
    }
    if (_aktarmaBekleniyor) {
      _etap = 1;
      _aktarmaBekleniyor = false;
    }
    final lat = double.tryParse('${_hedef['enlem']}');
    final lon = double.tryParse('${_hedef['boylam']}');
    if (lat == null || lon == null || !gecerliTakipKoordinati(lat, lon)) {
      setState(
        () => _bilgi =
            'Bu etabın iniş durağının koordinatı yok; takip başlatılamadı.',
      );
      return;
    }
    setState(() {
      _baslatiliyor = true;
      _bilgi = 'Konum izni ve güncel ölçüm bekleniyor…';
    });
    await _aboneligiKapat();
    if (!mounted || !_baslatiliyor) return;
    final nesil = ++_nesil;
    try {
      final akis = await _akisiHazirla();
      debugPrint('Takip: konum akisi hazirlandi.');
      if (!mounted || nesil != _nesil) return;
      _yaklasma = YaklasmaKontrolu(lat, lon);
      _sonIyiKonum = _simdi;
      setState(() {
        _aktif = true;
        _baslatiliyor = false;
        _bilgi = 'Güncel konum bekleniyor. İzlenen durak: $_hedefAdi';
      });
      _abonelik = akis.listen(
        (konum) {
          if (!mounted || nesil != _nesil || !_aktif) return;
          final sonuc = _yaklasma!.degerlendir(
            enlem: konum.latitude,
            boylam: konum.longitude,
            dogruluk: bildirilenKonumDogrulugu(konum, web: kIsWeb),
            olcumZamani: konum.timestamp,
            simdi: _simdi,
          );
          setState(() => _bilgi = sonuc.mesaj);
          if (sonuc.kabul) {
            _sonIyiKonum = _simdi;
            widget.onKonum?.call(konum);
          }
          if (sonuc.uyari) _yaklasmaUyarisi();
        },
        onError: (Object hata) {
          debugPrint('Takip konum hatasi: $hata');
          if (!mounted || nesil != _nesil) return;
          final mesaj = hata is PermissionDeniedException
              ? 'Konum izni verilmedi veya kaldırıldı.'
              : hata is LocationServiceDisabledException
              ? 'Cihazın konum hizmeti kapalı.'
              : 'Konum akışı kesildi. İzin ve bağlantıyı kontrol edip yeniden başlat.';
          _duraklat(mesaj);
        },
        onDone: () {
          if (mounted && nesil == _nesil && _aktif) {
            _duraklat('Konum akışı bitti. Takibi yeniden başlatabilirsin.');
          }
        },
        cancelOnError: true,
      );
      _kontrol = Timer.periodic(const Duration(seconds: 5), (_) {
        if (!mounted || nesil != _nesil || !_aktif) return;
        if (_sonIyiKonum == null ||
            _simdi.difference(_sonIyiKonum!) > const Duration(seconds: 30)) {
          _duraklat(
            '30 saniyedir güvenilir ölçüm alınamadı. Takip durdu; yeniden başlat.',
          );
        }
      });
    } catch (hata) {
      debugPrint('Takip baslatma hatasi: $hata');
      if (mounted && nesil == _nesil) {
        _duraklat(hata.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  Future<void> _titret() async {
    try {
      if (widget.titresim != null) {
        await widget.titresim!();
      } else if (!kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS)) {
        if (await Vibration.hasVibrator()) {
          await Vibration.vibrate(duration: 700);
        } else {
          throw StateError('Titre?im motoru bulunamad?.');
        }
      }
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              _bilgi = 'Titreşim kullanılamadı; ekrandaki uyarıyı kontrol et.',
        );
      }
    }
  }

  void _ekranUyarisi(String mesaj) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(mesaj), duration: const Duration(seconds: 8)),
    );
    unawaited(_titret());
  }

  void _yaklasmaUyarisi() {
    final mesaj = _aktarmali && _etap == 0
        ? 'Aktarma durağına yaklaşıyorsun: $_hedefAdi. Durağı kontrol et.'
        : 'İniş durağına yaklaşıyorsun: $_hedefAdi. Durağı kontrol et.';
    unawaited(_aboneligiKapat());
    setState(() {
      _aktif = false;
      if (_aktarmali && _etap == 0) {
        _aktarmaBekleniyor = true;
        _bilgi = '$mesaj İkinci araca bindikten sonra ikinci etabı başlat.';
      } else {
        _tamamlandi = true;
        _bilgi = '$mesaj Bu etap için takip sona erdi.';
      }
    });
    _ekranUyarisi(mesaj);
  }

  void _bitir() {
    _duraklat('Takip bitirildi.');
    setState(() {
      _etap = 0;
      _aktarmaBekleniyor = false;
      _tamamlandi = false;
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_aboneligiKapat());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExpansionTile(
    initiallyExpanded: true,
    title: const Text('Yolculuk takibi'),
    subtitle: Text(_aktif ? 'Konum takibi açık' : 'Konum takibi kapalı'),
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Bu ekran açıkken çalışır. Ekrandan çıkınca durur. '
              'Yaklaşma bildirimi yaklaşık konuma dayanır; durağı kontrol et.',
            ),
            Text('İzlenen durak: $_hedefAdi'),
            Text(_bilgi),
            FilledButton(
              onPressed: _aktif || _baslatiliyor ? null : _baslat,
              child: Text(
                _baslatiliyor
                    ? 'Konum bekleniyor…'
                    : _aktarmaBekleniyor
                    ? 'İkinci araca bindim, takibi başlat'
                    : _aktarmali && _etap == 0
                    ? 'İlk araca bindim, takibi başlat'
                    : 'Araca bindim, takibi başlat',
              ),
            ),
            if (_aktif || _baslatiliyor || _aktarmaBekleniyor)
              TextButton(onPressed: _bitir, child: const Text('Takibi bitir')),
            TextButton(
              onPressed: () => _ekranUyarisi(
                'Deneme uyarısı. Bu, durağa yaklaşma bildirimi değildir.',
              ),
              child: const Text('Uyarıyı dene'),
            ),
            const Text(
              'Tarayıcıda ekran uyarısı gösterilir. Titreşim destekleyen '
              'telefonlarda çalışabilir; gerçek cihazda ayrıca kontrol edilmelidir.',
            ),
          ],
        ),
      ),
    ],
  );
}
