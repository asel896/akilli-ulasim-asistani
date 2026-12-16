import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

class KayitliRota {
  const KayitliRota({required this.baslangic, required this.hedef});

  final String baslangic;
  final String hedef;

  bool ayniMi(KayitliRota diger) {
    return baslangic.trim().toLowerCase() ==
            diger.baslangic.trim().toLowerCase() &&
        hedef.trim().toLowerCase() == diger.hedef.trim().toLowerCase();
  }

  Map<String, dynamic> toJson() => {
    'baslangic': baslangic.trim(),
    'hedef': hedef.trim(),
  };

  factory KayitliRota.fromJson(Map<String, dynamic> json) {
    return KayitliRota(
      baslangic: json['baslangic']?.toString() ?? '',
      hedef: json['hedef']?.toString() ?? '',
    );
  }
}

class AramaGecmisiDeposu {
  const AramaGecmisiDeposu({this.kaliciDepolamaKullan});

  final bool? kaliciDepolamaKullan;

  static const _sonAramalarAnahtari = 'akilli_ulasim_son_aramalar_v1';
  static const _favorilerAnahtari = 'akilli_ulasim_favori_rotalar_v1';
  static const _maksimumSonArama = 10;

  bool get _depolamaAktif {
    if (kaliciDepolamaKullan != null) return kaliciDepolamaKullan!;
    try {
      return !WidgetsBinding.instance.runtimeType.toString().contains(
        'TestWidgetsFlutterBinding',
      );
    } catch (_) {
      return true;
    }
  }

  Future<List<KayitliRota>> _oku(String anahtar) async {
    if (!_depolamaAktif) return [];
    try {
      final prefs = await SharedPreferences.getInstance();
      final ham = prefs.getString(anahtar);
      if (ham == null || ham.isEmpty) return [];

      final liste = jsonDecode(ham);
      if (liste is! List) return [];
      return liste
          .whereType()
          .map((e) => KayitliRota.fromJson(Map<String, dynamic>.from(e)))
          .where((r) => r.baslangic.isNotEmpty && r.hedef.isNotEmpty)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _kaydet(String anahtar, List<KayitliRota> liste) async {
    if (!_depolamaAktif) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final kodlanmis = jsonEncode(liste.map((r) => r.toJson()).toList());
      await prefs.setString(anahtar, kodlanmis);
    } catch (_) {}
  }

  Future<List<KayitliRota>> sonAramalariGetir() => _oku(_sonAramalarAnahtari);

  Future<List<KayitliRota>> favorileriGetir() => _oku(_favorilerAnahtari);

  Future<List<KayitliRota>> sonAramaEkle(
    List<KayitliRota> mevcut,
    KayitliRota yeni,
  ) async {
    final guncel = [
      yeni,
      ...mevcut.where((r) => !r.ayniMi(yeni)),
    ].take(_maksimumSonArama).toList();

    await _kaydet(_sonAramalarAnahtari, guncel);
    return guncel;
  }

  Future<List<KayitliRota>> sonAramaSil(
    List<KayitliRota> mevcut,
    KayitliRota rota,
  ) async {
    final guncel = mevcut.where((r) => !r.ayniMi(rota)).toList();
    await _kaydet(_sonAramalarAnahtari, guncel);
    return guncel;
  }

  Future<List<KayitliRota>> sonAramalariTemizle() async {
    await _kaydet(_sonAramalarAnahtari, const []);
    return [];
  }

  Future<List<KayitliRota>> favoriDegistir(
    List<KayitliRota> mevcut,
    KayitliRota rota,
  ) async {
    final varMi = mevcut.any((r) => r.ayniMi(rota));
    final guncel = varMi
        ? mevcut.where((r) => !r.ayniMi(rota)).toList()
        : [rota, ...mevcut];

    await _kaydet(_favorilerAnahtari, guncel);
    return guncel;
  }
}
