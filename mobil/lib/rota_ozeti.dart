import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

typedef OzetJson = Map<String, dynamic>;

String rotaOzetiOlustur({
  required OzetJson secenek,
  required String baslik,
  required bool aktarmali,
  required List<OzetJson> etaplar,
  required List<OzetJson> aktarmalar,
  required int? durakSayisi,
  required int? tahminiDakika,
  String? baslangicAdi,
  String? hedefAdi,
}) {
  String durakAdi(dynamic deger) {
    if (deger is! Map) return 'Durak';
    final ad = deger['durak_adi']?.toString().trim() ?? '';
    final kod = deger['durak_kodu']?.toString().trim() ?? '';
    final temiz = ad.replaceFirst(RegExp(r'^\s*\d+\s*[-–]\s*'), '').trim();
    if (temiz.isEmpty) return kod.isNotEmpty ? 'Durak ($kod)' : 'Durak';
    return kod.isNotEmpty ? '$temiz ($kod)' : temiz;
  }

  String yonAdi(dynamic deger) => switch (deger) {
    'gidis' => 'Gidiş',
    'donus' => 'Dönüş',
    _ => deger?.toString() ?? '',
  };

  final satirlar = <String>[
    '🚌 Akıllı Ulaşım — Rota Özeti ($baslik)',
  ];

  if (baslangicAdi != null &&
      baslangicAdi.trim().isNotEmpty &&
      hedefAdi != null &&
      hedefAdi.trim().isNotEmpty) {
    satirlar.add('📍 $baslangicAdi → $hedefAdi');
  }

  final ozetParcalar = <String>[];
  if (durakSayisi != null && durakSayisi > 0) {
    ozetParcalar.add('$durakSayisi durak');
  }
  if (tahminiDakika != null) {
    ozetParcalar.add('~$tahminiDakika dk');
  }
  if (ozetParcalar.isNotEmpty) {
    satirlar.add('⏱ ${ozetParcalar.join(' · ')}');
  }

  satirlar.add('');
  satirlar.add('Adımlar:');

  var no = 1;
  satirlar.add('${no++}. Biniş: ${durakAdi(secenek['binis_duragi'])}');

  if (!aktarmali) {
    satirlar.add(
      '${no++}. $baslik hattına bin (${yonAdi(secenek['yon'])})',
    );
  } else {
    for (var i = 0; i < etaplar.length; i++) {
      final etap = etaplar[i];
      satirlar.add(
        '${no++}. ${etap['hat_kodu']} hattına bin (${yonAdi(etap['yon'])})',
      );
      if (i < aktarmalar.length) {
        final ak = aktarmalar[i];
        satirlar.add(
          '${no++}. Aktarma için in: ${durakAdi(ak['inilecek_durak'])}',
        );
        satirlar.add(
          '${no++}. Sonraki biniş: ${durakAdi(ak['binilecek_durak'])}',
        );
      }
    }
  }

  satirlar.add('${no++}. İniş: ${durakAdi(secenek['inis_duragi'])}');

  return satirlar.join('\n');
}

Future<void> rotaOzetiKopyala(BuildContext context, String ozet) async {
  await Clipboard.setData(ClipboardData(text: ozet));
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      const SnackBar(
        content: Text('Rota özeti panoya kopyalandı.'),
        duration: Duration(seconds: 2),
      ),
    );
}