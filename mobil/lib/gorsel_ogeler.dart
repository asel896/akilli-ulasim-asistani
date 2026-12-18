import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

bool _animasyonlarKapaliMi(BuildContext context) {
  if (MediaQuery.disableAnimationsOf(context)) return true;
  var testModu = false;
  assert(() {
    testModu = WidgetsBinding.instance.runtimeType.toString().contains('Test');
    return true;
  }());
  return testModu;
}

/// "Yolculuk nereye?" başlığı ve altında durak noktalı, akışlı mini güzergâh çizgisi.
class YolculukBasligi extends StatefulWidget {
  const YolculukBasligi({super.key});

  @override
  State<YolculukBasligi> createState() => _YolculukBasligiState();
}

class _YolculukBasligiState extends State<YolculukBasligi>
    with SingleTickerProviderStateMixin {
  late final AnimationController _kontrolcu = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_animasyonlarKapaliMi(context)) {
      _kontrolcu.stop();
      _kontrolcu.value = 0.45;
    } else if (!_kontrolcu.isAnimating) {
      _kontrolcu.repeat();
    }
  }

  @override
  void dispose() {
    _kontrolcu.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final renkler = Theme.of(context).colorScheme;
    final koyuTema = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              style: TextStyle(
                fontSize: 25,
                height: 1.15,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                color: renkler.onSurface,
              ),
              children: [
                const TextSpan(text: 'Yolculuk '),
                TextSpan(
                  text: 'nereye?',
                  style: TextStyle(color: renkler.primary),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          RepaintBoundary(
            child: SizedBox(
              width: double.infinity,
              height: 22,
              child: CustomPaint(
                painter: _BaslikCizgiRessami(
                  animasyon: _kontrolcu,
                  anaRenk: renkler.primary,
                  yuzeyRenk: renkler.surface,
                  koyuTema: koyuTema,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BaslikCizgiRessami extends CustomPainter {
  _BaslikCizgiRessami({
    required this.animasyon,
    required this.anaRenk,
    required this.yuzeyRenk,
    required this.koyuTema,
  }) : super(repaint: animasyon);

  final Animation<double> animasyon;
  final Color anaRenk;
  final Color yuzeyRenk;
  final bool koyuTema;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    if (w <= 36) return;

    final cy = size.height / 2;
    const basX = 11.0;
    final sonX = w - 11.0;
    final mesafe = sonX - basX;

    final t = animasyon.value;
    final yolIlerleme = Curves.easeInOutCubic.transform(
      (t / 0.82).clamp(0.0, 1.0),
    );
    final girisOpak = (t / 0.08).clamp(0.0, 1.0);
    final cikisOpak = t > 0.88 ? ((1.0 - t) / 0.12).clamp(0.0, 1.0) : 1.0;
    final opak = girisOpak * cikisOpak;
    final aktifX = basX + mesafe * yolIlerleme;

    // 1) Arka plan ray çizgisi
    final rayRengi = anaRenk.withValues(alpha: koyuTema ? 0.22 : 0.16);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(basX, cy - 1.5, sonX, cy + 1.5),
        const Radius.circular(999),
      ),
      Paint()..color = rayRengi,
    );

    // 2) Aracın arkasında yumuşak geçişli aktif hat izi
    if (aktifX > basX + 1 && opak > 0.01) {
      final izRect = Rect.fromLTRB(basX, cy - 1.75, aktifX, cy + 1.75);
      canvas.drawRRect(
        RRect.fromRectAndRadius(izRect, const Radius.circular(999)),
        Paint()
          ..shader = LinearGradient(
            colors: [
              anaRenk.withValues(alpha: 0.18 * opak),
              anaRenk.withValues(alpha: 0.85 * opak),
            ],
          ).createShader(izRect),
      );
    }

    // 3) Ara durak noktaları (araç geçtikçe yanar)
    for (final oran in const [0.34, 0.68]) {
      final dx = basX + mesafe * oran;
      final gecildi = yolIlerleme >= oran && opak > 0.05;
      canvas.drawCircle(Offset(dx, cy), 3.6, Paint()..color = yuzeyRenk);
      canvas.drawCircle(
        Offset(dx, cy),
        3.0,
        Paint()
          ..color = gecildi
              ? anaRenk.withValues(alpha: 0.9 * opak)
              : anaRenk.withValues(alpha: koyuTema ? 0.35 : 0.28)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }

    // 4) Sol başlangıç halkası
    canvas.drawCircle(Offset(basX, cy), 4.6, Paint()..color = yuzeyRenk);
    canvas.drawCircle(
      Offset(basX, cy),
      4.2,
      Paint()
        ..color = anaRenk.withValues(alpha: 0.75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    // 5) Sağ hedef noktası + varış halkası
    if (t >= 0.76 && t <= 0.96) {
      final pulseT = ((t - 0.76) / 0.20).clamp(0.0, 1.0);
      canvas.drawCircle(
        Offset(sonX, cy),
        4.8 + pulseT * 5.2,
        Paint()
          ..color = anaRenk.withValues(alpha: (1.0 - pulseT) * 0.35)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }
    canvas.drawCircle(
      Offset(sonX, cy),
      6.8,
      Paint()..color = anaRenk.withValues(alpha: koyuTema ? 0.20 : 0.13),
    );
    canvas.drawCircle(Offset(sonX, cy), 4.2, Paint()..color = anaRenk);

    // 6) Hareketli mini otobüs kapsülü
    if (opak > 0.01) {
      final kapsul = RRect.fromLTRBAndCorners(
        aktifX - 10.0,
        cy - 5.2,
        aktifX + 10.0,
        cy + 5.2,
        topLeft: const Radius.circular(3.5),
        topRight: const Radius.circular(5.2),
        bottomLeft: const Radius.circular(3.0),
        bottomRight: const Radius.circular(3.0),
      );

      // Çizgiden net ayrılması için ince yüzey çerçevesi
      canvas.drawRRect(
        kapsul.inflate(1.4),
        Paint()..color = yuzeyRenk.withValues(alpha: 0.92 * opak),
      );
      canvas.drawRRect(
        kapsul,
        Paint()..color = anaRenk.withValues(alpha: opak),
      );

      // Minik camlar
      final camBoya = Paint()..color = yuzeyRenk.withValues(alpha: 0.88 * opak);
      canvas.drawRRect(
        RRect.fromLTRBR(
          aktifX - 6.8,
          cy - 2.6,
          aktifX - 2.6,
          cy + 0.8,
          const Radius.circular(1.0),
        ),
        camBoya,
      );
      canvas.drawRRect(
        RRect.fromLTRBR(
          aktifX - 1.2,
          cy - 2.6,
          aktifX + 3.0,
          cy + 0.8,
          const Radius.circular(1.0),
        ),
        camBoya,
      );
      canvas.drawRRect(
        RRect.fromLTRBR(
          aktifX + 4.4,
          cy - 2.6,
          aktifX + 7.8,
          cy + 1.0,
          const Radius.circular(1.2),
        ),
        camBoya,
      );

      // Ön far noktası
      canvas.drawCircle(
        Offset(aktifX + 8.4, cy + 2.6),
        1.1,
        Paint()..color = const Color(0xFFFFE58F).withValues(alpha: opak),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BaslikCizgiRessami oldDelegate) =>
      oldDelegate.anaRenk != anaRenk ||
      oldDelegate.yuzeyRenk != yuzeyRenk ||
      oldDelegate.koyuTema != koyuTema;
}

/// Hat numarasını gövdesinde ve LED tabelasında gösteren kompakt, animasyonlu otobüs.
class OtobusCizimi extends StatefulWidget {
  const OtobusCizimi({
    super.key,
    this.hatMetni,
    this.ledMetni,
    this.metinRengi,
  });

  final String? hatMetni;
  final String? ledMetni;
  final Color? metinRengi;

  @override
  State<OtobusCizimi> createState() => _OtobusCizimiState();
}

class _OtobusCizimiState extends State<OtobusCizimi>
    with TickerProviderStateMixin {
  late final AnimationController _dongu = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  late final AnimationController _giris = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  );
  late final CurvedAnimation _girisEgrisi = CurvedAnimation(
    parent: _giris,
    curve: Curves.easeOutCubic,
  );
  late final Animation<Offset> _girisKayma = Tween<Offset>(
    begin: const Offset(-0.22, 0),
    end: Offset.zero,
  ).animate(_girisEgrisi);

  TextPainter? _ledPainter;
  String _sonLedMetni = '';

  String _aktifLedMetni() {
    final yazi = widget.hatMetni?.trim() ?? '';
    final ham = (widget.ledMetni?.trim().isNotEmpty == true)
        ? widget.ledMetni!.trim()
        : yazi.split('→').first.trim();
    return ham.length > 5 ? ham.substring(0, 5) : ham;
  }

  void _ledPainterGuncelle() {
    final yeni = _aktifLedMetni();
    if (yeni == _sonLedMetni && (_ledPainter != null || yeni.isEmpty)) return;
    _sonLedMetni = yeni;
    _ledPainter?.dispose();
    if (yeni.isEmpty) {
      _ledPainter = null;
      return;
    }
    _ledPainter = TextPainter(
      text: TextSpan(
        text: yeni,
        style: const TextStyle(
          fontSize: 7.4,
          fontWeight: FontWeight.w800,
          color: Color(0xFFFFC14D),
          letterSpacing: 0.2,
        ),
      ),
      maxLines: 1,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 30);
  }

  @override
  void initState() {
    super.initState();
    _ledPainterGuncelle();
  }

  @override
  void didUpdateWidget(covariant OtobusCizimi oldWidget) {
    super.didUpdateWidget(oldWidget);
    _ledPainterGuncelle();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_animasyonlarKapaliMi(context)) {
      _dongu.stop();
      _dongu.value = 0;
      _giris.stop();
      _giris.value = 1;
    } else {
      if (!_dongu.isAnimating) _dongu.repeat();
      if (_giris.value == 0 && !_giris.isAnimating) _giris.forward();
    }
  }

  @override
  void dispose() {
    _girisEgrisi.dispose();
    _dongu.dispose();
    _giris.dispose();
    _ledPainter?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final renkler = Theme.of(context).colorScheme;
    final koyuTema = Theme.of(context).brightness == Brightness.dark;
    final yazi = widget.hatMetni?.trim() ?? '';
    final yaziRengi =
        widget.metinRengi ??
        (koyuTema ? const Color(0xFF042F2E) : Colors.white);

    final govdeUst = Color.lerp(
      renkler.primary,
      Colors.white,
      koyuTema ? 0.14 : 0.18,
    )!;
    final govdeAlt = Color.lerp(renkler.primary, Colors.black, 0.12)!;
    final seritRenk = Color.lerp(renkler.primary, Colors.black, 0.34)!;
    final yolRenk = renkler.onSurface.withValues(alpha: koyuTema ? 0.24 : 0.18);

    final icerik = yazi.isEmpty
        ? const SizedBox(width: 168, height: 74)
        : ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 136, maxWidth: 218),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 31.5, 14, 26.5),
              child: Text(
                yazi,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 16 / 12.5,
                  fontWeight: FontWeight.w800,
                  color: yaziRengi,
                  letterSpacing: 0.2,
                ),
              ),
            ),
          );

    final otobus = RepaintBoundary(
      child: FadeTransition(
        opacity: _girisEgrisi,
        child: SlideTransition(
          position: _girisKayma,
          child: CustomPaint(
            painter: _OtobusRessami(
              dongu: _dongu,
              govdeUst: govdeUst,
              govdeAlt: govdeAlt,
              seritRenk: seritRenk,
              yolRenk: yolRenk,
              ledPainter: _ledPainter,
              yaziVar: yazi.isNotEmpty,
            ),
            child: icerik,
          ),
        ),
      ),
    );

    return yazi.isEmpty ? Center(child: otobus) : otobus;
  }
}

class _OtobusRessami extends CustomPainter {
  _OtobusRessami({
    required this.dongu,
    required this.govdeUst,
    required this.govdeAlt,
    required this.seritRenk,
    required this.yolRenk,
    required this.ledPainter,
    required this.yaziVar,
  }) : super(repaint: dongu);

  final Animation<double> dongu;
  final Color govdeUst;
  final Color govdeAlt;
  final Color seritRenk;
  final Color yolRenk;
  final TextPainter? ledPainter;
  final bool yaziVar;

  @override
  void paint(Canvas canvas, Size size) {
    final hareket = dongu.value;
    final zipla = math.sin(hareket * 2 * math.pi) * 0.75;
    final w = size.width;
    final boya = Paint();

    // Akan kesik yol çizgisi (clip olmadan)
    final yolPaint = Paint()
      ..color = yolRenk
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    const cizgiBoy = 10.0;
    const bosluk = 8.0;
    const periyot = cizgiBoy + bosluk;
    final kayma = hareket * periyot;

    for (var x = -kayma; x < w - 4; x += periyot) {
      final x1 = math.max(4.0, x);
      final x2 = math.min(w - 4.0, x + cizgiBoy);
      if (x2 > x1) {
        canvas.drawLine(Offset(x1, 71.0), Offset(x2, 71.0), yolPaint);
      }
    }

    // Zemin gölgesi
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w / 2, 66.2),
        width: math.max(40, w - 12),
        height: 4.5,
      ),
      boya..color = Colors.black.withValues(alpha: 0.22),
    );

    // Tavan klima ünitesi
    final tavanG = (w * 0.42).clamp(32.0, 80.0);
    canvas.drawRRect(
      RRect.fromLTRBR(
        16,
        2.5 + zipla,
        16 + tavanG,
        6.2 + zipla,
        const Radius.circular(2),
      ),
      boya..color = const Color(0xFF77819A),
    );

    // Otobüs gövdesi (dikey degrade)
    final govdeRect = RRect.fromLTRBAndCorners(
      3,
      5.5 + zipla,
      w - 3,
      55.5 + zipla,
      topLeft: const Radius.circular(9),
      topRight: const Radius.circular(15),
      bottomLeft: const Radius.circular(6),
      bottomRight: const Radius.circular(6),
    );
    canvas.drawRRect(
      govdeRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [govdeUst, govdeAlt],
        ).createShader(govdeRect.outerRect),
    );

    // Alt gövde şeridi
    canvas.drawRRect(
      RRect.fromLTRBR(
        3.5,
        49.0 + zipla,
        w - 3.5,
        52.0 + zipla,
        const Radius.circular(1.5),
      ),
      boya..color = seritRenk,
    );

    // Stop lambası (sol) ve far (sağ)
    canvas.drawRRect(
      RRect.fromLTRBR(
        3,
        44.5 + zipla,
        6.2,
        50.5 + zipla,
        const Radius.circular(1.5),
      ),
      boya..color = const Color(0xFFEF4444),
    );
    canvas.drawRRect(
      RRect.fromLTRBR(
        w - 6.8,
        44.5 + zipla,
        w - 3.0,
        50.5 + zipla,
        const Radius.circular(1.5),
      ),
      boya..color = const Color(0xFFFFF6D5),
    );

    final camBoya = Paint()..color = const Color(0xFF0C1426);
    final parlamaBoya = Paint()
      ..color = const Color(0xFFD8E7FF).withValues(alpha: 0.22)
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;

    void camCiz(double x, double y, double cw, double ch) {
      canvas.drawRRect(
        RRect.fromLTRBR(x, y, x + cw, y + ch, const Radius.circular(2.5)),
        camBoya,
      );
      canvas.drawLine(
        Offset(x + cw * 0.64, y + 2.0),
        Offset(x + cw * 0.36, y + ch - 2.0),
        parlamaBoya,
      );
    }

    final kapiSinir = Paint()
      ..color = const Color(0xFF8C99B5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;

    void kapiCiz(double x, double y, double kw, double kh) {
      final kRect = RRect.fromLTRBR(
        x,
        y,
        x + kw,
        y + kh,
        const Radius.circular(2),
      );
      canvas.drawRRect(kRect, camBoya);
      canvas.drawRRect(kRect, kapiSinir);
      canvas.drawLine(
        Offset(x + kw / 2, y),
        Offset(x + kw / 2, y + kh),
        kapiSinir,
      );
    }

    // Ön cam (sağda)
    const onCamG = 19.0;
    final onCamX = w - 7.5 - onCamG;
    camCiz(onCamX, 16.5 + zipla, onCamG, 13.0);

    // Yan camlar ve çift kapı
    const basX = 9.0;
    const kapiG = 14.0;
    final kapiX = onCamX - kapiG - 4.0;
    kapiCiz(kapiX, 16.5 + zipla, kapiG, yaziVar ? 13.8 : 34.5);

    final alan = (kapiX - 4.0) - basX;
    if (alan > 14) {
      const gap = 4.0;
      final adet = ((alan + gap) / 24.0).floor().clamp(2, 4);
      final genislik = (alan - (adet - 1) * gap) / adet;
      for (var i = 0; i < adet; i++) {
        final x = basX + i * (genislik + gap);
        camCiz(x, 16.5 + zipla, genislik, 13.0);
      }
    }

    // Sağ üst LED hat tabelası
    final tp = ledPainter;
    if (tp != null) {
      final ledKutu = RRect.fromLTRBR(
        w - 42,
        7.5 + zipla,
        w - 10,
        15.2 + zipla,
        const Radius.circular(2),
      );
      canvas.drawRRect(ledKutu, boya..color = const Color(0xFF0A0D14));
      tp.paint(
        canvas,
        Offset(
          ledKutu.center.dx - tp.width / 2,
          ledKutu.center.dy - tp.height / 2,
        ),
      );
    }

    // Dönen artı jantlı tekerlekler
    final aci = hareket * 2 * math.pi;
    final jantCizgi = Paint()
      ..color = const Color(0xFF4A5266)
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;

    for (final tx in [26.0, w - 26.0]) {
      const ty = 57.5;
      canvas.drawCircle(Offset(tx, ty), 8.2, boya..color = Colors.black);
      canvas.drawCircle(
        Offset(tx, ty),
        6.5,
        boya..color = const Color(0xFF181A20),
      );
      canvas.drawCircle(
        Offset(tx, ty),
        4.0,
        boya..color = const Color(0xFFAAB3C5),
      );
      for (var k = 0; k < 2; k++) {
        final a = aci + k * (math.pi / 2);
        canvas.drawLine(
          Offset(tx - math.cos(a) * 3.4, ty - math.sin(a) * 3.4),
          Offset(tx + math.cos(a) * 3.4, ty + math.sin(a) * 3.4),
          jantCizgi,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _OtobusRessami oldDelegate) =>
      oldDelegate.govdeUst != govdeUst ||
      oldDelegate.govdeAlt != govdeAlt ||
      oldDelegate.seritRenk != seritRenk ||
      oldDelegate.yolRenk != yolRenk ||
      oldDelegate.ledPainter != ledPainter ||
      oldDelegate.yaziVar != yaziVar;
}

/// Rota aranırken kesikli yol üzerinde ilerleyen otobüslü yükleme çubuğu.
class RotaAramaCubugu extends StatefulWidget {
  const RotaAramaCubugu({
    super.key,
    this.baslik = 'En uygun hat aranıyor…',
    this.tamamlandi = false,
    this.tamamlandiBaslik = 'Rota hazır',
    this.onTamamlandi,
  });

  final String baslik;
  final bool tamamlandi;
  final String tamamlandiBaslik;
  final VoidCallback? onTamamlandi;

  @override
  State<RotaAramaCubugu> createState() => _RotaAramaCubuguState();
}

class _RotaAramaCubuguState extends State<RotaAramaCubugu>
    with TickerProviderStateMixin {
  late final AnimationController _kontrolcu = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3400),
  );
  late final AnimationController _kapanis = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );

  bool _animasyonKapali = false;
  bool _bitisBasladi = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _animasyonKapali = _animasyonlarKapaliMi(context);
    if (_animasyonKapali) {
      _kontrolcu.stop();
      _kapanis.stop();
      _kontrolcu.value = widget.tamamlandi ? 1.0 : 0.55;
    } else if (widget.tamamlandi) {
      _tamamlanmayiBaslat();
    } else if (!_kontrolcu.isAnimating) {
      _kontrolcu.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant RotaAramaCubugu oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_animasyonKapali) return;

    if (!oldWidget.tamamlandi && widget.tamamlandi) {
      _tamamlanmayiBaslat();
    } else if (oldWidget.tamamlandi && !widget.tamamlandi) {
      _bitisBasladi = false;
      _kapanis.stop();
      _kapanis.value = 0;
      _kontrolcu.repeat();
    }
  }

  Future<void> _tamamlanmayiBaslat() async {
    if (_bitisBasladi) return;
    _bitisBasladi = true;

    final kalan = (1.0 - _kontrolcu.value).clamp(0.15, 1.0);
    final sureMs = (kalan * 1350).round().clamp(550, 1350);

    await _kontrolcu.animateTo(
      1.0,
      duration: Duration(milliseconds: sureMs),
      curve: Curves.easeOutCubic,
    );
    if (!mounted || !widget.tamamlandi || !_bitisBasladi) return;

    await _kapanis.forward(from: 0);
    if (!mounted || !widget.tamamlandi || !_bitisBasladi) return;

    widget.onTamamlandi?.call();
  }

  @override
  void dispose() {
    _kontrolcu.dispose();
    _kapanis.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_animasyonKapali && widget.tamamlandi) {
      return const SizedBox.shrink();
    }

    final renkler = Theme.of(context).colorScheme;
    final koyuTema = Theme.of(context).brightness == Brightness.dark;

    final kartArka = koyuTema
        ? const Color(0xFF1D2D50)
        : Color.lerp(renkler.surface, renkler.primary, 0.05)!;
    final kartSinir = koyuTema
        ? const Color(0xFF9DB3F2).withValues(alpha: 0.45)
        : renkler.primary.withValues(alpha: 0.35);
    final yolArka = koyuTema
        ? const Color(0xFF2E4270)
        : const Color(0xFFD7E4DF);
    final yolSinir = koyuTema
        ? const Color(0xFF6E86C2)
        : renkler.primary.withValues(alpha: 0.35);
    final dolguSol = koyuTema
        ? const Color(0xFF5C74B0)
        : Color.lerp(renkler.primary, Colors.white, 0.25)!;
    final dolguSag = koyuTema ? const Color(0xFF9DB3F2) : renkler.primary;
    final seritRenk = koyuTema
        ? const Color(0xFFD8E7FF).withValues(alpha: 0.7)
        : Colors.white.withValues(alpha: 0.9);
    final govdeRenk = koyuTema ? const Color(0xFFD8E7FF) : renkler.primary;
    final seritGovdeRenk = koyuTema
        ? const Color(0xFF5C74B0)
        : Color.lerp(renkler.primary, Colors.black, 0.28)!;
    final camRenk = koyuTema ? const Color(0xFF0C1426) : Colors.white;
    final tekerCerceve = koyuTema ? const Color(0xFF9DB3F2) : Colors.white;
    final farIsikRenk = koyuTema
        ? const Color(0xFFFEF08A)
        : const Color(0xFFF59E0B);
    final yaziRenk = koyuTema ? const Color(0xFFEAF2FF) : renkler.onSurface;

    final kart = Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: BoxDecoration(
          color: kartArka,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: kartSinir, width: 1.2),
          boxShadow: [
            BoxShadow(
              color: renkler.primary.withValues(alpha: koyuTema ? 0.14 : 0.08),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RepaintBoundary(
              child: SizedBox(
                width: double.infinity,
                height: 58,
                child: CustomPaint(
                  painter: _AramaCubuguRessami(
                    animasyon: _kontrolcu,
                    tamamlandi: widget.tamamlandi,
                    yolArka: yolArka,
                    yolSinir: yolSinir,
                    dolguSol: dolguSol,
                    dolguSag: dolguSag,
                    seritRenk: seritRenk,
                    govdeRenk: govdeRenk,
                    seritGovdeRenk: seritGovdeRenk,
                    camRenk: camRenk,
                    tekerCerceve: tekerCerceve,
                    farIsikRenk: farIsikRenk,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(
                  widget.tamamlandi
                      ? Icons.check_circle_rounded
                      : Icons.directions_bus_rounded,
                  size: 15,
                  color: koyuTema ? const Color(0xFF9DB3F2) : renkler.primary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    widget.tamamlandi ? widget.tamamlandiBaslik : widget.baslik,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: yaziRenk,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    return AnimatedBuilder(
      animation: _kapanis,
      child: kart,
      builder: (context, child) {
        final gizle = const Interval(
          0.35,
          1.0,
          curve: Curves.easeInCubic,
        ).transform(_kapanis.value);
        final gorunurluk = (1.0 - gizle).clamp(0.0, 1.0);
        return ClipRect(
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: gorunurluk,
            child: Opacity(opacity: gorunurluk, child: child),
          ),
        );
      },
    );
  }
}

class _AramaCubuguRessami extends CustomPainter {
  _AramaCubuguRessami({
    required this.animasyon,
    required this.tamamlandi,
    required this.yolArka,
    required this.yolSinir,
    required this.dolguSol,
    required this.dolguSag,
    required this.seritRenk,
    required this.govdeRenk,
    required this.seritGovdeRenk,
    required this.camRenk,
    required this.tekerCerceve,
    required this.farIsikRenk,
  }) : super(repaint: animasyon);

  final Animation<double> animasyon;
  final bool tamamlandi;
  final Color yolArka;
  final Color yolSinir;
  final Color dolguSol;
  final Color dolguSag;
  final Color seritRenk;
  final Color govdeRenk;
  final Color seritGovdeRenk;
  final Color camRenk;
  final Color tekerCerceve;
  final Color farIsikRenk;

  @override
  void paint(Canvas canvas, Size size) {
    final ilerleme = animasyon.value;
    final w = size.width;
    const yolYukseklik = 13.0;
    final yolY = size.height - yolYukseklik - 3;
    const otobusG = 64.0;
    const otobusY = 33.0;
    final maxX = math.max(0.0, w - otobusG);
    final busX = maxX * ilerleme;
    final zipla = ilerleme >= 0.99
        ? 0.0
        : math.sin(ilerleme * 12 * math.pi) * 0.85;

    final yolRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, yolY, w, yolYukseklik),
      const Radius.circular(10),
    );
    canvas.drawRRect(yolRect, Paint()..color = yolArka);

    final dolguG = math.min(w, busX + otobusG * 0.85);
    if (dolguG > 1) {
      canvas.save();
      canvas.clipRRect(yolRect);
      canvas.drawRect(
        Rect.fromLTWH(0, yolY, dolguG, yolYukseklik),
        Paint()
          ..shader = LinearGradient(colors: [dolguSol, dolguSag]).createShader(
            Rect.fromLTWH(0, yolY, math.max(1, dolguG), yolYukseklik),
          ),
      );
      canvas.restore();
    }

    canvas.drawRRect(
      yolRect,
      Paint()
        ..color = yolSinir
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    final seritBoya = Paint()
      ..color = seritRenk
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    final ortaY = yolY + yolYukseklik / 2;
    for (var x = 10.0; x < w - 12; x += 22.0) {
      canvas.drawLine(
        Offset(x, ortaY),
        Offset(math.min(x + 11.0, w - 10), ortaY),
        seritBoya,
      );
    }

    final opaklik = (!tamamlandi && ilerleme > 0.96)
        ? ((1.0 - ilerleme) / 0.04).clamp(0.0, 1.0)
        : 1.0;

    final busTop = yolY - otobusY + 1 + zipla;

    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(busX + otobusG / 2, yolY + 5.2),
        width: otobusG - 4,
        height: 4.5,
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.2 * opaklik),
    );

    if (busX + otobusG < w - 4) {
      final isikSonX = math.min(w, busX + otobusG + 30.0);
      final huzme = Path()
        ..moveTo(busX + otobusG - 1, busTop + 22)
        ..lineTo(isikSonX, busTop + 14)
        ..lineTo(isikSonX, yolY + 2)
        ..lineTo(busX + otobusG - 1, busTop + 28)
        ..close();
      canvas.drawPath(
        huzme,
        Paint()
          ..shader =
              LinearGradient(
                colors: [
                  farIsikRenk.withValues(alpha: 0.36 * opaklik),
                  farIsikRenk.withValues(alpha: 0.0),
                ],
              ).createShader(
                Rect.fromLTRB(
                  busX + otobusG - 1,
                  busTop + 14,
                  isikSonX,
                  yolY + 2,
                ),
              ),
      );
    }

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(busX + 12, busTop - 2.8, 24, 3.6),
        const Radius.circular(1.8),
      ),
      Paint()..color = seritGovdeRenk.withValues(alpha: opaklik),
    );

    final govde = RRect.fromLTRBAndCorners(
      busX,
      busTop,
      busX + otobusG,
      busTop + otobusY,
      topLeft: const Radius.circular(7),
      topRight: const Radius.circular(13),
      bottomLeft: const Radius.circular(5),
      bottomRight: const Radius.circular(5),
    );
    canvas.drawRRect(
      govde,
      Paint()..color = govdeRenk.withValues(alpha: opaklik),
    );

    canvas.save();
    canvas.clipRRect(govde);

    canvas.drawRect(
      Rect.fromLTWH(busX, busTop + 23.5, otobusG, 3.2),
      Paint()..color = seritGovdeRenk.withValues(alpha: opaklik),
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(busX, busTop + 22, 3.2, 5.2),
        const Radius.circular(1.2),
      ),
      Paint()..color = const Color(0xFFEF4444).withValues(alpha: opaklik),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(busX + otobusG - 3.6, busTop + 21.5, 3.6, 5.8),
        const Radius.circular(1.2),
      ),
      Paint()..color = const Color(0xFFFEF08A).withValues(alpha: opaklik),
    );

    final camBoya = Paint()..color = camRenk.withValues(alpha: opaklik);
    for (final rect in [
      Rect.fromLTWH(busX + 6, busTop + 5.5, 12, 12.5),
      Rect.fromLTWH(busX + 21, busTop + 5.5, 12, 12.5),
      Rect.fromLTWH(busX + 36, busTop + 5.5, 11, 12.5),
      Rect.fromLTWH(busX + 50, busTop + 5.5, 10.5, 14.5),
    ]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(2.4)),
        camBoya,
      );
    }

    canvas.restore();

    final tekerY = yolY + 1.5;
    final tekerBoya = Paint()
      ..color = const Color(0xFF0A0D14).withValues(alpha: opaklik);
    final jantBoya = Paint()
      ..color = tekerCerceve.withValues(alpha: opaklik)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    final cizgiBoya = Paint()
      ..color = tekerCerceve.withValues(alpha: opaklik)
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    final aci = ilerleme * 12 * math.pi;

    for (final tx in [busX + 14.0, busX + otobusG - 14.0]) {
      canvas.drawCircle(Offset(tx, tekerY), 5.8, tekerBoya);
      canvas.drawCircle(Offset(tx, tekerY), 4.2, jantBoya);
      for (var k = 0; k < 2; k++) {
        final a = aci + k * (math.pi / 2);
        canvas.drawLine(
          Offset(tx - math.cos(a) * 2.5, tekerY - math.sin(a) * 2.5),
          Offset(tx + math.cos(a) * 2.5, tekerY + math.sin(a) * 2.5),
          cizgiBoya,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _AramaCubuguRessami oldDelegate) =>
      oldDelegate.tamamlandi != tamamlandi ||
      oldDelegate.govdeRenk != govdeRenk ||
      oldDelegate.dolguSag != dolguSag ||
      oldDelegate.yolArka != yolArka;
}

/// 3D şehir önizleme yan panelindeki tek bir adım satırı.
class SehirAdimi {
  const SehirAdimi({
    required this.rozet,
    required this.baslik,
    required this.altBaslik,
    this.vurgulu = false,
  });

  final String rozet;
  final String baslik;
  final String altBaslik;
  final bool vurgulu;
}

/// Tam ekran 3D şehir sahnesi ve açılır-kapanır adım panelini açar.
Future<void> sehirSahnesiGoster(
  BuildContext context, {
  required String baslangicEtiketi,
  required String binisEtiketi,
  required String hedefEtiketi,
  required List<SehirAdimi> adimlar,
  bool koyuBaslasin = true,
}) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => _SehirSahnesiEkrani(
        baslangicEtiketi: baslangicEtiketi,
        binisEtiketi: binisEtiketi,
        hedefEtiketi: hedefEtiketi,
        adimlar: adimlar,
        koyuBaslasin: koyuBaslasin,
      ),
    ),
  );
}

