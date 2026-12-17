import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef KisayolHaritasi = Map<String, String>;

class KisayolDeposu {
  const KisayolDeposu();

  static const _anahtar = 'sik_kullanilan_kisayollar';

  Future<KisayolHaritasi> getir() async {
    final prefs = await SharedPreferences.getInstance();
    final ham = prefs.getString(_anahtar);
    if (ham == null || ham.isEmpty) return {};
    try {
      final veri = jsonDecode(ham);
      if (veri is Map) {
        return veri.map((k, v) => MapEntry(k.toString(), v.toString()));
      }
    } catch (_) {}
    return {};
  }

  Future<KisayolHaritasi> kaydet(String etiket, String yer) async {
    final mevcut = await getir();
    final temizYer = yer.trim();
    if (temizYer.isEmpty) {
      mevcut.remove(etiket);
    } else {
      mevcut[etiket] = temizYer;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_anahtar, jsonEncode(mevcut));
    return mevcut;
  }
}

Future<String?> kisayolDuzenleDialog(
  BuildContext context, {
  required String etiket,
  String? mevcutYer,
}) {
  final controller = TextEditingController(text: mevcutYer ?? '');

  return showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text('$etiket konumunu ayarla'),
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: const InputDecoration(
          labelText: 'Yer veya durak adı',
          hintText: '...',
        ),
        onSubmitted: (v) => Navigator.pop(dialogContext, v.trim()),
      ),
      actions: [
        if (mevcutYer != null && mevcutYer.isNotEmpty)
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, ''),
            child: const Text('Kaldır'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
          child: const Text('Kaydet'),
        ),
      ],
    ),
  );
}