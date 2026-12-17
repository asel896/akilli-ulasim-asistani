import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'api_ayarlari.dart';
import 'tema_ayarlari.dart';

typedef DurakHaritasi = Map<String, dynamic>;

void hatDuraklariGoster(
  BuildContext context, {
  required String hatKodu,
  required String baslangicYonu,
}) {
  if (hatKodu.trim().isEmpty) return;
  showDialog<void>(
    context: context,
    builder: (_) => _HatDuraklariDialog(
      hatKodu: hatKodu.trim(),
      baslangicYonu: baslangicYonu == 'donus' ? 'donus' : 'gidis',
    ),
  );
}

class _HatDuraklariDialog extends StatefulWidget {
  const _HatDuraklariDialog({
    required this.hatKodu,
    required this.baslangicYonu,
  });

  final String hatKodu;
  final String baslangicYonu;

  @override
  State<_HatDuraklariDialog> createState() => _HatDuraklariDialogState();
}

class _HatDuraklariDialogState extends State<_HatDuraklariDialog> {
  late String _yon;
  bool _yukleniyor = true;
  String? _hata;
  List<DurakHaritasi> _duraklar = [];

  @override
  void initState() {
    super.initState();
    _yon = widget.baslangicYonu;
    _getir();
  }

  Future<void> _getir() async {
    setState(() {
      _yukleniyor = true;
      _hata = null;
    });

    try {
      final uri = apiUri('/hat/${widget.hatKodu}/duraklar')
          .replace(queryParameters: {'yon': _yon});
      final cevap = await http.get(uri).timeout(const Duration(seconds: 12));
      if (!mounted) return;

      if (cevap.statusCode != 200) {
        setState(() {
          _hata = 'Duraklar alınamadı (HTTP ${cevap.statusCode}).';
          _yukleniyor = false;
        });
        return;
      }

      final veri = jsonDecode(utf8.decode(cevap.bodyBytes));
      final liste = veri['duraklar'];
      setState(() {
        _duraklar = liste is List
            ? liste.whereType().map((e) => DurakHaritasi.from(e)).toList()
            : [];
        _yukleniyor = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _hata = 'Sunucuya bağlanılamadı.';
        _yukleniyor = false;
      });
    }
  }

  String _temizAd(dynamic ad) {
    final metin = ad?.toString().trim() ?? '';
    if (metin.isEmpty) return 'Durak';
    return metin.replaceFirst(RegExp(r'^\s*\d+\s*[-–]\s*'), '').trim();
  }

  @override
  Widget build(BuildContext context) {
    final r = TemaRenkleri.of(context);

    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.format_list_numbered_rounded, color: r.primary, size: 22),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${widget.hatKodu} Durak Listesi',
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 420,
        height: 440,
        child: Column(
          children: [
            Row(
              children: [
                ChoiceChip(
                  label: const Text('Gidiş'),
                  selected: _yon == 'gidis',
                  selectedColor: r.primarySoft,
                  checkmarkColor: r.primary,
                  onSelected: (_) {
                    if (_yon == 'gidis') return;
                    _yon = 'gidis';
                    _getir();
                  },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Dönüş'),
                  selected: _yon == 'donus',
                  selectedColor: r.primarySoft,
                  checkmarkColor: r.primary,
                  onSelected: (_) {
                    if (_yon == 'donus') return;
                    _yon = 'donus';
                    _getir();
                  },
                ),
                const Spacer(),
                if (!_yukleniyor && _hata == null)
                  Text(
                    '${_duraklar.length} durak',
                    style: TextStyle(fontSize: 12, color: r.textMuted),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Divider(height: 1, color: r.border),
            Expanded(
              child: _yukleniyor
                  ? const Center(child: CircularProgressIndicator())
                  : _hata != null
                  ? Center(
                      child: Text(
                        _hata!,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: r.textMuted),
                      ),
                    )
                  : _duraklar.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Bu yön için ayrı bir durak listesi bulunamadı.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: r.textMuted),
                          ),
                          if (_yon == 'donus') ...[
                            const SizedBox(height: 12),
                            OutlinedButton(
                              onPressed: () {
                                setState(() => _yon = 'gidis');
                                _getir();
                              },
                              child: const Text('Gidiş listesini göster'),
                            ),
                          ],
                        ],
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.only(top: 8),
                      itemCount: _duraklar.length,
                      separatorBuilder: (_, _) =>
                          Divider(height: 1, color: r.border),
                      itemBuilder: (_, index) {
                        final d = _duraklar[index];
                        final sira = d['sira'] ?? (index + 1);
                        final ad = _temizAd(d['durak_adi']);
                        final kod = d['durak_kodu']?.toString() ?? '';
                        final tahminiDk = (index * 1.5).round();
                        final sureMetni = index == 0
                            ? 'İlk durak'
                            : 'İlk duraktan ~$tahminiDk dk';

                        return ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 2,
                          ),
                          leading: Container(
                            width: 28,
                            height: 28,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: r.primarySoft,
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              '$sira',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: r.primary,
                              ),
                            ),
                          ),
                          title: Text(
                            ad,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              color: r.textMain,
                            ),
                          ),
                          subtitle: Text(
                            kod.isNotEmpty
                                ? 'Durak kodu: $kod · $sureMetni'
                                : sureMetni,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: r.textMuted,
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Kapat'),
        ),
      ],
    );
  }
}