class _SehirSahnesiEkrani extends StatefulWidget {
  const _SehirSahnesiEkrani({
    required this.baslangicEtiketi,
    required this.binisEtiketi,
    required this.hedefEtiketi,
    required this.adimlar,
    required this.koyuBaslasin,
  });

  final String baslangicEtiketi;
  final String binisEtiketi;
  final String hedefEtiketi;
  final List<SehirAdimi> adimlar;
  final bool koyuBaslasin;

  @override
  State<_SehirSahnesiEkrani> createState() => _SehirSahnesiEkraniState();
}

class _SehirSahnesiEkraniState extends State<_SehirSahnesiEkrani> {
  bool _panelAcik = true;

  @override
  Widget build(BuildContext context) {
    final ekranG = MediaQuery.of(context).size.width;
    final panelG = math.min(300.0, ekranG * 0.82);

    return Scaffold(
      backgroundColor: const Color(0xFF1D2D50),
      body: Stack(
        children: [
          Positioned.fill(
            child: HareketliSehirSahnesi(
              baslangicEtiketi: widget.baslangicEtiketi,
              binisEtiketi: widget.binisEtiketi,
              hedefEtiketi: widget.hedefEtiketi,
              koyuBaslasin: widget.koyuBaslasin,
              tamEkran: true,
              geriButonu: () => Navigator.of(context).pop(),
            ),
          ),
          if (widget.adimlar.isNotEmpty) ...[
            AnimatedPositioned(
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOutCubic,
              top: 0,
              bottom: 0,
              right: _panelAcik ? 0 : -panelG - 2,
              width: panelG,
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xEB2E4270),
                  borderRadius: const BorderRadius.horizontal(
                    left: Radius.circular(24),
                  ),
                  border: Border(
                    left: BorderSide(
                      color: const Color(0xFF9DB3F2).withValues(alpha: 0.35),
                    ),
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x66000000),
                      blurRadius: 28,
                      offset: Offset(-8, 0),
                    ),
                  ],
                ),
                child: SafeArea(
                  left: false,
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(18, 22, 18, 22),
                    itemCount: widget.adimlar.length,
                    separatorBuilder: (_, _) => Divider(
                      color: Colors.white.withValues(alpha: 0.1),
                      height: 22,
                    ),
                    itemBuilder: (context, index) {
                      final adim = widget.adimlar[index];
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            constraints: const BoxConstraints(minWidth: 48),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: adim.vurgulu
                                  ? const Color(0xFF9DB3F2)
                                  : const Color(0xFF5C74B0),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              adim.rozet,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: adim.vurgulu
                                    ? const Color(0xFF1D2D50)
                                    : Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  adim.baslik,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFFF3EFE6),
                                  ),
                                ),
                                if (adim.altBaslik.isNotEmpty) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    adim.altBaslik,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF9FB0C9),
                                      height: 1.3,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
            AnimatedPositioned(
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOutCubic,
              top: MediaQuery.of(context).size.height / 2 - 32,
              right: _panelAcik ? panelG : 0,
              child: GestureDetector(
                onTap: () => setState(() => _panelAcik = !_panelAcik),
                child: Container(
                  width: 34,
                  height: 64,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFF2E4270),
                    borderRadius: const BorderRadius.horizontal(
                      left: Radius.circular(16),
                    ),
                    border: Border(
                      top: BorderSide(
                        color: const Color(0xFF9DB3F2).withValues(alpha: 0.35),
                      ),
                      bottom: BorderSide(
                        color: const Color(0xFF9DB3F2).withValues(alpha: 0.35),
                      ),
                      left: BorderSide(
                        color: const Color(0xFF9DB3F2).withValues(alpha: 0.35),
                      ),
                    ),
                  ),
                  child: Text(
                    _panelAcik ? '›' : '‹',
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 3D izometrik şehir, parlayan rota çizgisi ve hareketli otobüs sahnesi.
class HareketliSehirSahnesi extends StatefulWidget {
  const HareketliSehirSahnesi({
    super.key,
    this.baslangicEtiketi = 'Sen',
    this.binisEtiketi = 'Biniş Durağı',
    this.hedefEtiketi = 'Hedef',
    this.koyuBaslasin = true,
    this.tamEkran = false,
    this.geriButonu,
  });

  final String baslangicEtiketi;
  final String binisEtiketi;
  final String hedefEtiketi;
  final bool koyuBaslasin;
  final bool tamEkran;
  final VoidCallback? geriButonu;

  @override
  State<HareketliSehirSahnesi> createState() => _HareketliSehirSahnesiState();
}

class _HareketliSehirSahnesiState extends State<HareketliSehirSahnesi>
    with TickerProviderStateMixin {
  late final AnimationController _dongu = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 9000),
  );
  late final AnimationController _giris = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2100),
  );
  final ValueNotifier<double> _aci = ValueNotifier<double>(0.45);
  late final Listenable _sahneDinleyici = Listenable.merge([
    _dongu,
    _giris,
    _aci,
  ]);
  late bool _gece = widget.koyuBaslasin;
  bool _animasyonKapali = false;
  List<_HazirEtiket> _hazirEtiketler = const [];

  String _kisalt(String metin) {
    final temiz = metin.trim();
    if (temiz.length <= 18) return temiz;
    return '${temiz.substring(0, 17).trimRight()}…';
  }

  void _etiketleriHazirla() {
    for (final e in _hazirEtiketler) {
      e.painter.dispose();
    }

    final kaynak = [
      (_kisalt(widget.baslangicEtiketi), -8.0, 1.5, 6.0),
      (_kisalt(widget.binisEtiketi), -8.0, 1.9, 2.0),
      (_kisalt(widget.hedefEtiketi), 8.0, 1.9, -6.0),
    ];

    _hazirEtiketler = [
      for (final (metin, x, y, z) in kaynak)
        if (metin.isNotEmpty)
          _HazirEtiket(
            TextPainter(
              text: TextSpan(
                text: metin,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF2E4270),
                ),
              ),
              textDirection: TextDirection.ltr,
            )..layout(),
            x,
            y,
            z,
          ),
    ];
  }

  @override
  void initState() {
    super.initState();
    _etiketleriHazirla();
  }

  @override
  void didUpdateWidget(covariant HareketliSehirSahnesi oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.baslangicEtiketi != widget.baslangicEtiketi ||
        oldWidget.binisEtiketi != widget.binisEtiketi ||
        oldWidget.hedefEtiketi != widget.hedefEtiketi) {
      _etiketleriHazirla();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _animasyonKapali = _animasyonlarKapaliMi(context);
    if (_animasyonKapali) {
      _dongu.stop();
      _giris.stop();
      _giris.value = 1.0;
    } else {
      if (!_dongu.isAnimating) _dongu.repeat();
      if (_giris.value == 0 && !_giris.isAnimating) _giris.forward();
    }
  }

  @override
  void dispose() {
    for (final e in _hazirEtiketler) {
      e.painter.dispose();
    }
    _dongu.dispose();
    _giris.dispose();
    _aci.dispose();
    super.dispose();
  }

  Widget _ustDugme({required String metin, required VoidCallback onTap}) {
    return Material(
      color: _gece ? const Color(0xCC24365E) : const Color(0xE6FFFFFF),
      shape: StadiumBorder(
        side: BorderSide(
          color: _gece
              ? Colors.white.withValues(alpha: 0.22)
              : const Color(0xFF5C74B0).withValues(alpha: 0.3),
        ),
      ),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Text(
            metin,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: _gece ? Colors.white : const Color(0xFF24365E),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final icerik = Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragUpdate: (detay) {
              _aci.value += detay.delta.dx * 0.008;
            },
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _SehirRessami(
                  dinleyici: _sahneDinleyici,
                  dongu: _dongu,
                  giris: _giris,
                  aci: _aci,
                  animasyonKapali: _animasyonKapali,
                  gece: _gece,
                  etiketler: _hazirEtiketler,
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 12,
          top: widget.tamEkran ? MediaQuery.of(context).padding.top + 12 : 12,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.geriButonu != null) ...[
                _ustDugme(metin: '‹ Durak seçimi', onTap: widget.geriButonu!),
                const SizedBox(height: 8),
              ],
              _ustDugme(
                metin: _gece ? '☾ Gece' : '☀ Gündüz',
                onTap: () => setState(() => _gece = !_gece),
              ),
            ],
          ),
        ),
        Positioned(
          left: 12,
          bottom: widget.tamEkran
              ? MediaQuery.of(context).padding.bottom + 12
              : 10,
          child: IgnorePointer(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: _gece
                    ? const Color(0x991D2D50)
                    : const Color(0xB8FFFFFF),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                'Sürükleyerek döndür',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: _gece
                      ? const Color(0xFFD8E7FF)
                      : const Color(0xFF2E4270),
                ),
              ),
            ),
          ),
        ),
      ],
    );

    if (widget.tamEkran) {
      return SizedBox.expand(child: icerik);
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Container(
        width: double.infinity,
        height: 310,
        decoration: BoxDecoration(
          border: Border.all(
            color: _gece
                ? const Color(0xFF9DB3F2).withValues(alpha: 0.25)
                : const Color(0xFF5C74B0).withValues(alpha: 0.25),
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        child: icerik,
      ),
    );
  }
}

