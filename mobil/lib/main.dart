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
import 'arama_gecmisi.dart';
import 'sefer_saatleri_dialog.dart';
import 'tema_ayarlari.dart';
import 'sesli_komut_dugmesi.dart';
import 'sonraki_sefer_rozeti.dart';
import 'kisayollar.dart';
import 'hat_duraklari_dialog.dart';
import 'rota_ozeti.dart';
import 'gorsel_ogeler.dart';

typedef JsonMap = Map<String, dynamic>;

void main() => runApp(const UlasimApp());

class UlasimApp extends StatefulWidget {
  const UlasimApp({super.key, this.konumSaglayici, this.istemciOlustur});

  final Future<Position> Function()? konumSaglayici;
  final http.Client Function()? istemciOlustur;

  @override
  State<UlasimApp> createState() => _UlasimAppState();
}

class _UlasimAppState extends State<UlasimApp> {
  final _temaDeposu = const TemaDeposu();
  bool _koyuMod = false;

  @override
  void initState() {
    super.initState();
    _temaYukle();
  }

  Future<void> _temaYukle() async {
    final koyu = await _temaDeposu.koyuModuGetir();
    if (!mounted) return;
    setState(() => _koyuMod = koyu);
  }

  Future<void> _temaDegistir() async {
    final yeni = !_koyuMod;
    setState(() => _koyuMod = yeni);
    await _temaDeposu.koyuModuKaydet(yeni);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Akıllı Ulaşım',
      theme: temaOlustur(koyu: _koyuMod),
      home: RotaEkrani(
        konumSaglayici: widget.konumSaglayici,
        istemciOlustur: widget.istemciOlustur,
        koyuMod: _koyuMod,
        onTemaDegistir: _temaDegistir,
      ),
    );
  }
}

class RotaEkrani extends StatefulWidget {
  const RotaEkrani({
    super.key,
    this.konumSaglayici,
    this.istemciOlustur,
    this.koyuMod = false,
    this.onTemaDegistir,
  });

  final Future<Position> Function()? konumSaglayici;
  final http.Client Function()? istemciOlustur;
  final bool koyuMod;
  final VoidCallback? onTemaDegistir;

  @override
  State<RotaEkrani> createState() => _RotaEkraniState();
}

class _RotaEkraniState extends State<RotaEkrani> {
  final _form = GlobalKey<FormState>();
  final _baslangic = TextEditingController();
  final _hedef = TextEditingController();
  bool _tekSatirModu = false;
  final _dogalDil = TextEditingController();

  bool _yukleniyor = false;
  bool _sahneGoster = true;
  bool _aramaCubuguAcik = false;
  bool _konumAliniyor = false;
  Map<String, double>? _cihazKonumu;
  Map<String, double>? _baslangicKoordinati;
  Map<String, double>? _hedefKoordinati;
  double? _konumDogrulugu;
  DateTime? _konumAlinmaZamani;
  String? _mesaj;
  JsonMap? _sonuc;
  http.Client? _istemci;
  JsonMap? _basSecim;
  JsonMap? _hedefSecim;

  final _gecmisDeposu = const AramaGecmisiDeposu();
  List<KayitliRota> _sonAramalar = [];
  List<KayitliRota> _favoriRotalar = [];
  String _siralama = 'varsayilan';
  final _kisayolDeposu = const KisayolDeposu();
  Map<String, String> _kisayollar = {};

  TemaRenkleri get _renk => TemaRenkleri.of(context);

  String _temizYerAdi(String metin) {
    final temiz = metin
        .replaceFirst(
          RegExp(r'^\s*yakla[sş][ıi]k\s+adres\s*:\s*', caseSensitive: false),
          '',
        )
        .trim();
    return temiz.isEmpty ? metin.trim() : temiz;
  }

  double _toplamYurumeMetre(JsonMap secenek) {
    final binis = _nesne(secenek['binis_duragi']);
    final inis = _nesne(secenek['inis_duragi']);
    final bas = (binis['mesafe_metre'] as num?)?.toDouble() ?? 0;
    final son = (inis['mesafe_metre'] as num?)?.toDouble() ?? 0;

    var aktarma = 0.0;
    final hamAktarmalar = _liste(secenek['aktarmalar']);
    if (hamAktarmalar.isNotEmpty) {
      for (final a in hamAktarmalar) {
        aktarma +=
            ((_nesne(a)['yaklasik_mesafe_metre'] as num?)?.toDouble() ?? 0);
      }
    } else if (_nesne(secenek['aktarma']).isNotEmpty) {
      aktarma =
          ((_nesne(secenek['aktarma'])['yaklasik_mesafe_metre'] as num?)
              ?.toDouble() ??
          0);
    }

    return bas + son + aktarma;
  }

  int _aktarmaSayisi(JsonMap secenek) {
    if (secenek['ucuncu_hat'] is Map) return 2;
    if (secenek['birinci_hat'] is Map) return 1;
    return 0;
  }

  double _tahminiSureSkoru(JsonMap secenek) {
    final aktarma = _aktarmaSayisi(secenek);
    final durakSayisi = aktarma > 0
        ? (secenek['toplam_durak_araligi'] as num?)?.toDouble() ?? 999
        : (secenek['durak_araligi'] as num?)?.toDouble() ?? 999;
    final yurumeDk = _toplamYurumeMetre(secenek) / 75.0;
    return (durakSayisi * 1.5) + yurumeDk + (aktarma * 5.0);
  }

  List<dynamic> _sirala(List<dynamic> kaynak) {
    final kopya = List<dynamic>.from(kaynak);
    if (_siralama == 'varsayilan') return kopya;

    kopya.sort((a, b) {
      final sa = _nesne(a);
      final sb = _nesne(b);
      if (_siralama == 'en_az_yurume') {
        return _toplamYurumeMetre(sa).compareTo(_toplamYurumeMetre(sb));
      }
      if (_siralama == 'en_kisa_sure') {
        return _tahminiSureSkoru(sa).compareTo(_tahminiSureSkoru(sb));
      }
      if (_siralama == 'en_az_aktarma') {
        return _aktarmaSayisi(sa).compareTo(_aktarmaSayisi(sb));
      }
      return 0;
    });

    return kopya;
  }

  Widget _siralamaCubugu() {
    final r = _renk;

    const secenekler = [
      ('varsayilan', 'Varsayılan', Icons.check_circle_outline_rounded),
      ('en_az_yurume', 'En az yürüme', Icons.directions_walk_rounded),
      ('en_kisa_sure', 'En kısa süre', Icons.schedule_rounded),
      ('en_az_aktarma', 'En az aktarma', Icons.swap_horiz_rounded),
    ];

    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 2),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final (deger, etiket, ikon) in secenekler) ...[
              ChoiceChip(
                avatar: Icon(
                  ikon,
                  size: 17,
                  color: _siralama == deger ? r.primary : r.textMuted,
                ),
                label: Text(
                  etiket,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: _siralama == deger
                        ? FontWeight.w600
                        : FontWeight.w500,
                  ),
                ),
                selected: _siralama == deger,
                showCheckmark: false,
                selectedColor: r.primarySoft,
                side: BorderSide(
                  color: _siralama == deger
                      ? r.primary.withValues(alpha: 0.35)
                      : r.border,
                ),
                onSelected: (_) => setState(() => _siralama = deger),
              ),
              const SizedBox(width: 8),
            ],
          ],
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _gecmisiYukle();
    _kisayollariYukle();
  }

  Future<void> _gecmisiYukle() async {
    final son = await _gecmisDeposu.sonAramalariGetir();
    final fav = await _gecmisDeposu.favorileriGetir();
    if (!mounted) return;
    setState(() {
      _sonAramalar = son;
      _favoriRotalar = fav;
    });
  }

  void _kayitliRotaSec(KayitliRota rota) {
    if (_yukleniyor || _konumAliniyor) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _tekSatirModu = false;
      _cihazKonumu = null;
      _konumDogrulugu = null;
      _konumAlinmaZamani = null;
      _baslangicKoordinati = null;
      _hedefKoordinati = null;
      _basSecim = null;
      _hedefSecim = null;
      _baslangic.text = _temizYerAdi(rota.baslangic);
      _hedef.text = _temizYerAdi(rota.hedef);
      _sonuc = null;
      _mesaj = null;
    });
  }

  Future<void> _kisayollariYukle() async {
    final veri = await _kisayolDeposu.getir();
    if (!mounted) return;
    setState(() => _kisayollar = veri);
  }

  Future<void> _kisayolKullan(String etiket) async {
    final mevcut = _kisayollar[etiket];
    if (mevcut == null || mevcut.isEmpty) {
      final girilen = await kisayolDuzenleDialog(context, etiket: etiket);
      if (!mounted || girilen == null) return;
      final guncel = await _kisayolDeposu.kaydet(etiket, girilen);
      if (!mounted) return;
      setState(() => _kisayollar = guncel);
      return;
    }

    setState(() {
      _tekSatirModu = false;
      _hedefKoordinati = null;
      _hedefSecim = null;
      _hedef.text = mevcut;
      _sonuc = null;
      _mesaj = null;
    });
  }

  Future<void> _kisayolDuzenle(String etiket) async {
    final girilen = await kisayolDuzenleDialog(
      context,
      etiket: etiket,
      mevcutYer: _kisayollar[etiket],
    );
    if (!mounted || girilen == null) return;
    final guncel = await _kisayolDeposu.kaydet(etiket, girilen);
    if (!mounted) return;
    setState(() => _kisayollar = guncel);
  }

  Widget _kisayolCubugu() {
    final r = _renk;
    const ogeler = [
      ('Ev', Icons.home_rounded),
      ('Okul', Icons.school_rounded),
      ('İş', Icons.work_rounded),
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final (etiket, ikon) in ogeler)
            Builder(
              builder: (context) {
                final yer = _kisayollar[etiket];
                final tanimli = yer != null && yer.isNotEmpty;
                return InkWell(
                  onTap: _yukleniyor || _konumAliniyor
                      ? null
                      : () => _kisayolKullan(etiket),
                  onLongPress: _yukleniyor || _konumAliniyor
                      ? null
                      : () => _kisayolDuzenle(etiket),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: tanimli ? r.primarySoft : r.surfaceAlt,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: tanimli
                            ? r.primary.withValues(alpha: 0.3)
                            : r.border,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          ikon,
                          size: 15,
                          color: tanimli ? r.primary : r.textMuted,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          tanimli ? etiket : '$etiket ekle',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: tanimli ? r.primary : r.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _aksiyonCipi({
    required IconData ikon,
    required String etiket,
    required VoidCallback? onTap,
    bool aktif = false,
  }) {
    final r = _renk;
    return Material(
      color: aktif ? r.primarySoft : r.surfaceAlt,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7.5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: aktif ? r.primary.withValues(alpha: 0.38) : r.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                ikon,
                size: 15.5,
                color: aktif ? r.primary : r.textMuted,
              ),
              const SizedBox(width: 6),
              Text(
                etiket,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: aktif ? FontWeight.w700 : FontWeight.w600,
                  color: aktif ? r.primary : r.textMain,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _mevcutRotayiFavoriYap() async {
    final bas = _baslangic.text.trim();
    final hedef = _hedef.text.trim();
    if (bas.isEmpty || hedef.isEmpty) return;

    final guncel = await _gecmisDeposu.favoriDegistir(
      _favoriRotalar,
      KayitliRota(baslangic: bas, hedef: hedef),
    );
    if (!mounted) return;
    setState(() => _favoriRotalar = guncel);
  }

  Widget _bolumBasligi(String baslik, int adet, {VoidCallback? onTemizle}) {
    final r = _renk;
    return Row(
      children: [
        Text(
          baslik,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
            color: r.textMuted,
          ),
        ),
        const SizedBox(width: 7),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: r.surfaceAlt,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: r.border),
          ),
          child: Text(
            '$adet',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: r.textMuted,
            ),
          ),
        ),
        const Spacer(),
        if (onTemizle != null)
          TextButton.icon(
            onPressed: onTemizle,
            style: TextButton.styleFrom(
              foregroundColor: Colors.red.shade500,
              backgroundColor: Colors.red.shade500.withValues(alpha: 0.08),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              minimumSize: const Size(0, 30),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(9),
              ),
            ),
            icon: const Icon(Icons.delete_sweep_outlined, size: 15),
            label: const Text(
              'Tümünü temizle',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
            ),
          ),
      ],
    );
  }

  Widget _sekmeButonu({
    required String etiket,
    required int adet,
    required bool secili,
    required VoidCallback onTap,
  }) {
    final r = _renk;
    return Expanded(
      child: Material(
        color: secili ? r.surface : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        elevation: secili ? 1 : 0,
        shadowColor: const Color(0x140F172A),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8.5, horizontal: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    etiket,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: secili ? FontWeight.w700 : FontWeight.w600,
                      color: secili ? r.textMain : r.textMuted,
                    ),
                  ),
                ),
                const SizedBox(width: 5),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6.5,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: secili ? r.primarySoft : r.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: secili
                          ? r.primary.withValues(alpha: 0.25)
                          : r.border,
                    ),
                  ),
                  child: Text(
                    '$adet',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: secili ? r.primary : r.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bosListeKutusu(IconData ikon, String baslik, String aciklama) {
    final r = _renk;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
      decoration: BoxDecoration(
        color: r.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: r.border),
      ),
      child: Column(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: r.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: r.border),
            ),
            child: Icon(ikon, size: 22, color: r.textMuted),
          ),
          const SizedBox(height: 12),
          Text(
            baslik,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: r.textMain,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            aciklama,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: r.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _kayitliRotaSatiri({
    required KayitliRota rota,
    required VoidCallback onTap,
    required VoidCallback onFavoriToggle,
    VoidCallback? onSil,
  }) {
    final r = _renk;
    final favoriMi = _favoriRotalar.any((item) => item.ayniMi(rota));
    final basMetin = _temizYerAdi(rota.baslangic);
    final hedefMetin = _temizYerAdi(rota.hedef);
    final vurguRenk = favoriMi
        ? const Color(0xFFF59E0B)
        : const Color(0xFF2BC9C8);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: favoriMi
            ? (widget.koyuMod
                  ? const Color(0xFF1A2942)
                  : const Color(0xFFFFFBF2))
            : (widget.koyuMod ? r.surfaceAlt : Colors.white),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: favoriMi
                ? const Color(0xFFF59E0B).withValues(alpha: 0.35)
                : r.border,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          hoverColor: r.primarySoft.withValues(alpha: 0.35),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 4, color: vurguRenk),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
                    child: Row(
                      children: [
                        Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 9,
                              height: 9,
                              decoration: BoxDecoration(
                                color: r.surface,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: r.primary,
                                  width: 2.2,
                                ),
                              ),
                            ),
                            Container(
                              width: 1.8,
                              height: 22,
                              margin: const EdgeInsets.symmetric(vertical: 2),
                              decoration: BoxDecoration(
                                color: r.primary.withValues(alpha: 0.3),
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                            Container(
                              width: 9,
                              height: 9,
                              decoration: BoxDecoration(
                                color: r.primary,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                'BAŞLANGIÇ',
                                style: TextStyle(
                                  color: r.textMuted,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.7,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                basMetin,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: r.textMain,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 7),
                              Text(
                                'HEDEF',
                                style: TextStyle(
                                  color: r.textMuted,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.7,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                hedefMetin,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: r.textMain,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          onPressed: onFavoriToggle,
                          tooltip: favoriMi
                              ? 'Favorilerden çıkar'
                              : 'Favorilere ekle',
                          constraints: const BoxConstraints.tightFor(
                            width: 34,
                            height: 34,
                          ),
                          padding: EdgeInsets.zero,
                          style: IconButton.styleFrom(
                            backgroundColor: favoriMi
                                ? const Color(
                                    0xFFF59E0B,
                                  ).withValues(alpha: 0.14)
                                : r.surfaceAlt,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                              side: BorderSide(
                                color: favoriMi
                                    ? const Color(
                                        0xFFF59E0B,
                                      ).withValues(alpha: 0.35)
                                    : r.border,
                              ),
                            ),
                          ),
                          icon: Icon(
                            favoriMi
                                ? Icons.star_rounded
                                : Icons.star_outline_rounded,
                            color: favoriMi
                                ? const Color(0xFFF59E0B)
                                : r.textMuted,
                            size: 18,
                          ),
                        ),
                        if (onSil != null) ...[
                          const SizedBox(width: 6),
                          IconButton(
                            onPressed: onSil,
                            tooltip: 'Geçmişten sil',
                            constraints: const BoxConstraints.tightFor(
                              width: 34,
                              height: 34,
                            ),
                            padding: EdgeInsets.zero,
                            style: IconButton.styleFrom(
                              backgroundColor: r.surfaceAlt,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                                side: BorderSide(color: r.border),
                              ),
                            ),
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              color: r.textMuted,
                              size: 18,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _kayitliRotalariAc() {
    var aktifSekme = 0;
    final r = _renk;

    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Kayıtlı rotaları kapat',
      barrierColor: const Color(0x7A020617),
      transitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (dialogContext, _, _) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final toplamSayi = _favoriRotalar.length + _sonAramalar.length;

            Future<void> tumAramalariTemizle() async {
              final guncel = await _gecmisDeposu.sonAramalariTemizle();
              if (!mounted) return;
              setState(() => _sonAramalar = guncel);
              setSheetState(() {});
            }

            return Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 28,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: 480,
                    maxHeight: 580,
                  ),
                  child: Material(
                    color: r.surface,
                    elevation: 16,
                    shadowColor: const Color(0x3309192C),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                      side: BorderSide(color: r.border),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.fromLTRB(20, 18, 16, 18),
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Color(0xFF09192C), Color(0xFF153D67)],
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF2BC9C8),
                                  borderRadius: BorderRadius.circular(13),
                                ),
                                child: const Icon(
                                  Icons.bookmarks_rounded,
                                  color: Color(0xFF09192C),
                                  size: 21,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Kayıtlı rotalar',
                                      style: TextStyle(
                                        fontSize: 17.5,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                        letterSpacing: -0.2,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Tek dokunuşla güzergahı doldur',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.white.withValues(
                                          alpha: 0.72,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 36,
                                height: 36,
                                child: IconButton(
                                  onPressed: () => Navigator.pop(dialogContext),
                                  tooltip: 'Kapat',
                                  padding: EdgeInsets.zero,
                                  style: IconButton.styleFrom(
                                    backgroundColor: Colors.white.withValues(
                                      alpha: 0.12,
                                    ),
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(11),
                                      side: BorderSide(
                                        color: Colors.white.withValues(
                                          alpha: 0.18,
                                        ),
                                      ),
                                    ),
                                  ),
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (toplamSayi > 0)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: r.surfaceAlt,
                                borderRadius: BorderRadius.circular(13),
                                border: Border.all(color: r.border),
                              ),
                              child: Row(
                                children: [
                                  _sekmeButonu(
                                    etiket: 'Tümü',
                                    adet: toplamSayi,
                                    secili: aktifSekme == 0,
                                    onTap: () =>
                                        setSheetState(() => aktifSekme = 0),
                                  ),
                                  const SizedBox(width: 4),
                                  _sekmeButonu(
                                    etiket: 'Favoriler',
                                    adet: _favoriRotalar.length,
                                    secili: aktifSekme == 1,
                                    onTap: () =>
                                        setSheetState(() => aktifSekme = 1),
                                  ),
                                  const SizedBox(width: 4),
                                  _sekmeButonu(
                                    etiket: 'Son aramalar',
                                    adet: _sonAramalar.length,
                                    secili: aktifSekme == 2,
                                    onTap: () =>
                                        setSheetState(() => aktifSekme = 2),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        Divider(height: 1, color: r.border),
                        Flexible(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (toplamSayi == 0)
                                  _bosListeKutusu(
                                    Icons.route_outlined,
                                    'Henüz kayıtlı rota yok',
                                    'Rota aradığında veya favoriye eklediğinde burada görünür.',
                                  )
                                else if (aktifSekme == 1 &&
                                    _favoriRotalar.isEmpty)
                                  _bosListeKutusu(
                                    Icons.star_outline_rounded,
                                    'Henüz favori rota yok',
                                    'Sık kullandığın rotaların sağındaki yıldız ikonuna basarak ekleyebilirsin.',
                                  )
                                else if (aktifSekme == 2 &&
                                    _sonAramalar.isEmpty)
                                  _bosListeKutusu(
                                    Icons.history_rounded,
                                    'Henüz son arama yok',
                                    'Yaptığın son rota aramaları otomatik olarak burada listelenir.',
                                  )
                                else ...[
                                  if (aktifSekme != 2 &&
                                      _favoriRotalar.isNotEmpty) ...[
                                    if (aktifSekme == 0) ...[
                                      _bolumBasligi(
                                        'FAVORİ ROTALAR',
                                        _favoriRotalar.length,
                                      ),
                                      const SizedBox(height: 10),
                                    ],
                                    for (final rota in _favoriRotalar)
                                      _kayitliRotaSatiri(
                                        rota: rota,
                                        onTap: () {
                                          Navigator.pop(dialogContext);
                                          _kayitliRotaSec(rota);
                                        },
                                        onFavoriToggle: () async {
                                          final guncel = await _gecmisDeposu
                                              .favoriDegistir(
                                                _favoriRotalar,
                                                rota,
                                              );
                                          if (!mounted) return;
                                          setState(
                                            () => _favoriRotalar = guncel,
                                          );
                                          setSheetState(() {});
                                        },
                                      ),
                                  ],
                                  if (aktifSekme == 0 &&
                                      _favoriRotalar.isNotEmpty &&
                                      _sonAramalar.isNotEmpty)
                                    const SizedBox(height: 8),
                                  if (aktifSekme != 1 &&
                                      _sonAramalar.isNotEmpty) ...[
                                    _bolumBasligi(
                                      'SON ARAMALAR',
                                      _sonAramalar.length,
                                      onTemizle: tumAramalariTemizle,
                                    ),
                                    const SizedBox(height: 10),
                                    for (final rota in _sonAramalar)
                                      _kayitliRotaSatiri(
                                        rota: rota,
                                        onTap: () {
                                          Navigator.pop(dialogContext);
                                          _kayitliRotaSec(rota);
                                        },
                                        onFavoriToggle: () async {
                                          final guncel = await _gecmisDeposu
                                              .favoriDegistir(
                                                _favoriRotalar,
                                                rota,
                                              );
                                          if (!mounted) return;
                                          setState(
                                            () => _favoriRotalar = guncel,
                                          );
                                          setSheetState(() {});
                                        },
                                        onSil: () async {
                                          final guncel = await _gecmisDeposu
                                              .sonAramaSil(_sonAramalar, rota);
                                          if (!mounted) return;
                                          setState(() => _sonAramalar = guncel);
                                          setSheetState(() {});
                                        },
                                      ),
                                  ],
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
      transitionBuilder: (context, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  void _oneriSec(bool baslangic, JsonMap aday, {bool sonucuTemizle = true}) {
    if (_yukleniyor || _konumAliniyor) return;

    if (baslangic && _cihazKonumu != null) {
      _konumuBirak(metniTemizle: false, sonucuTemizle: sonucuTemizle);
    }

    setState(() {
      if (baslangic) {
        _baslangicKoordinati = null;
        _basSecim = JsonMap.from(aday);
        _baslangic.text = aday['ad'].toString();
      } else {
        _hedefKoordinati = null;
        _hedefSecim = JsonMap.from(aday);
        _hedef.text = aday['ad'].toString();
      }

      if (sonucuTemizle) {
        _sonuc = null;
        _mesaj = null;
      }
    });
  }

  void _durakSec(bool baslangic, JsonMap durak) {
    final kod = durak['durak_kodu']?.toString();

    if (kod == null || kod.isEmpty || _yukleniyor || _konumAliniyor) {
      return;
    }

    _oneriSec(baslangic, {
      'tur': 'durak',
      'durak_kodu': kod,
      'ad': _durakAdi(durak),
    }, sonucuTemizle: false);

    _rotaAra(sahneGoster: false);
  }

  JsonMap _nesne(dynamic deger) {
    return deger is Map ? JsonMap.from(deger) : <String, dynamic>{};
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

  List<JsonMap> _secimDuraklari(JsonMap konum) {
    final oneriler = _liste(konum['durak_onerileri']);

    final kaynak = oneriler.isNotEmpty
        ? oneriler
        : _liste(konum['ayni_adli_duraklar']);

    return kaynak
        .whereType()
        .map((d) => _nesne(d))
        .where(
          (d) =>
              d['durak_kodu'] != null &&
              d['durak_adi'] != null &&
              d['durak_adi'].toString().trim().isNotEmpty,
        )
        .toList();
  }

  List<JsonMap> _yerAdaylari(JsonMap konum) {
    return _liste(konum['yer_adaylari'])
        .whereType()
        .map((y) => _nesne(y))
        .where(
          (y) =>
              y['yer_id'] != null &&
              y['ad'] != null &&
              y['ad'].toString().trim().isNotEmpty,
        )
        .toList();
  }

  bool _secimGerekiyor(JsonMap konum, String tercih, int? yerId) {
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

  List<JsonMap> _ayniAdliDurakGruplari(List<JsonMap> duraklar) {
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

      return temiz
          .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
          .trim()
          .replaceAll(RegExp(r'\s+'), ' ');
    }

    final gruplar = <String, JsonMap>{};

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

  Future<String?> _konumSec(String baslik, JsonMap konum) {
    final r = _renk;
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
                const SizedBox(height: 4),
                const Text('Rozetler, ilgili duraktan geçen hatları gösterir.'),
                if (ad.toLowerCase().contains('üniversite') ||
                    ad.toLowerCase().contains('universite') ||
                    RegExp(r'\buni\b', caseSensitive: false).hasMatch(ad) ||
                    yerAdaylari.any((yer) {
                      final isim = (yer['ad'] ?? '').toString().toLowerCase();
                      return isim.contains('üniversite') ||
                          isim.contains('universite');
                    })) ...[
                  const SizedBox(height: 4),
                  const Text('Bu hatlar kampüs içine girmeyebilir.'),
                ],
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
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${_durakAdi(durak)} · ${durak['durak_kodu']}',
                            textAlign: TextAlign.center,
                          ),
                          if (_liste(durak['hatlar']).isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 4,
                              runSpacing: 4,
                              alignment: WrapAlignment.center,
                              children: [
                                for (final hat in _liste(durak['hatlar']))
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: r.primarySoft,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      hat.toString(),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: r.primary,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ],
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

  void _konumuBirak({bool metniTemizle = true, bool sonucuTemizle = true}) {
    if (_yukleniyor || _konumAliniyor) return;

    setState(() {
      _cihazKonumu = null;
      _konumDogrulugu = null;
      _konumAlinmaZamani = null;

      if (metniTemizle) {
        _baslangic.clear();
        _basSecim = null;
      }

      if (sonucuTemizle) {
        _sonuc = null;
        _mesaj = null;
      }
    });
  }

  Future<JsonMap> _yakinDurakIstek(
    String yol, {
    Map<String, String>? parametreler,
  }) async {
    final istemci = (widget.istemciOlustur ?? http.Client.new)();

    try {
      final uri = apiUri(yol).replace(queryParameters: parametreler);

      final yanit = await istemci.get(uri).timeout(const Duration(seconds: 15));
      if (yanit.statusCode != 200) {
        throw Exception('Sunucu hatası: ${yanit.statusCode}');
      }

      final veri = jsonDecode(utf8.decode(yanit.bodyBytes));

      if (veri is! Map) {
        throw const FormatException('Sunucu yanıtı geçersiz.');
      }

      return JsonMap.from(veri);
    } finally {
      istemci.close();
    }
  }

  Future<void> _yakinDuraklariGoster() async {
    if (_yukleniyor || _konumAliniyor) return;

    if (_cihazKonumu == null) {
      await _konumumuAl();
    }

    if (!mounted) return;

    final konum = _cihazKonumu;
    final zaman = _konumAlinmaZamani;

    if (konum == null) return;

    if (zaman == null || !konumZamaniGecerli(zaman, DateTime.now())) {
      _hataGoster('Konum ölçümü eskidi. Konumunu yenileyip tekrar dene.');
      return;
    }

    final istek = _yakinDurakIstek(
      '/duraklar/yakin',
      parametreler: {
        'enlem': '${konum['enlem']}',
        'boylam': '${konum['boylam']}',
        'yaricap_metre': '1000',
        'limit': '10',
      },
    );

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Yakınımdaki duraklar'),
        content: SizedBox(
          width: 480,
          child: FutureBuilder<JsonMap>(
            future: istek,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (snapshot.hasError || !snapshot.hasData) {
                return const Text(
                  'Duraklar alınamadı. Bağlantını kontrol edip tekrar dene.',
                );
              }

              final hamDuraklar = snapshot.data!['duraklar'];

              if (hamDuraklar is! List) {
                return const Text('Durak bilgisi okunamadı.');
              }

              final duraklar = hamDuraklar
                  .whereType()
                  .map((d) => JsonMap.from(d))
                  .toList();

              if (duraklar.isEmpty) {
                return const Text('1 km çevrede kayıtlı durak bulunamadı.');
              }

              return SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Mesafeler kuş uçuşudur; yürüyüş mesafesi değildir. '
                      'Hatları görmek için bir durağa dokun.',
                    ),
                    const SizedBox(height: 8),
                    for (final durak in duraklar)
                      _YakinDurakSatiri(
                        durak: durak,
                        onSec: (baslangic) {
                          final kod = durak['durak_kodu']?.toString() ?? '';
                          if (kod.isEmpty) return;

                          Navigator.pop(dialogContext);

                          setState(() => _tekSatirModu = false);

                          _oneriSec(baslangic, {
                            'tur': 'durak',
                            'durak_kodu': kod,
                            'ad': _durakAdi(durak),
                          });
                        },
                        hatlariGetir: (kod) => _yakinDurakIstek(
                          '/duraklar/${Uri.encodeComponent(kod)}/hatlar',
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Kapat'),
          ),
        ],
      ),
    );
  }

  Widget _yardimciAraclar() {
    final r = _renk;
    final nokta = _cihazKonumu;
    final dogruluk = _konumDogrulugu;
    final zaman = _konumAlinmaZamani;

    if (nokta == null) {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: r.primarySoft.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: r.primary.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Konum: ${nokta['enlem']!.toStringAsFixed(6)}, '
            '${nokta['boylam']!.toStringAsFixed(6)}',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: r.textMain,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            dogruluk == null
                ? 'Konum doğruluğu bildirilmedi.'
                : 'Bildirilen konum doğruluğu: yaklaşık ±${dogruluk.ceil()} m.',
            style: TextStyle(fontSize: 12, color: r.textMuted),
          ),
          if (zaman != null) ...[
            const SizedBox(height: 2),
            Text(
              'Ölçüm saati: ${zaman.hour.toString().padLeft(2, '0')}:'
              '${zaman.minute.toString().padLeft(2, '0')}. '
              'Hareket ettiysen konumunu yenile.',
              style: TextStyle(fontSize: 12, color: r.textMuted),
            ),
          ],
          if (dogruluk == null || dogruluk > 400) ...[
            const SizedBox(height: 4),
            Text(
              'Konum belirsizliği yüksek olabilir. 400 m arama çevresi '
              'gerçek konumunu kapsamıyor olabilir; konumu yenileyebilir '
              'veya başlangıcı elle yazabilirsin.',
              style: TextStyle(fontSize: 12, color: r.textMuted),
            ),
          ],
          const SizedBox(height: 4),
          TextButton(
            onPressed: _yukleniyor || _konumAliniyor
                ? null
                : () => _konumuBirak(),
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(0, 30),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('Konumu kaldır, başlangıcı elle yaz'),
          ),
        ],
      ),
    );
  }

  Widget _birlesikRotaKutusu() {
    final r = _renk;
    final nokta = _cihazKonumu;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
      decoration: BoxDecoration(
        color: r.surfaceAlt.withValues(alpha: widget.koyuMod ? 0.5 : 0.6),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: r.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 11,
                  height: 11,
                  decoration: BoxDecoration(
                    color: r.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: r.primary, width: 2.5),
                  ),
                ),
                Container(
                  width: 2,
                  height: 76,
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  decoration: BoxDecoration(
                    color: r.primary.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                Icon(Icons.location_on_rounded, size: 16, color: r.primary),
              ],
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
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
                const SizedBox(height: 7),
                Wrap(
                  spacing: 7,
                  runSpacing: 6,
                  children: [
                    _aksiyonCipi(
                      ikon: Icons.my_location_rounded,
                      etiket: _konumAliniyor
                          ? 'Alınıyor…'
                          : nokta == null
                          ? 'Konumumu kullan'
                          : 'Konumu yenile',
                      aktif: nokta != null,
                      onTap: _yukleniyor || _konumAliniyor
                          ? null
                          : _konumumuAl,
                    ),
                    _aksiyonCipi(
                      ikon: Icons.map_outlined,
                      etiket: _baslangicKoordinati == null
                          ? 'Haritadan seç'
                          : 'Haritadan değiştir',
                      aktif: _baslangicKoordinati != null,
                      onTap: _yukleniyor || _konumAliniyor
                          ? null
                          : _haritadanBaslangicSec,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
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
                const SizedBox(height: 7),
                _aksiyonCipi(
                  ikon: Icons.map_outlined,
                  etiket: _hedefKoordinati == null
                      ? 'Haritadan seç'
                      : 'Haritadan değiştir',
                  aktif: _hedefKoordinati != null,
                  onTap: _yukleniyor || _konumAliniyor
                      ? null
                      : _haritadanHedefSec,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: 'Başlangıç ve hedefi değiştir',
            child: Material(
              color: r.primarySoft,
              shape: CircleBorder(
                side: BorderSide(color: r.primary.withValues(alpha: 0.28)),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: _yukleniyor || _konumAliniyor ? null : _yerDegistir,
                customBorder: const CircleBorder(),
                child: SizedBox(
                  width: 38,
                  height: 38,
                  child: Icon(
                    Icons.swap_vert_rounded,
                    color: r.primary,
                    size: 20,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _rotaBulButonu() {
    final pasif = _yukleniyor || _konumAliniyor;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: widget.koyuMod
            ? Border.all(
                color: const Color(0xFF2BC9C8).withValues(
                  alpha: pasif ? 0.18 : 0.42,
                ),
                width: 1.2,
              )
            : null,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: pasif
              ? [
                  const Color(0xFF09192C).withValues(alpha: 0.55),
                  const Color(0xFF153D67).withValues(alpha: 0.55),
                ]
              : const [Color(0xFF09192C), Color(0xFF153D67)],
        ),
        boxShadow: pasif
            ? null
            : [
                BoxShadow(
                  color: widget.koyuMod
                      ? const Color(0xFF2BC9C8).withValues(alpha: 0.16)
                      : const Color(0xFF09192C).withValues(alpha: 0.26),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ],
      ),
      child: SizedBox(
        width: double.infinity,
        height: 48,
        child: FilledButton(
          onPressed: pasif ? null : _rotaAra,
          style: FilledButton.styleFrom(
            backgroundColor: Colors.transparent,
            disabledBackgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            foregroundColor: Colors.white,
            disabledForegroundColor: Colors.white.withValues(alpha: 0.75),
            overlayColor: const Color(0xFF2BC9C8).withValues(alpha: 0.2),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.route_rounded,
                color: Color(0xFF2BC9C8),
                size: 20,
              ),
              const SizedBox(width: 9),
              Text(
                _yukleniyor ? 'Aranıyor…' : 'Rota bul',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
  Future<void> _haritaAdresiniGetir(
    LatLng nokta, {
    required bool baslangic,
  }) async {
    final istemci = (widget.istemciOlustur ?? http.Client.new)();

    try {
      final cevap = await istemci
          .post(
            apiUri('/harita/ters-adres'),
            headers: {'Content-Type': 'application/json; charset=utf-8'},
            body: jsonEncode({
              'enlem': nokta.latitude,
              'boylam': nokta.longitude,
            }),
          )
          .timeout(const Duration(seconds: 20));

      if (!mounted || cevap.statusCode != 200) return;

      final veri = jsonDecode(utf8.decode(cevap.bodyBytes));

      if (veri is! Map || veri['basarili'] != true) return;

      final adres = veri['adres']?.toString().trim() ?? '';
      if (adres.isEmpty) return;

      final mevcut = baslangic ? _baslangicKoordinati : _hedefKoordinati;

      if (mevcut == null ||
          mevcut['enlem'] != nokta.latitude ||
          mevcut['boylam'] != nokta.longitude) {
        return;
      }

      final kontrolcu = baslangic ? _baslangic : _hedef;
      final ilkMetin = baslangic
          ? 'Haritadan seçilen başlangıç'
          : 'Haritadan seçilen hedef';

      if (kontrolcu.text != ilkMetin) return;

      setState(() {
        kontrolcu.text = 'Yaklaşık adres: $adres';
      });
    } catch (_) {
      // Adres alınamazsa seçilen koordinat kullanılmaya devam eder.
    } finally {
      istemci.close();
    }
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

    _haritaAdresiniGetir(secilen, baslangic: true);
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

    _haritaAdresiniGetir(secilen, baslangic: false);
  }

  @override
  void dispose() {
    _istemci?.close();
    _baslangic.dispose();
    _hedef.dispose();
    _dogalDil.dispose();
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

  Future<void> _rotaAra({bool sahneGoster = true}) async {
    if (_yukleniyor || _konumAliniyor) {
      return;
    }

    final formGecerli = _form.currentState?.validate();

    if (formGecerli == false) {
      return;
    }

    if (_tekSatirModu) {
      if (_dogalDil.text.trim().isEmpty) {
        _hataGoster('Gitmek istediğin yerleri tek cümlede yaz.');
        return;
      }
    } else {
      final baslangicBos = _baslangic.text.trim().isEmpty;
      final hedefBos = _hedef.text.trim().isEmpty;

      if (baslangicBos || hedefBos) {
        _hataGoster(
          baslangicBos ? 'Başlangıç yerini yaz.' : 'Hedef yerini yaz.',
        );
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
    }

    FocusScope.of(context).unfocus();

    var basarili = false;

    setState(() {
      _yukleniyor = true;
      _aramaCubuguAcik = true;
      _sahneGoster = sahneGoster;
      _mesaj = null;
      if (sahneGoster) {
        _sonuc = null;
      }
    });

    final cihazKonumu = _tekSatirModu || _cihazKonumu == null
        ? null
        : Map<String, double>.from(_cihazKonumu!);

    final konumDogrulugu = _tekSatirModu ? null : _konumDogrulugu;

    final baslangicKoordinati = _tekSatirModu || _baslangicKoordinati == null
        ? null
        : Map<String, double>.from(_baslangicKoordinati!);

    final hedefKoordinati = _tekSatirModu || _hedefKoordinati == null
        ? null
        : Map<String, double>.from(_hedefKoordinati!);

    var basAd = _baslangic.text.trim();
    var hedefAd = _hedef.text.trim();

    var basDurakKodu = !_tekSatirModu && _basSecim?['tur'] == 'durak'
        ? _basSecim!['durak_kodu']?.toString()
        : null;

    var hedefDurakKodu = !_tekSatirModu && _hedefSecim?['tur'] == 'durak'
        ? _hedefSecim!['durak_kodu']?.toString()
        : null;

    List<String>? basDurakKodlari =
        !_tekSatirModu && _basSecim?['tur'] == 'durak_grubu'
        ? _liste(_basSecim?['durak_kodlari'])
              .map((kod) => kod.toString())
              .toList()
        : null;

    List<String>? hedefDurakKodlari =
        !_tekSatirModu && _hedefSecim?['tur'] == 'durak_grubu'
        ? _liste(_hedefSecim?['durak_kodlari'])
              .map((kod) => kod.toString())
              .toList()
        : null;

    int? basYerId = !_tekSatirModu && _basSecim?['tur'] == 'yer'
        ? _basSecim!['yer_id'] as int?
        : null;

    int? hedefYerId = !_tekSatirModu && _hedefSecim?['tur'] == 'yer'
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
                'soru': _tekSatirModu
                    ? _dogalDil.text.trim()
                    : '$basAd konumundan '
                          '$hedefAd konumuna nasıl giderim?',
                if (!_tekSatirModu && cihazKonumu != null) ...{
                  'baslangic_koordinati': cihazKonumu,
                  'baslangic_dogruluk_metre': konumDogrulugu,
                },
                if (!_tekSatirModu &&
                    cihazKonumu == null &&
                    baslangicKoordinati != null) ...{
                  'baslangic_koordinati': baslangicKoordinati,
                  'baslangic_kaynagi': 'harita',
                },
                if (!_tekSatirModu &&
                    cihazKonumu == null &&
                    baslangicKoordinati == null)
                  'baslangic_metni': basAd,
                if (!_tekSatirModu && hedefKoordinati != null)
                  'hedef_koordinati': hedefKoordinati,
                if (!_tekSatirModu && hedefKoordinati == null)
                  'hedef_metni': hedefAd,
                'baslangic_durak_kodu': ?basDurakKodu,
                'hedef_durak_kodu': ?hedefDurakKodu,
                'baslangic_durak_kodlari': ?basDurakKodlari,
                'hedef_durak_kodlari': ?hedefDurakKodlari,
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

        if (veri is! JsonMap) {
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
                    'durak_kodlari': List<String>.from(basDurakKodlari),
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
                    'durak_kodlari': List<String>.from(hedefDurakKodlari),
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

        basarili = true;

        setState(() {
          _sonuc = veri;

          _mesaj = cihazKonumu != null && veri['baslangic_aday_sayisi'] == 0
              ? 'Alınan konumun 400 m çevresinde kayıtlı durak bulunamadı. '
                    'Konumunu kontrol et veya Malatya’da bir başlangıç yeri yaz.'
              : hatalar.isNotEmpty
              ? hatalar
              : veri['mesaj']?.toString() ?? 'Arama tamamlandı.';
        });

        if (!_tekSatirModu &&
            cihazKonumu == null &&
            baslangicKoordinati == null &&
            hedefKoordinati == null &&
            basAd.isNotEmpty &&
            hedefAd.isNotEmpty) {
          final guncelSon = await _gecmisDeposu.sonAramaEkle(
            _sonAramalar,
            KayitliRota(baslangic: basAd, hedef: hedefAd),
          );
          if (mounted) {
            setState(() => _sonAramalar = guncelSon);
          }
        }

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
          _sahneGoster = true;
          if (!basarili) {
            _aramaCubuguAcik = false;
          }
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
    final r = _renk;
    final konum = _nesne(_sonuc?[alan]);
    final adres = _nesne(konum['adres_koordinati']);
    final cozum = konum['cozum_turu'];

    final haritadanSecildi = alan == 'baslangic'
        ? _baslangicKoordinati != null
        : _hedefKoordinati != null;

    final alanMetni = alan == 'baslangic' ? _baslangic.text : _hedef.text;

    final ad = haritadanSecildi && alanMetni.startsWith('Yaklaşık adres:')
        ? alanMetni
        : konum['anlasilan_yer']?.toString() ?? 'Belirlenemedi';

    final baslangicMi = alan == 'baslangic';
    final detaylar = <String>[];

    String tur;

    if (cozum == 'geocoding') {
      tur = adres['kaynak'] == 'cihaz_konumu'
          ? 'Cihaz konumu'
          : 'Yer / adres konumu';

      final bulunanAdres = adres['bulunan_adres']?.toString();
      if (bulunanAdres != null && bulunanAdres.trim().isNotEmpty) {
        detaylar.add(bulunanAdres);
      }

      final kapsam = konum['arama_kapsami']?.toString();
      if (kapsam != null && kapsam.trim().isNotEmpty) {
        detaylar.add(kapsam);
      }
    } else if (cozum == 'durak_eslesmesi') {
      tur = konum['durak_grubu_secildi'] == true
          ? 'Aynı adlı duraklar'
          : 'Seçilen durak';

      if (konum['durak_grubu_secildi'] == true) {
        detaylar.add(
          'Aynı adlı duraklar birlikte değerlendirilir. '
          'Kullanılacak durak rota kartında gösterilir.',
        );
      }
    } else {
      tur = 'Konum çözümlenemedi';
    }

    final ikon = baslangicMi
        ? Icons.my_location_rounded
        : Icons.location_on_rounded;

    final ikonKutusu = Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: r.primarySoft,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(ikon, color: r.primary, size: 21),
    );

    final baslikAlani = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          baslik.toUpperCase(),
          style: TextStyle(
            color: r.textMuted,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          ad,
          style: TextStyle(
            color: r.textMain,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 3),
        Text(tur, style: TextStyle(color: r.textMuted, fontSize: 12)),
      ],
    );

    final kenarlik = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: r.border),
    );

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        color: r.surface,
        shape: kenarlik,
        clipBehavior: Clip.antiAlias,
        child: detaylar.isEmpty
            ? ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 4,
                ),
                leading: ikonKutusu,
                title: baslikAlani,
              )
            : ExpansionTile(
                shape: const Border(),
                collapsedShape: const Border(),
                tilePadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 4,
                ),
                leading: ikonKutusu,
                title: baslikAlani,
                iconColor: r.primary,
                collapsedIconColor: r.textMuted,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: r.surfaceAlt,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        detaylar.join('\n\n'),
                        style: TextStyle(
                          color: r.textMuted,
                          fontSize: 12,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _erisimMesafesi(JsonMap durak, String aciklama) {
    final r = _renk;
    if (durak['alan_icinde'] == true) {
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
          'Durak, seçilen yerin harita alanı içinde. '
          'Belirli binaya yürüyüş mesafesi hesaplanmadı.',
          style: TextStyle(fontSize: 12.5, color: r.textMuted),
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
        style: TextStyle(fontSize: 12.5, color: r.textMuted),
      ),
    );
  }

  Widget _binisSecenekleri(JsonMap secenek) {
    final r = _renk;
    final adaylar = _liste(secenek['uygun_binis_duraklari'])
        .whereType()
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

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Material(
        color: r.surfaceAlt.withValues(alpha: 0.65),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: r.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 2,
            ),
            childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            leading: Icon(Icons.alt_route_rounded, size: 19, color: r.primary),
            title: const Text(
              'Binebileceğin diğer duraklar',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
            ),
            subtitle: Text(
              aktarmali
                  ? 'Karttaki aktarma noktasına ulaşabilen duraklar.'
                  : 'Karttaki iniş durağına ulaşabilen duraklar.',
              style: TextStyle(fontSize: 12, color: r.textMuted),
            ),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: Text(
                  'Başlangıç alanına uyan duraklar listelenir. '
                  'Bir durak seçersen rota yeniden hesaplanır.',
                  style: TextStyle(fontSize: 12, color: r.textMuted),
                ),
              ),
              for (final d in adaylar)
                ListTile(
                  dense: true,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  leading: Icon(
                    Icons.location_on_outlined,
                    size: 19,
                    color: r.primary,
                  ),
                  title: Text(
                    _durakAdi(d),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle:
                      d['durak_kodu'].toString() ==
                              secili['durak_kodu']?.toString() &&
                          d['binis_sirasi'] == seciliSira
                      ? const Text('Kartta gösterilen biniş durağı')
                      : null,
                  trailing: const Icon(Icons.chevron_right, size: 19),
                  onTap: _yukleniyor || _konumAliniyor
                      ? null
                      : () => _durakSec(true, d),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _zamanAdimi({
    required IconData ikon,
    required Widget icerik,
    bool vurguluIkon = false,
    bool hatCizgisi = false,
    bool sonAdim = false,
  }) {
    final r = _renk;
    final rozetMetinRengi = widget.koyuMod
        ? const Color(0xFF042F2E)
        : Colors.white;

    return Stack(
      children: [
        if (!sonAdim)
          Positioned(
            left: hatCizgisi ? 15.5 : 16.0,
            top: 34,
            bottom: 4,
            child: Container(
              width: hatCizgisi ? 3 : 2,
              decoration: BoxDecoration(
                color: hatCizgisi
                    ? r.primary.withValues(alpha: 0.72)
                    : r.primary.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ),
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: sonAdim ? 32 : 44),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 34,
                child: Center(
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: vurguluIkon ? r.primary : r.primarySoft,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: vurguluIkon
                            ? r.primary
                            : r.primary.withValues(alpha: 0.18),
                      ),
                    ),
                    child: Icon(
                      ikon,
                      size: 16,
                      color: vurguluIkon ? rozetMetinRengi : r.primary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(top: 4, bottom: sonAdim ? 2 : 14),
                  child: icerik,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _bilgiRozeti({
    required String metin,
    IconData? ikon,
    bool vurgulu = false,
  }) {
    final r = _renk;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: vurgulu ? r.primarySoft : r.surfaceAlt,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: vurgulu ? r.primary.withValues(alpha: 0.3) : r.border,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (ikon != null) ...[
            Icon(ikon, size: 14, color: vurgulu ? r.primary : r.textMuted),
            const SizedBox(width: 5),
          ],
          Text(
            metin,
            style: TextStyle(
              color: vurgulu ? r.primary : r.textMain,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Widget _rotaKarti(JsonMap secenek) {
    final r = _renk;
    final sonucTuru = _sonuc?['sonuc_turu']?.toString();
    final ikiAktarmali =
        sonucTuru == 'iki_aktarma' || secenek['ucuncu_hat'] is Map;
    final tekAktarmali =
        !ikiAktarmali &&
        (sonucTuru == 'tek_aktarma' || secenek['birinci_hat'] is Map);
    final aktarmali = tekAktarmali || ikiAktarmali;

    final birinci = _nesne(secenek['birinci_hat']);
    final ikinci = _nesne(secenek['ikinci_hat']);
    final ucuncu = _nesne(secenek['ucuncu_hat']);

    final hamAktarmalar = _liste(secenek['aktarmalar']);
    final aktarmalar = hamAktarmalar.isNotEmpty
        ? hamAktarmalar
              .map((a) => _nesne(a))
              .where((a) => a.isNotEmpty)
              .toList()
        : (_nesne(secenek['aktarma']).isNotEmpty
              ? [_nesne(secenek['aktarma'])]
              : <JsonMap>[]);

    final etaplar = aktarmali
        ? <JsonMap>[birinci, ikinci, if (ikiAktarmali) ucuncu]
        : <JsonMap>[];

    final binis = _nesne(secenek['binis_duragi']);
    final inis = _nesne(secenek['inis_duragi']);

    final durakSayisi = aktarmali
        ? (secenek['toplam_durak_araligi'] as num?)?.toInt()
        : (secenek['durak_araligi'] as num?)?.toInt();

    final basYurume = (binis['mesafe_metre'] as num?)?.toDouble() ?? 0;
    final sonYurume = (inis['mesafe_metre'] as num?)?.toDouble() ?? 0;
    final aktarmaYurume = aktarmalar.fold<double>(
      0,
      (toplam, ak) =>
          toplam + ((ak['yaklasik_mesafe_metre'] as num?)?.toDouble() ?? 0),
    );
    final toplamYurumeMetre = (basYurume + sonYurume + aktarmaYurume).round();

    int? tahminiDakika;
    if (durakSayisi != null && durakSayisi > 0) {
      final otobusDk = (durakSayisi * 1.5).clamp(3, 180);
      final yurumeDk = (basYurume + sonYurume + aktarmaYurume) / 75.0;
      final aktarmaPayi = aktarmalar.length * 5.0;
      tahminiDakika = (otobusDk + yurumeDk + aktarmaPayi).round();
    }

    final uygunInisler = _liste(secenek['uygun_inis_duraklari'])
        .whereType()
        .map((d) => _nesne(d))
        .toList();

    final baslik = ikiAktarmali
        ? '${birinci['hat_kodu']} → ${ikinci['hat_kodu']} → ${ucuncu['hat_kodu']}'
        : tekAktarmali
        ? '${birinci['hat_kodu']} → ${ikinci['hat_kodu']}'
        : secenek['hat_kodu']?.toString() ?? 'Hat';

    final ilkHatKodu = aktarmali
        ? (birinci['hat_kodu']?.toString() ?? '')
        : (secenek['hat_kodu']?.toString() ?? '');

    final yolculukEtiketi = ikiAktarmali
        ? 'İki aktarmalı'
        : tekAktarmali
        ? 'Tek aktarmalı'
        : 'Aktarmasız';

    final rozetMetinRengi = widget.koyuMod
        ? const Color(0xFF042F2E)
        : Colors.white;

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

    Widget durakMetni(String onEk, dynamic deger) {
      final durak = _nesne(deger);
      final kod = durak['durak_kodu']?.toString();
      final hamAd = _durakAdi(durak);
      final gorunenAd =
          (kod != null &&
              kod.isNotEmpty &&
              (hamAd == 'DK$kod' || hamAd == 'Durak bilgisi yok'))
          ? 'Adı kayıtlı olmayan durak'
          : hamAd;

      return Text.rich(
        TextSpan(
          style: TextStyle(fontSize: 13.5, height: 1.35, color: r.textMain),
          children: [
            TextSpan(
              text: '$onEk ',
              style: TextStyle(color: r.textMuted, fontWeight: FontWeight.w500),
            ),
            TextSpan(
              text: gorunenAd,
              style: TextStyle(color: r.textMain, fontWeight: FontWeight.w700),
            ),
            if (kod != null && kod.isNotEmpty)
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Container(
                  margin: const EdgeInsets.only(left: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: r.surfaceAlt,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: r.border),
                  ),
                  child: Text(
                    kod,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: r.textMuted,
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    Widget hatBinisSatiri(String hatKodu, String yonMetni) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: r.primarySoft.withValues(alpha: widget.koyuMod ? 0.35 : 0.72),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: r.primary.withValues(alpha: 0.22)),
        ),
        child: Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
              decoration: BoxDecoration(
                color: r.primary,
                borderRadius: BorderRadius.circular(7),
              ),
              child: Text(
                hatKodu,
                style: TextStyle(
                  color: rozetMetinRengi,
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5,
                ),
              ),
            ),
            Text(
              'hattına bin',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
                color: r.textMain,
              ),
            ),
            if (yonMetni.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: r.surface.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: r.border),
                ),
                child: Text(
                  yonMetni,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: r.primary,
                  ),
                ),
              ),
          ],
        ),
      );
    }

    final adimlar = <Widget>[
      _zamanAdimi(
        ikon: Icons.directions_walk_rounded,
        icerik: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            durakMetni('Biniş durağına git:', binis),
            _erisimMesafesi(binis, 'Başlangıcın harita noktasından bu durağa'),
          ],
        ),
      ),
    ];

    if (!aktarmali) {
      adimlar.add(
        _zamanAdimi(
          ikon: Icons.directions_bus_rounded,
          vurguluIkon: true,
          hatCizgisi: true,
          icerik: hatBinisSatiri(baslik, _yon(secenek['yon'])),
        ),
      );
    } else {
      for (var i = 0; i < etaplar.length; i++) {
        final etap = etaplar[i];
        adimlar.add(
          _zamanAdimi(
            ikon: Icons.directions_bus_rounded,
            vurguluIkon: true,
            hatCizgisi: true,
            icerik: hatBinisSatiri(
              etap['hat_kodu']?.toString() ?? 'Hat',
              _yon(etap['yon']),
            ),
          ),
        );

        if (i < aktarmalar.length) {
          final ak = aktarmalar[i];
          final akNo = aktarmalar.length > 1 ? '${i + 1}. ' : '';
          final akMesafe = ak['yaklasik_mesafe_metre'];

          adimlar.add(
            _zamanAdimi(
              ikon: Icons.swap_horiz_rounded,
              icerik: durakMetni(
                '${akNo}Aktarma için in:',
                ak['inilecek_durak'],
              ),
            ),
          );

          adimlar.add(
            _zamanAdimi(
              ikon: Icons.directions_walk_rounded,
              icerik: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  durakMetni(
                    '${akNo}Sonraki biniş durağına git:',
                    ak['binilecek_durak'],
                  ),
                  if (akMesafe is num && akMesafe.isFinite && akMesafe >= 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text(
                        'Duraklar arası yaklaşık ${akMesafe.round()} m '
                        '(kuş uçuşu; yürüyüş yolu doğrulanmadı).',
                        style: TextStyle(fontSize: 12, color: r.textMuted),
                      ),
                    ),
                ],
              ),
            ),
          );
        }
      }
    }

    adimlar.add(
      _zamanAdimi(
        ikon: Icons.place_rounded,
        icerik: durakMetni('İniş durağında in:', inis),
      ),
    );

    adimlar.add(
      _zamanAdimi(
        ikon: Icons.flag_rounded,
        sonAdim: true,
        icerik: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'İniş durağından hedefe devam et.',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: r.textMain,
              ),
            ),
            _erisimMesafesi(inis, 'Bu duraktan hedefin harita noktasına'),
          ],
        ),
      ),
    );

    final sehirAdimlari = <SehirAdimi>[
      SehirAdimi(
        rozet: 'Yürü',
        baslik: '${_durakAdi(binis)} durağına yürü',
        altBaslik: tahminiDakika != null
            ? 'Toplam yolculuk yaklaşık $tahminiDakika dakika'
            : '$yolculukEtiketi yolculuk',
      ),
      if (!aktarmali)
        SehirAdimi(
          rozet: ilkHatKodu.isEmpty ? 'Hat' : ilkHatKodu,
          baslik: '${_durakAdi(binis)} durağından bin',
          altBaslik:
              '${_durakAdi(inis)} durağında in · ${_yon(secenek['yon'])}',
          vurgulu: true,
        )
      else
        for (var i = 0; i < etaplar.length; i++)
          SehirAdimi(
            rozet: etaplar[i]['hat_kodu']?.toString() ?? 'Hat',
            baslik: i == 0
                ? '${_durakAdi(binis)} durağından bin'
                : 'Aktarma: ${_durakAdi(aktarmalar[i - 1]['binilecek_durak'])} durağından bin',
            altBaslik: i < aktarmalar.length
                ? '${_durakAdi(aktarmalar[i]['inilecek_durak'])} durağında in · ${_yon(etaplar[i]['yon'])}'
                : '${_durakAdi(inis)} durağında in · ${_yon(etaplar[i]['yon'])}',
            vurgulu: i == 0,
          ),
      SehirAdimi(
        rozet: 'Var',
        baslik: '${_durakAdi(inis)} durağında in',
        altBaslik: 'Hedefine devam et.',
      ),
    ];

    final yurumeEtiketi = toplamYurumeMetre >= 1000
        ? '~${(toplamYurumeMetre / 1000).toStringAsFixed(1)} km'
        : '~$toplamYurumeMetre m';

    final sureKutusu = tahminiDakika == null
        ? null
        : Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: r.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: r.primary.withValues(alpha: 0.28)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '~$tahminiDakika dk',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: r.primary,
                    height: 1.05,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'tahmini',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: r.textMuted,
                  ),
                ),
              ],
            ),
          );

    final ozetRozetleri = Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _bilgiRozeti(
          metin: yolculukEtiketi,
          ikon: aktarmali ? Icons.swap_calls_rounded : Icons.east_rounded,
          vurgulu: true,
        ),
        if (durakSayisi != null && durakSayisi > 0)
          _bilgiRozeti(metin: '$durakSayisi durak', ikon: Icons.commit_rounded),
        if (toplamYurumeMetre > 0)
          _bilgiRozeti(
            metin: yurumeEtiketi,
            ikon: Icons.directions_walk_rounded,
          ),
        SonrakiSeferRozeti(
          hatKodu: aktarmali
              ? (birinci['hat_kodu']?.toString() ?? '')
              : (secenek['hat_kodu']?.toString() ?? ''),
          yon: aktarmali
              ? (birinci['yon']?.toString() ?? 'gidis')
              : (secenek['yon']?.toString() ?? 'gidis'),
        ),
      ],
    );

    final altButonStili = OutlinedButton.styleFrom(
      backgroundColor: r.surfaceAlt,
      foregroundColor: r.textMain,
      side: BorderSide(color: r.border),
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
    );

    return RepaintBoundary(
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: r.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: r.border),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0D0F172A),
              blurRadius: 18,
              offset: Offset(0, 6),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              decoration: BoxDecoration(
                color: r.primarySoft.withValues(
                  alpha: widget.koyuMod ? 0.22 : 0.42,
                ),
                border: Border(bottom: BorderSide(color: r.border)),
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final genis = constraints.maxWidth >= 500;

                  final otobus = OtobusCizimi(
                    hatMetni: baslik,
                    ledMetni: ilkHatKodu,
                    metinRengi: rozetMetinRengi,
                  );

                  if (genis) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        otobus,
                        const SizedBox(width: 14),
                        Expanded(child: ozetRozetleri),
                        if (sureKutusu != null) ...[
                          const SizedBox(width: 12),
                          sureKutusu,
                        ],
                      ],
                    );
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [otobus, const Spacer(), ?sureKutusu],
                      ),
                      const SizedBox(height: 10),
                      ozetRozetleri,
                    ],
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.tonalIcon(
                      icon: const Icon(Icons.view_in_ar_rounded),
                      label: const Text('3D önizlemeyi aç'),
                      onPressed: () => sehirSahnesiGoster(
                        context,
                        baslangicEtiketi:
                            _nesne(
                              _sonuc?['baslangic'],
                            )['anlasilan_yer']?.toString() ??
                            'Sen',
                        binisEtiketi: _durakAdi(binis),
                        hedefEtiketi:
                            _nesne(
                              _sonuc?['hedef'],
                            )['anlasilan_yer']?.toString() ??
                            _durakAdi(inis),
                        adimlar: sehirAdimlari,
                        koyuBaslasin: widget.koyuMod,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  ...adimlar,
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: r.surfaceAlt,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: r.border),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          size: 15.5,
                          color: r.textMuted,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Hat, yazdığın yerin önünden geçmeyebilir. '
                            'Gösterilen mesafeler kuş uçuşudur; yaya geçitleri, '
                            'girişler ve yol engelleri hesaplanmadı.',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: r.textMuted,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonalIcon(
                          style: FilledButton.styleFrom(
                            backgroundColor: r.primarySoft,
                            foregroundColor: r.primary,
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(Icons.map_outlined, size: 18),
                          label: const Text(
                            'Haritada göster',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => RotaHaritasi(
                                secenek: secenek,
                                baslangic: _nesne(_sonuc?['baslangic']),
                                hedef: _nesne(_sonuc?['hedef']),
                                genisletmeNotu: _sonuc?['genisletme_notu']
                                    ?.toString(),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: r.surfaceAlt,
                            foregroundColor: r.textMain,
                            side: BorderSide(color: r.border),
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: Icon(
                            Icons.schedule_rounded,
                            size: 18,
                            color: r.primary,
                          ),
                          label: const Text(
                            'Sefer saatleri',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          onPressed: () {
                            final hatListesi = aktarmali
                                ? etaplar
                                      .map(
                                        (e) => {
                                          'hat_kodu':
                                              e['hat_kodu']?.toString() ?? '',
                                          'yon':
                                              e['yon']?.toString() ?? 'gidis',
                                        },
                                      )
                                      .toList()
                                : [
                                    {
                                      'hat_kodu':
                                          secenek['hat_kodu']?.toString() ?? '',
                                      'yon':
                                          secenek['yon']?.toString() ?? 'gidis',
                                    },
                                  ];
                            seferSaatleriGoster(context, hatListesi);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: [
                      if (!aktarmali)
                        OutlinedButton.icon(
                          style: altButonStili,
                          icon: Icon(
                            Icons.list_alt_rounded,
                            size: 15.5,
                            color: r.primary,
                          ),
                          label: const Text('Tüm duraklar'),
                          onPressed: () => hatDuraklariGoster(
                            context,
                            hatKodu: secenek['hat_kodu']?.toString() ?? '',
                            baslangicYonu:
                                secenek['yon']?.toString() ?? 'gidis',
                          ),
                        )
                      else
                        for (final etap in etaplar)
                          OutlinedButton.icon(
                            style: altButonStili,
                            icon: Icon(
                              Icons.list_alt_rounded,
                              size: 15.5,
                              color: r.primary,
                            ),
                            label: Text('${etap['hat_kodu']} durakları'),
                            onPressed: () => hatDuraklariGoster(
                              context,
                              hatKodu: etap['hat_kodu']?.toString() ?? '',
                              baslangicYonu: etap['yon']?.toString() ?? 'gidis',
                            ),
                          ),
                      OutlinedButton.icon(
                        style: altButonStili,
                        icon: Icon(
                          Icons.copy_rounded,
                          size: 15.5,
                          color: r.primary,
                        ),
                        label: const Text('Özeti kopyala'),
                        onPressed: () {
                          final ozet = rotaOzetiOlustur(
                            secenek: secenek,
                            baslik: baslik,
                            aktarmali: aktarmali,
                            etaplar: etaplar,
                            aktarmalar: aktarmalar,
                            durakSayisi: durakSayisi,
                            tahminiDakika: tahminiDakika,
                            baslangicAdi: _nesne(
                              _sonuc?['baslangic'],
                            )['anlasilan_yer']?.toString(),
                            hedefAdi: _nesne(
                              _sonuc?['hedef'],
                            )['anlasilan_yer']?.toString(),
                          );
                          rotaOzetiKopyala(context, ozet);
                        },
                      ),
                    ],
                  ),
                  _binisSecenekleri(secenek),
                  if (uygunInisler.length > 1)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Material(
                        color: r.surfaceAlt.withValues(alpha: 0.65),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(color: r.border),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Theme(
                          data: Theme.of(
                            context,
                          ).copyWith(dividerColor: Colors.transparent),
                          child: ExpansionTile(
                            tilePadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 2,
                            ),
                            childrenPadding: const EdgeInsets.fromLTRB(
                              8,
                              0,
                              8,
                              8,
                            ),
                            leading: Icon(
                              Icons.pin_drop_outlined,
                              size: 19,
                              color: r.primary,
                            ),
                            title: const Text(
                              'Bu hatla ulaşılabilen hedef durakları',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13.5,
                              ),
                            ),
                            children: [
                              for (final d in uygunInisler)
                                ListTile(
                                  dense: true,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  leading: Icon(
                                    Icons.location_on_outlined,
                                    size: 19,
                                    color: r.primary,
                                  ),
                                  title: Text(
                                    durakEtiketi(d),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if (d['durak_kodu']?.toString() ==
                                          inis['durak_kodu']?.toString())
                                        const Text(
                                          'Kartta gösterilen iniş durağı',
                                        ),
                                      _erisimMesafesi(
                                        d,
                                        'Bu duraktan hedefin harita noktasına',
                                      ),
                                    ],
                                  ),
                                  trailing: const Icon(
                                    Icons.chevron_right,
                                    size: 19,
                                  ),
                                  onTap: _yukleniyor || _konumAliniyor
                                      ? null
                                      : () => _durakSec(false, d),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = _renk;

    final liste = _liste(_sonuc?['secenekler']);
    final kayitliSayisi = _favoriRotalar.length + _sonAramalar.length;

    final anaSecenekler = _sirala(
      liste
          .where(
            (s) =>
                _nesne(_nesne(s)['binis_duragi'])['baska_binis_duragi'] != true,
          )
          .toList(),
    );

    final digerBinisler = _sirala(
      liste
          .where(
            (s) =>
                _nesne(_nesne(s)['binis_duragi'])['baska_binis_duragi'] == true,
          )
          .toList(),
    );

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 82,
        elevation: 0,
        scrolledUnderElevation: 0,
        automaticallyImplyLeading: false,
        titleSpacing: 0,
        backgroundColor: const Color(0xFF09192C),
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF09192C), Color(0xFF153D67)],
            ),
          ),
        ),
        title: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: const Color(0xFF2BC9C8),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(
                      Icons.directions_bus_filled_rounded,
                      color: Color(0xFF09192C),
                      size: 25,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Akıllı Ulaşım Asistanı',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            const Icon(
                              Icons.location_on_rounded,
                              size: 13,
                              color: Color(0xFF2BC9C8),
                            ),
                            const SizedBox(width: 3),
                            Expanded(
                              child: Text(
                                'Malatya rota asistanın',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.72),
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                const SizedBox(width: 6),
                  Tooltip(
                    message: 'Yakınımdaki duraklar',
                    child: Material(
                      color: Colors.white.withValues(alpha: 0.10),
                      shape: StadiumBorder(
                        side: BorderSide(
                          color: const Color(0xFF2BC9C8).withValues(alpha: 0.38),
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: _yukleniyor || _konumAliniyor
                            ? null
                            : _yakinDuraklariGoster,
                        customBorder: const StadiumBorder(),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: MediaQuery.of(context).size.width >= 540
                                ? 12
                                : 10,
                            vertical: 9,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.directions_bus_outlined,
                                color: Color(0xFF2BC9C8),
                                size: 18,
                              ),
                              if (MediaQuery.of(context).size.width >= 540) ...[
                                const SizedBox(width: 6),
                                const Text(
                                  'Duraklar',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (widget.onTemaDegistir != null) ...[
                    const SizedBox(width: 8),
                    Tooltip(
                      message: widget.koyuMod ? 'Açık mod' : 'Koyu mod',
                      child: Material(
                        color: Colors.white.withValues(alpha: 0.10),
                        shape: CircleBorder(
                          side: BorderSide(
                            color: const Color(
                              0xFF2BC9C8,
                            ).withValues(alpha: 0.35),
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: widget.onTemaDegistir,
                          customBorder: const CircleBorder(),
                          child: SizedBox(
                            width: 40,
                            height: 40,
                            child: Icon(
                              widget.koyuMod
                                  ? Icons.light_mode_rounded
                                  : Icons.dark_mode_rounded,
                              color: Colors.white,
                              size: 19,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(width: 8),
                  _KayitliRotalarDugmesi(
                    adet: kayitliSayisi,
                    genis: MediaQuery.of(context).size.width >= 440,
                    onTap: _kayitliRotalariAc,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      body: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 44,
            child: IgnorePointer(
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF09192C), Color(0xFF153D67)],
                  ),
                  borderRadius: BorderRadius.vertical(
                    bottom: Radius.circular(28),
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: r.surface,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: r.border),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x1609192C),
                            blurRadius: 24,
                            offset: Offset(0, 10),
                          ),
                        ],
                      ),
                      child: Form(
                        key: _form,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const YolculukBasligi(),
                                      Text(
                                        'Yer veya durak adını yaz. '
                                        'Tam adres bilmen gerekmiyor.',
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: r.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (!_tekSatirModu &&
                                    _baslangic.text.trim().isNotEmpty &&
                                    _hedef.text.trim().isNotEmpty) ...[
                                  const SizedBox(width: 8),
                                  Builder(
                                    builder: (context) {
                                      final favoriMi = _favoriRotalar.any(
                                        (item) => item.ayniMi(
                                          KayitliRota(
                                            baslangic: _baslangic.text.trim(),
                                            hedef: _hedef.text.trim(),
                                          ),
                                        ),
                                      );
                                      return FilledButton.tonalIcon(
                                        onPressed: _yukleniyor || _konumAliniyor
                                            ? null
                                            : _mevcutRotayiFavoriYap,
                                        style: FilledButton.styleFrom(
                                          backgroundColor: favoriMi
                                              ? Colors.amber.shade900
                                                    .withValues(alpha: 0.18)
                                              : r.primarySoft,
                                          foregroundColor: favoriMi
                                              ? Colors.amber.shade400
                                              : r.primary,
                                          visualDensity: VisualDensity.compact,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 6,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                          ),
                                        ),
                                        icon: Icon(
                                          favoriMi
                                              ? Icons.star_rounded
                                              : Icons.star_border_rounded,
                                          size: 17,
                                          color: favoriMi
                                              ? Colors.amber.shade500
                                              : r.primary,
                                        ),
                                        label: Text(
                                          favoriMi
                                              ? 'Favorilerde kayıtlı'
                                              : 'Favorilere ekle',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 12),
                            _kisayolCubugu(),
                            SegmentedButton<bool>(
                              segments: const [
                                ButtonSegment<bool>(
                                  value: false,
                                  label: Text('Klasik Arama'),
                                  icon: Icon(Icons.alt_route_rounded, size: 16),
                                ),
                                ButtonSegment<bool>(
                                  value: true,
                                  label: Text('Tek Satır (Akıllı)'),
                                  icon: Icon(
                                    Icons.auto_awesome_rounded,
                                    size: 16,
                                  ),
                                ),
                              ],
                              selected: {_tekSatirModu},
                              onSelectionChanged: _yukleniyor || _konumAliniyor
                                  ? null
                                  : (secim) {
                                      setState(() {
                                        _tekSatirModu = secim.first;
                                        _sonuc = null;
                                        _mesaj = null;
                                      });
                                    },
                              style: ButtonStyle(
                                visualDensity: VisualDensity.compact,
                                backgroundColor:
                                    WidgetStateProperty.resolveWith(
                                      (states) =>
                                          states.contains(WidgetState.selected)
                                          ? r.primarySoft
                                          : Colors.transparent,
                                    ),
                                foregroundColor:
                                    WidgetStateProperty.resolveWith(
                                      (states) =>
                                          states.contains(WidgetState.selected)
                                          ? r.primary
                                          : r.textMuted,
                                    ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            if (_tekSatirModu) ...[
                              TextFormField(
                                controller: _dogalDil,
                                enabled: !_yukleniyor && !_konumAliniyor,
                                textInputAction: TextInputAction.search,
                                minLines: 1,
                                maxLines: 3,
                                onFieldSubmitted: (_) => _rotaAra(),
                                onChanged: (_) => setState(() {
                                  _sonuc = null;
                                  _mesaj = null;
                                }),
                                decoration: InputDecoration(
                                  labelText: 'Yolculuk sorusu',
                                  hintText:
                                      "Örn: Hilal Park'tan hastaneye nasıl giderim?",
                                  prefixIcon: const Icon(
                                    Icons.chat_bubble_outline_rounded,
                                  ),
                                  suffixIcon: SesliKomutDugmesi(
                                    controller: _dogalDil,
                                    enabled: !_yukleniyor && !_konumAliniyor,
                                    onMetinAlindi: () {
                                      setState(() {
                                        _sonuc = null;
                                        _mesaj = null;
                                      });
                                    },
                                  ),
                                ),
                                validator: (v) => v == null || v.trim().isEmpty
                                    ? 'Gitmek istediğin yerleri tek cümlede yaz.'
                                    : null,
                              ),
                            ] else ...[
                              _birlesikRotaKutusu(),
                              const SizedBox(height: 10),
                              _yardimciAraclar(),
                            ],
                            const SizedBox(height: 14),
                            _rotaBulButonu(),
                          ],
                        ),
                      ),
                    ),
                    if (_yukleniyor || (_aramaCubuguAcik && _sonuc != null))
                      RotaAramaCubugu(
                        tamamlandi: !_yukleniyor,
                        baslik: !_sahneGoster
                            ? 'Seçilen durağa göre rota güncelleniyor…'
                            : _tekSatirModu
                            ? 'En uygun hat aranıyor…'
                            : '${_hedef.text.trim().isEmpty ? "Hedef" : _hedef.text.trim()} için en uygun hat aranıyor…',
                        onTamamlandi: () {
                          if (mounted && !_yukleniyor) {
                            setState(() => _aramaCubuguAcik = false);
                          }
                        },
                      ),
                    if (_yukleniyor && _sahneGoster) ...[
                      const SizedBox(height: 12),
                      HareketliSehirSahnesi(
                        baslangicEtiketi: _tekSatirModu
                            ? 'Sen'
                            : (_baslangic.text.trim().isEmpty
                                  ? 'Sen'
                                  : _baslangic.text.trim()),
                        hedefEtiketi: _tekSatirModu
                            ? 'Hedef'
                            : (_hedef.text.trim().isEmpty
                                  ? 'Hedef'
                                  : _hedef.text.trim()),
                        koyuBaslasin: true,
                      ),
                    ],
                    if (_mesaj != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: r.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: r.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.info_outline_rounded,
                                  size: 18,
                                  color: r.primary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _mesaj!,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: r.textMain,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (_mesaj!.contains(
                                  'Harita kaynağında uygun konum bulunamadı',
                                ) ||
                                _mesaj!.contains('Konum bulunamadı')) ...[
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  if (_mesaj!.startsWith('Başlangıç:'))
                                    OutlinedButton.icon(
                                      onPressed: _yukleniyor || _konumAliniyor
                                          ? null
                                          : _haritadanBaslangicSec,
                                      icon: Icon(
                                        Icons.map_outlined,
                                        size: 17,
                                        color: r.primary,
                                      ),
                                      label: const Text(
                                        'Başlangıcı haritadan işaretle',
                                      ),
                                    ),
                                  if (_mesaj!.startsWith('Hedef:'))
                                    OutlinedButton.icon(
                                      onPressed: _yukleniyor || _konumAliniyor
                                          ? null
                                          : _haritadanHedefSec,
                                      icon: Icon(
                                        Icons.map_outlined,
                                        size: 17,
                                        color: r.primary,
                                      ),
                                      label: const Text(
                                        'Hedefi haritadan işaretle',
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    if (_sonuc != null) ...[
                      _anlasilanKonum('baslangic', 'Anlaşılan başlangıç'),
                      _anlasilanKonum('hedef', 'Anlaşılan hedef'),
                    ],
                    const SizedBox(height: 10),
                    if (anaSecenekler.length > 1 || digerBinisler.length > 1)
                      _siralamaCubugu(),
                    ...anaSecenekler.map((s) => _rotaKarti(_nesne(s))),
                    if (anaSecenekler.isEmpty && digerBinisler.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          'Yer adıyla eşleşen biniş duraklarından seçenek '
                          'bulunamadı. Diğer biniş duraklarını aşağıdan '
                          'inceleyebilirsin.',
                          style: TextStyle(color: r.textMuted),
                        ),
                      ),
                    if (digerBinisler.isNotEmpty)
                      Card(
                        margin: EdgeInsets.zero,
                        color: r.surface,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                          side: BorderSide(color: r.border),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: ExpansionTile(
                          shape: const Border(),
                          collapsedShape: const Border(),
                          title: const Text(
                            'Başka duraktan binilen seçenekler',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            'Başlangıç yeriyle aynı adı taşımayan bir durağa '
                            'gitmeyi gerektirir. Yürüyüş yolu doğrulanmadı.',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: r.textMuted,
                            ),
                          ),
                          childrenPadding: const EdgeInsets.fromLTRB(
                            14,
                            0,
                            14,
                            14,
                          ),
                          children: [
                            ...digerBinisler.map((s) => _rotaKarti(_nesne(s))),
                          ],
                        ),
                      ),
                    if (liste.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          'Harita alanı veya noktası, özellikle '
                          'geniş yerlerde gitmek istediğin binayı '
                          'kesin olarak belirtmez. Belirli bir bina '
                          'veya fakülte için adını açıkça yaz.\n\n'
                          'Sefer saatlerinin aktarmaya uygunluğu '
                          'hesaplanmaz. Listelenen seçenekler '
                          'en hızlı rota garantisi vermez.',
                          style: TextStyle(fontSize: 12.5, color: r.textMuted),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _YakinDurakSatiri extends StatefulWidget {
  const _YakinDurakSatiri({
    required this.durak,
    required this.hatlariGetir,
    required this.onSec,
  });

  final JsonMap durak;
  final void Function(bool baslangic) onSec;
  final Future<JsonMap> Function(String) hatlariGetir;

  @override
  State<_YakinDurakSatiri> createState() => _YakinDurakSatiriState();
}

class _YakinDurakSatiriState extends State<_YakinDurakSatiri> {
  Future<JsonMap>? _hatIstegi;

  @override
  Widget build(BuildContext context) {
    final kod = widget.durak['durak_kodu']?.toString() ?? '';
    final ad = widget.durak['durak_adi']?.toString() ?? 'Durak';
    final mesafe = widget.durak['mesafe_metre'];

    final mesafeMetni = mesafe is num
        ? '${mesafe.round()} m kuş uçuşu'
        : 'Mesafe bilinmiyor';

    return ExpansionTile(
      title: Text(ad),
      subtitle: Text('$kod · $mesafeMetni'),
      onExpansionChanged: (acik) {
        if (acik && _hatIstegi == null && kod.isNotEmpty) {
          setState(() {
            _hatIstegi = widget.hatlariGetir(kod);
          });
        }
      },
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          alignment: WrapAlignment.center,
          children: [
            TextButton(
              onPressed: () => widget.onSec(true),
              child: const Text('Başlangıç seç'),
            ),
            TextButton(
              onPressed: () => widget.onSec(false),
              child: const Text('Hedef seç'),
            ),
          ],
        ),
        if (_hatIstegi != null)
          FutureBuilder<JsonMap>(
            future: _hatIstegi,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Padding(
                  padding: EdgeInsets.all(12),
                  child: CircularProgressIndicator(),
                );
              }

              if (snapshot.hasError || !snapshot.hasData) {
                return const ListTile(title: Text('Hatlar alınamadı.'));
              }

              final hamHatlar = snapshot.data!['hatlar'];

              if (hamHatlar is! List) {
                return const ListTile(title: Text('Hat bilgisi okunamadı.'));
              }

              final hatlar =
                  hamHatlar
                      .whereType()
                      .map((h) => h['hat_kodu']?.toString() ?? '')
                      .where((kod) => kod.isNotEmpty)
                      .toSet()
                      .toList()
                    ..sort();

              if (hatlar.isEmpty) {
                return const ListTile(
                  title: Text('Bu durak için kayıtlı hat bulunamadı.'),
                );
              }

              return Padding(
                padding: const EdgeInsets.all(12),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [for (final hat in hatlar) Chip(label: Text(hat))],
                ),
              );
            },
          ),
      ],
    );
  }
}

class _KayitliRotalarDugmesi extends StatefulWidget {
  const _KayitliRotalarDugmesi({
    required this.adet,
    required this.genis,
    required this.onTap,
  });

  final int adet;
  final bool genis;
  final VoidCallback onTap;

  @override
  State<_KayitliRotalarDugmesi> createState() => _KayitliRotalarDugmesiState();
}

class _KayitliRotalarDugmesiState extends State<_KayitliRotalarDugmesi> {
  bool _uzerinde = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Favoriler ve son aramalar',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _uzerinde = true),
        onExit: (_) => setState(() => _uzerinde = false),
        child: AnimatedScale(
          scale: _uzerinde ? 1.03 : 1.0,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.all(1.3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  const Color(0xFF2BC9C8).withValues(alpha: _uzerinde ? 0.95 : 0.72),
                  const Color(0xFF38BDF8).withValues(alpha: _uzerinde ? 0.85 : 0.42),
                  Colors.white.withValues(alpha: _uzerinde ? 0.45 : 0.18),
                ],
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF2BC9C8).withValues(alpha: _uzerinde ? 0.34 : 0.16),
                  blurRadius: _uzerinde ? 18 : 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(999),
              clipBehavior: Clip.antiAlias,
              child: Ink(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      _uzerinde
                          ? const Color(0xFF163A63)
                          : const Color(0xFF102A4A),
                      _uzerinde
                          ? const Color(0xFF0E2947)
                          : const Color(0xFF0B1F38),
                    ],
                  ),
                ),
                child: InkWell(
                  onTap: widget.onTap,
                  borderRadius: BorderRadius.circular(999),
                  splashColor: const Color(0xFF2BC9C8).withValues(alpha: 0.22),
                  highlightColor: Colors.white.withValues(alpha: 0.06),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      5,
                      5,
                      widget.adet > 0 ? 7 : 12,
                      5,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Color(0xFF2BC9C8), Color(0xFF38BDF8)],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Color(0x552BC9C8),
                                blurRadius: 8,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.bookmarks_rounded,
                            color: Color(0xFF071629),
                            size: 15.5,
                          ),
                        ),
                        if (widget.genis) ...[
                          const SizedBox(width: 9),
                          const Text(
                            'Kayıtlı rotalar',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.15,
                            ),
                          ),
                        ],
                        if (widget.adet > 0) ...[
                          const SizedBox(width: 9),
                          Container(
                            constraints: const BoxConstraints(minWidth: 24),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF2BC9C8).withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: const Color(0xFF2BC9C8).withValues(alpha: 0.55),
                              ),
                            ),
                            child: Text(
                              '${widget.adet}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Color(0xFF7DF9F8),
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}