class _Nokta3D {
  const _Nokta3D(this.sx, this.sy, this.zCam, this.persp);

  final double sx;
  final double sy;
  final double zCam;
  final double persp;

  Offset get offset => Offset(sx, sy);
}

class _CizimOgesi {
  const _CizimOgesi(this.derinlik, this.ciz);

  final double derinlik;
  final void Function(Canvas canvas) ciz;
}

class _HazirEtiket {
  const _HazirEtiket(this.painter, this.x, this.y, this.z);

  final TextPainter painter;
  final double x;
  final double y;
  final double z;
}

class _SehirRessami extends CustomPainter {
  _SehirRessami({
    required Listenable dinleyici,
    required this.dongu,
    required this.giris,
    required this.aci,
    required this.animasyonKapali,
    required this.gece,
    required this.etiketler,
  }) : super(repaint: dinleyici);

  final Animation<double> dongu;
  final Animation<double> giris;
  final ValueNotifier<double> aci;
  final bool animasyonKapali;
  final bool gece;
  final List<_HazirEtiket> etiketler;

  static const _pitch = 0.66;
  static const _camDist = 56.0;
  static const _rotaToplam = 24.0;

  (double x, double z, double dx, double dz) _rotaNoktasi(double mesafe) {
    final d = mesafe.clamp(0.0, _rotaToplam);
    double x, z, dx, dz;

    if (d <= 8.0) {
      x = -8.0 + d;
      z = 2.0;
      dx = 1.0;
      dz = 0.0;
    } else if (d <= 16.0) {
      x = 0.0;
      z = 2.0 - (d - 8.0);
      dx = 0.0;
      dz = -1.0;
    } else {
      x = d - 16.0;
      z = -6.0;
      dx = 1.0;
      dz = 0.0;
    }

    if ((d - 8.0).abs() < 0.7) {
      final t = (d - 7.3) / 1.4;
      final a = t.clamp(0.0, 1.0);
      dx = 1.0 - a;
      dz = -a;
    } else if ((d - 16.0).abs() < 0.7) {
      final t = (d - 15.3) / 1.4;
      final a = t.clamp(0.0, 1.0);
      dx = a;
      dz = -(1.0 - a);
    }

    return (x, z, dx, dz);
  }

  void _dortgen(
    Canvas canvas,
    Offset a,
    Offset b,
    Offset c,
    Offset d,
    Paint boya,
  ) {
    final yol = Path()
      ..moveTo(a.dx, a.dy)
      ..lineTo(b.dx, b.dy)
      ..lineTo(c.dx, c.dy)
      ..lineTo(d.dx, d.dy)
      ..close();
    canvas.drawPath(yol, boya);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final hareket = dongu.value;
    final girisVal = giris.value;
    final idle = animasyonKapali ? 0.0 : math.sin(hareket * 2 * math.pi) * 0.07;
    final yaw = aci.value + idle;

    final w = size.width;
    final h = size.height;
    final e = girisVal * girisVal * (3 - 2 * girisVal);
    final zoom = 0.86 + 0.14 * e;
    final scale = math.min(w / 34.0, h / 23.0) * zoom;
    final cx = w / 2;
    final cy = h * 0.56;

    final cosY = math.cos(yaw);
    final sinY = math.sin(yaw);
    final cosP = math.cos(_pitch);
    final sinP = math.sin(_pitch);

    _Nokta3D proje(double wx, double wy, double wz) {
      final x1 = wx * cosY + wz * sinY;
      final z1 = -wx * sinY + wz * cosY;
      final yCam = wy * cosP - z1 * sinP;
      final zCam = wy * sinP + z1 * cosP;
      final persp = _camDist / math.max(8.0, _camDist - zCam);
      return _Nokta3D(
        cx + x1 * scale * persp,
        cy - yCam * scale * persp,
        zCam,
        persp,
      );
    }

    double normalZ(double nx, double ny, double nz) {
      final nz1 = -nx * sinY + nz * cosY;
      return ny * sinP + nz1 * cosP;
    }

    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, -0.8),
          radius: 1.35,
          colors: gece
              ? const [Color(0xFF153D67), Color(0xFF09192C)]
              : const [Color(0xFFB3E5E5), Color(0xFF2B96C8)],
        ).createShader(Offset.zero & size),
    );

    if (gece) {
      final yildizBoya = Paint()..color = Colors.white;
      for (var i = 0; i < 44; i++) {
        final sx = ((i * 73 + 19) % 1000) / 1000.0 * w;
        final sy = ((i * 41 + 11) % 620) / 1000.0 * h;
        final parlaklik =
            0.3 +
            0.65 * (0.5 + 0.5 * math.sin(hareket * 2 * math.pi * 3 + i * 1.7));
        final yaricap = (i % 7 == 0) ? 1.5 : 0.9;
        canvas.drawCircle(
          Offset(sx, sy),
          yaricap,
          yildizBoya..color = Colors.white.withValues(alpha: parlaklik),
        );
      }

      final ayMerkez = Offset(cx + w * 0.02, h * 0.16);
      canvas.drawCircle(
        ayMerkez,
        34,
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFE8EFFF).withValues(alpha: 0.4),
              const Color(0xFFE8EFFF).withValues(alpha: 0.0),
            ],
          ).createShader(Rect.fromCircle(center: ayMerkez, radius: 34)),
      );
      canvas.drawCircle(ayMerkez, 17, Paint()..color = const Color(0xFFF3F6FF));
      canvas.drawCircle(
        ayMerkez.translate(8.5, -5.5),
        14.5,
        Paint()..color = const Color(0xFF283B66),
      );
    } else {
      final gunes = Offset(cx + w * 0.08, h * 0.16);
      canvas.drawCircle(
        gunes,
        38,
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFFFD257).withValues(alpha: 0.55),
              const Color(0xFFFFD257).withValues(alpha: 0.0),
            ],
          ).createShader(Rect.fromCircle(center: gunes, radius: 38)),
      );
      canvas.drawCircle(gunes, 16, Paint()..color = const Color(0xFFFFD257));
      final bulutKayma = math.sin(hareket * 2 * math.pi) * 14;
      final bulutBoya = Paint()..color = Colors.white.withValues(alpha: 0.8);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(w * 0.24 + bulutKayma, h * 0.2),
          width: 64,
          height: 18,
        ),
        bulutBoya,
      );
      canvas.drawCircle(
        Offset(w * 0.24 + bulutKayma - 8, h * 0.17),
        12,
        bulutBoya,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(w * 0.78 - bulutKayma, h * 0.24),
          width: 52,
          height: 15,
        ),
        bulutBoya,
      );
    }

    void kutuCiz({
      required double mx,
      required double mz,
      required double y0,
      required double y1,
      required double sx,
      required double sz,
      required Color ustRenk,
      required Color onYanRenk,
      required Color digerYanRenk,
      double donmeY = 0,
      double? pencereArasi,
      Color? pencereRenk,
    }) {
      final hx = sx / 2;
      final hz = sz / 2;
      final cd = math.cos(donmeY);
      final sd = math.sin(donmeY);

      _Nokta3D yerel(double lx, double ly, double lz) {
        final wx = mx + lx * cd + lz * sd;
        final wz = mz - lx * sd + lz * cd;
        return proje(wx, ly, wz);
      }

      double yerelNormalZ(double nx, double ny, double nz) {
        final wnx = nx * cd + nz * sd;
        final wnz = -nx * sd + nz * cd;
        return normalZ(wnx, ny, wnz);
      }

      final k = [
        yerel(-hx, y0, -hz),
        yerel(hx, y0, -hz),
        yerel(hx, y0, hz),
        yerel(-hx, y0, hz),
        yerel(-hx, y1, -hz),
        yerel(hx, y1, -hz),
        yerel(hx, y1, hz),
        yerel(-hx, y1, hz),
      ];

      final yuzler =
          <
            (
              (int, int, int, int),
              double,
              Color,
              List<(double, double, double)>,
            )
          >[
            (
              (3, 2, 6, 7),
              yerelNormalZ(0, 0, 1),
              onYanRenk,
              [(-hx, 0, hz), (hx, 0, hz)],
            ),
            (
              (1, 0, 4, 5),
              yerelNormalZ(0, 0, -1),
              onYanRenk,
              [(hx, 0, -hz), (-hx, 0, -hz)],
            ),
            (
              (2, 1, 5, 6),
              yerelNormalZ(1, 0, 0),
              digerYanRenk,
              [(hx, 0, hz), (hx, 0, -hz)],
            ),
            (
              (0, 3, 7, 4),
              yerelNormalZ(-1, 0, 0),
              digerYanRenk,
              [(-hx, 0, -hz), (-hx, 0, hz)],
            ),
          ];

      for (final (ind, nz, renk, uc) in yuzler) {
        if (nz <= 0) continue;
        _dortgen(
          canvas,
          k[ind.$1].offset,
          k[ind.$2].offset,
          k[ind.$3].offset,
          k[ind.$4].offset,
          Paint()..color = renk,
        );

        if (pencereArasi != null && pencereRenk != null) {
          final pBoya = Paint()..color = pencereRenk;
          for (var py = y0 + 0.36; py < y1 - 0.2; py += pencereArasi) {
            final a0 = yerel(uc[0].$1, py, uc[0].$3).offset;
            final b0 = yerel(uc[1].$1, py, uc[1].$3).offset;
            final b1 = yerel(uc[1].$1, py + 0.065, uc[1].$3).offset;
            final a1 = yerel(uc[0].$1, py + 0.065, uc[0].$3).offset;
            _dortgen(canvas, a0, b0, b1, a1, pBoya);
          }
        }
      }

      if (yerelNormalZ(0, 1, 0) > 0) {
        _dortgen(
          canvas,
          k[4].offset,
          k[5].offset,
          k[6].offset,
          k[7].offset,
          Paint()..color = ustRenk,
        );
      }
    }

    kutuCiz(
      mx: 0,
      mz: 0,
      y0: -0.82,
      y1: -0.66,
      sx: 22.4,
      sz: 18.4,
      ustRenk: gece ? const Color(0xFF9DB3F2) : const Color(0xFF5C74B0),
      onYanRenk: gece ? const Color(0xFF8EA5E8) : const Color(0xFF4B629D),
      digerYanRenk: gece ? const Color(0xFF7088CC) : const Color(0xFF3E5289),
    );

    kutuCiz(
      mx: 0,
      mz: 0,
      y0: -0.66,
      y1: 0,
      sx: 22.0,
      sz: 18.0,
      ustRenk: gece ? const Color(0xFF2E4270) : const Color(0xFFE6ECFA),
      onYanRenk: gece ? const Color(0xFF23345B) : const Color(0xFFC8D6F0),
      digerYanRenk: gece ? const Color(0xFF192746) : const Color(0xFFB4C5E6),
    );

    final yolRenk = gece ? const Color(0xFF1D2D50) : const Color(0xFF6B7FAD);
    final yolBoya = Paint()..color = yolRenk;
    for (var rx = -8.0; rx <= 8.0; rx += 4.0) {
      _dortgen(
        canvas,
        proje(rx - 0.45, 0.01, -8.5).offset,
        proje(rx + 0.45, 0.01, -8.5).offset,
        proje(rx + 0.45, 0.01, 8.5).offset,
        proje(rx - 0.45, 0.01, 8.5).offset,
        yolBoya,
      );
    }
    for (var rz = -6.0; rz <= 6.0; rz += 4.0) {
      _dortgen(
        canvas,
        proje(-10.5, 0.02, rz - 0.45).offset,
        proje(10.5, 0.02, rz - 0.45).offset,
        proje(10.5, 0.02, rz + 0.45).offset,
        proje(-10.5, 0.02, rz + 0.45).offset,
        yolBoya,
      );
    }

    final ogeler = <_CizimOgesi>[];

    for (var i = 1; i < 7; i++) {
      final tz = 6.0 + (2.0 - 6.0) * (i / 7.0);
      final merkez = proje(-8.0, 0.1, tz);
      ogeler.add(
        _CizimOgesi(merkez.zCam, (c) {
          kutuCiz(
            mx: -8.0,
            mz: tz,
            y0: 0.03,
            y1: 0.16,
            sx: 0.24,
            sz: 0.24,
            ustRenk: gece ? const Color(0xFFD8E7FF) : const Color(0xFF45599A),
            onYanRenk: gece ? const Color(0xFF9DB3F2) : const Color(0xFF334785),
            digerYanRenk: gece
                ? const Color(0xFF7D95DC)
                : const Color(0xFF283A73),
          );
        }),
      );
    }

    // Parlayan rota çizgisi (MaskFilter.blur yerine hafif katmanlı parıltı)
    final ciziliUzunluk = e * _rotaToplam;
    const rotaRenk = Color(0xFFFFB020);
    const adimBoyu = 1.0;
    for (var d = 0.0; d < ciziliUzunluk; d += adimBoyu) {
      final dSon = math.min(d + adimBoyu, ciziliUzunluk);
      final p0 = _rotaNoktasi(d);
      final p1 = _rotaNoktasi(dSon);
      final n0 = proje(p0.$1, 0.22, p0.$2);
      final n1 = proje(p1.$1, 0.22, p1.$2);
      final ortaZ = (n0.zCam + n1.zCam) / 2;
      final kalinlik = (0.48 * scale * ((n0.persp + n1.persp) / 2)).clamp(
        3.0,
        12.0,
      );

      ogeler.add(
        _CizimOgesi(ortaZ - 0.05, (c) {
          if (gece) {
            c.drawLine(
              n0.offset,
              n1.offset,
              Paint()
                ..color = rotaRenk.withValues(alpha: 0.24)
                ..strokeWidth = kalinlik + 8
                ..strokeCap = StrokeCap.round,
            );
          }
          c.drawLine(
            n0.offset,
            n1.offset,
            Paint()
              ..color = rotaRenk
              ..strokeWidth = kalinlik
              ..strokeCap = StrokeCap.round,
          );
          c.drawLine(
            n0.offset,
            n1.offset,
            Paint()
              ..color = const Color(0xFFFFE59E).withValues(alpha: 0.75)
              ..strokeWidth = kalinlik * 0.35
              ..strokeCap = StrokeCap.round,
          );
        }),
      );
    }

    for (var bx = -6.0; bx <= 6.0; bx += 4.0) {
      for (var bz = -4.0; bz <= 4.0; bz += 4.0) {
        final bh = 0.8 + ((bx * 7 + bz * 3).abs() % 5) * 0.55;
        final acikBlok = (bx + bz) % 8 == 0;
        final p = proje(bx, bh / 2, bz);

        ogeler.add(
          _CizimOgesi(p.zCam, (c) {
            kutuCiz(
              mx: bx,
              mz: bz,
              y0: 0,
              y1: bh,
              sx: 1.9,
              sz: 1.9,
              ustRenk: gece
                  ? (acikBlok
                        ? const Color(0xFF6B84C4)
                        : const Color(0xFF3E568F))
                  : const Color(0xFFF3F6FE),
              onYanRenk: gece
                  ? (acikBlok
                        ? const Color(0xFF536BA8)
                        : const Color(0xFF314777))
                  : (acikBlok
                        ? const Color(0xFFB5C7EC)
                        : const Color(0xFFDCE5F8)),
              digerYanRenk: gece
                  ? (acikBlok
                        ? const Color(0xFF425891)
                        : const Color(0xFF25375E))
                  : (acikBlok
                        ? const Color(0xFF9FB4E3)
                        : const Color(0xFFC8D5F0)),
              pencereArasi: 0.45,
              pencereRenk: gece
                  ? const Color(0xFFFFDE9E)
                  : const Color(0xFF7B98CE),
            );
            kutuCiz(
              mx: bx,
              mz: bz,
              y0: bh,
              y1: bh + 0.14,
              sx: 1.48,
              sz: 1.48,
              ustRenk: gece ? const Color(0xFF6E86C2) : const Color(0xFFDDE7FB),
              onYanRenk: gece
                  ? const Color(0xFF4D649E)
                  : const Color(0xFFBACAE9),
              digerYanRenk: gece
                  ? const Color(0xFF3D5185)
                  : const Color(0xFFA7BBE0),
            );
          }),
        );
      }
    }

    for (var tz = -8.0; tz <= 8.0; tz += 1.6) {
      for (final tx in [-10.2, 10.2]) {
        final taban = proje(tx, 0, tz);
        final tepe = proje(tx, 1.15, tz);
        final r = 0.36 * scale * taban.persp;
        ogeler.add(
          _CizimOgesi(taban.zCam, (c) {
            final sol = Path()
              ..moveTo(tepe.sx, tepe.sy)
              ..lineTo(taban.sx - r, taban.sy)
              ..lineTo(taban.sx, taban.sy + r * 0.35)
              ..close();
            final sag = Path()
              ..moveTo(tepe.sx, tepe.sy)
              ..lineTo(taban.sx, taban.sy + r * 0.35)
              ..lineTo(taban.sx + r, taban.sy)
              ..close();
            c.drawPath(
              sol,
              Paint()
                ..color = gece
                    ? const Color(0xFF566EAB)
                    : const Color(0xFF6F8BC9),
            );
            c.drawPath(
              sag,
              Paint()
                ..color = gece
                    ? const Color(0xFF3B4F82)
                    : const Color(0xFF5570B0),
            );
          }),
        );
      }
    }

    for (var lx = -6.0; lx <= 10.0; lx += 4.0) {
      for (var lz = -4.0; lz <= 8.0; lz += 4.0) {
        final sx = lx - 1.4;
        final sz = lz - 1.4;
        final alt = proje(sx, 0, sz);
        final ust = proje(sx, 0.85, sz);
        ogeler.add(
          _CizimOgesi(alt.zCam, (c) {
            c.drawLine(
              alt.offset,
              ust.offset,
              Paint()
                ..color = gece
                    ? const Color(0xFF5C74B0)
                    : const Color(0xFF6B7FAD)
                ..strokeWidth = (1.1 * alt.persp).clamp(0.8, 2.0),
            );
            if (gece) {
              c.drawCircle(
                ust.offset,
                5.5 * ust.persp,
                Paint()
                  ..color = const Color(0xFF9DB3F2).withValues(alpha: 0.32),
              );
            }
            c.drawCircle(
              ust.offset,
              (1.9 * ust.persp).clamp(1.2, 3.0),
              Paint()
                ..color = gece
                    ? const Color(0xFFE8F1FF)
                    : const Color(0xFFFFD97D),
            );
          }),
        );
      }
    }

    void pinEkle(double px, double py, double pz, Color renk) {
      final alt = proje(px, 0, pz);
      final ust = proje(px, py, pz);
      ogeler.add(
        _CizimOgesi(alt.zCam + 0.1, (c) {
          c.drawLine(
            alt.offset,
            ust.offset,
            Paint()
              ..color = const Color(0xFF33474F)
              ..strokeWidth = (2.2 * alt.persp).clamp(1.5, 3.5),
          );
          if (gece) {
            c.drawCircle(
              ust.offset,
              8.0 * ust.persp,
              Paint()..color = renk.withValues(alpha: 0.32),
            );
          }
          c.drawCircle(
            ust.offset,
            (4.8 * ust.persp).clamp(3.5, 7.5),
            Paint()..color = renk,
          );
          c.drawCircle(
            ust.offset.translate(-1.2, -1.2),
            (1.6 * ust.persp).clamp(1.0, 2.6),
            Paint()..color = Colors.white.withValues(alpha: 0.65),
          );
        }),
      );
    }

    final senAlt = proje(-8.0, 0.45, 6.0);
    ogeler.add(
      _CizimOgesi(senAlt.zCam + 0.1, (c) {
        if (gece) {
          c.drawCircle(
            senAlt.offset,
            10 * senAlt.persp,
            Paint()..color = const Color(0xFFD8E7FF).withValues(alpha: 0.25),
          );
        }
        c.drawCircle(
          senAlt.offset,
          (6.0 * senAlt.persp).clamp(4.2, 9.0),
          Paint()..color = const Color(0xFFD8E7FF),
        );
      }),
    );
    pinEkle(-8.0, 1.25, 2.0, const Color(0xFF9DB3F2));
    pinEkle(8.0, 1.25, -6.0, const Color(0xFFD8E7FF));

    final busMesafe = e < 1.0 ? ciziliUzunluk : (hareket * _rotaToplam);
    final bus = _rotaNoktasi(busMesafe);
    final busYaw = math.atan2(bus.$3, bus.$4);
    final busMerkez = proje(bus.$1, 0.45, bus.$2);

    ogeler.add(
      _CizimOgesi(busMerkez.zCam + 0.22, (c) {
        final cd = math.cos(busYaw);
        final sd = math.sin(busYaw);
        final tekerler = <_CizimOgesi>[];

        for (final lx in [-0.36, 0.36]) {
          for (final lz in [-0.52, 0.52]) {
            final wx = bus.$1 + lx * cd + lz * sd;
            final wz = bus.$2 - lx * sd + lz * cd;
            final tp = proje(wx, 0.18, wz);
            tekerler.add(
              _CizimOgesi(tp.zCam, (canvas2) {
                canvas2.drawCircle(
                  tp.offset,
                  (0.2 * scale * tp.persp).clamp(2.2, 5.2),
                  Paint()..color = const Color(0xFF0A0E17),
                );
              }),
            );
          }
        }

        tekerler.add(
          _CizimOgesi(busMerkez.zCam, (canvas2) {
            kutuCiz(
              mx: bus.$1,
              mz: bus.$2,
              y0: 0.2,
              y1: 0.92,
              sx: 0.72,
              sz: 1.56,
              donmeY: busYaw,
              ustRenk: const Color(0xFFF3EFE6),
              onYanRenk: const Color(0xFFB7CAFA),
              digerYanRenk: const Color(0xFF8AA4EC),
              pencereArasi: 1.0,
              pencereRenk: const Color(0xFF1D3566),
            );
            kutuCiz(
              mx: bus.$1,
              mz: bus.$2,
              y0: 0.92,
              y1: 1.03,
              sx: 0.52,
              sz: 1.05,
              donmeY: busYaw,
              ustRenk: const Color(0xFFFFFFFF),
              onYanRenk: const Color(0xFFD8E7FF),
              digerYanRenk: const Color(0xFFB7CAFA),
            );
          }),
        );

        tekerler.sort((a, b) => a.derinlik.compareTo(b.derinlik));
        for (final o in tekerler) {
          o.ciz(c);
        }
      }),
    );

    ogeler.sort((a, b) => a.derinlik.compareTo(b.derinlik));
    for (final oge in ogeler) {
      oge.ciz(canvas);
    }

    final yerlesenler = <Rect>[];
    for (final et in etiketler) {
      final tp = et.painter;
      final nokta = proje(et.x, et.y, et.z);
      final pillG = tp.width + 26;
      const pillY = 23.0;
      final sx = nokta.sx.clamp(pillG / 2 + 8, w - pillG / 2 - 8);
      var sy = nokta.sy - pillY / 2;

      var rect = Rect.fromCenter(
        center: Offset(sx, sy),
        width: pillG,
        height: pillY,
      );
      while (yerlesenler.any((r) => r.overlaps(rect.inflate(2)))) {
        sy -= pillY + 4;
        rect = Rect.fromCenter(
          center: Offset(sx, sy),
          width: pillG,
          height: pillY,
        );
      }
      if (rect.top < 8) {
        rect = rect.shift(Offset(0, 8 - rect.top));
      }
      yerlesenler.add(rect);

      final pill = RRect.fromRectAndRadius(rect, const Radius.circular(999));
      canvas.drawRRect(
        pill.shift(const Offset(0, 3)),
        Paint()..color = const Color(0x451D2D50),
      );
      canvas.drawRRect(pill, Paint()..color = const Color(0xF5FFFFFF));
      canvas.drawCircle(
        Offset(rect.left + 10.5, rect.center.dy),
        3.2,
        Paint()..color = const Color(0xFFFFB020),
      );
      tp.paint(canvas, Offset(rect.left + 18, rect.center.dy - tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _SehirRessami oldDelegate) =>
      oldDelegate.gece != gece ||
      oldDelegate.animasyonKapali != animasyonKapali ||
      oldDelegate.etiketler != etiketler;
}
