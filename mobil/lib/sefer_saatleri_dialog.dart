import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;

import 'api_ayarlari.dart';

typedef HatBilgisi = Map<String, String>;
typedef SaatKaydi = Map<String, dynamic>;

const _gunler = [
  'Pazartesi',
  'Salı',
  'Çarşamba',
  'Perşembe',
  'Cuma',
  'Cumartesi',
  'Pazar',
];

Future<void> seferSaatleriGoster(
  BuildContext context,
  List<HatBilgisi> hatlar,
) {
  return showDialog<void>(
    context: context,
    builder: (_) => _SeferSaatleriDialog(hatlar: hatlar),
  );
}

class _SeferSaatleriDialog extends StatefulWidget {
  const _SeferSaatleriDialog({required this.hatlar});

  final List<HatBilgisi> hatlar;

  @override
  State<_SeferSaatleriDialog> createState() => _SeferSaatleriDialogState();
}

class _SeferSaatleriDialogState extends State<_SeferSaatleriDialog> {
  int _seciliHatIndex = 0;
  late String _seciliGun;
  bool _yukleniyor = true;
  String? _hata;
  List<SaatKaydi> _saatler = [];
  String? _not;

  @override
  void initState() {
    super.initState();
    _seciliGun = _gunler[DateTime.now().weekday - 1];
    _saatleriGetir();
  }

  Future<void> _saatleriGetir() async {
    setState(() {
      _yukleniyor = true;
      _hata = null;
    });

    final hat = widget.hatlar[_seciliHatIndex];
    final kod = hat['hat_kodu'] ?? '';
    final yon = hat['yon'] ?? 'gidis';

    try {
      final uri = apiUri('/hat/$kod/saatler')
          .replace(queryParameters: {'yon': yon, 'gun': _seciliGun});
      final cevap = await http.get(uri).timeout(const Duration(seconds: 15));

      if (!mounted) return;

      if (cevap.statusCode != 200) {
        setState(() {
          _hata = 'Saatler alınamadı (HTTP ${cevap.statusCode}).';
          _yukleniyor = false;
        });
        return;
      }

      final veri = jsonDecode(utf8.decode(cevap.bodyBytes));
      final hamListe = veri['saatler'];
      final liste = <SaatKaydi>[];
      if (hamListe is List) {
        for (final item in hamListe) {
          if (item is Map) {
            liste.add(SaatKaydi.from(item));
          }
        }
      }

      setState(() {
        _saatler = liste;
        _not = veri['not']?.toString();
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

  bool _gelecekSaatMi(String saatStr) {
    final bugun = _gunler[DateTime.now().weekday - 1];
    if (_seciliGun != bugun) return false;
    final parcalar = saatStr.split(':');
    if (parcalar.length < 2) return false;
    final h = int.tryParse(parcalar[0]);
    final m = int.tryParse(parcalar[1]);
    if (h == null || m == null) return false;
    final simdi = DateTime.now();
    return h > simdi.hour || (h == simdi.hour && m >= simdi.minute);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final aktifHat = widget.hatlar[_seciliHatIndex];
    final yonEtiketi = aktifHat['yon'] == 'donus' ? 'Dönüş' : 'Gidiş';

    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.schedule_rounded, color: scheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Sefer Saatleri (${aktifHat['hat_kodu']} · $yonEtiketi)',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.hatlar.length > 1) ...[
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (var i = 0; i < widget.hatlar.length; i++)
                      ChoiceChip(
                        label: Text(
                          '${widget.hatlar[i]['hat_kodu']} '
                          '(${widget.hatlar[i]['yon'] == 'donus' ? 'Dönüş' : 'Gidiş'})',
                        ),
                        selected: _seciliHatIndex == i,
                        onSelected: (_) {
                          setState(() => _seciliHatIndex = i);
                          _saatleriGetir();
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              DropdownButtonFormField<String>(
                initialValue: _seciliGun,
                decoration: const InputDecoration(
                  labelText: 'Gün',
                  isDense: true,
                ),
                items: [
                  for (final g in _gunler)
                    DropdownMenuItem(value: g, child: Text(g)),
                ],
                onChanged: (yeniGun) {
                  if (yeniGun == null) return;
                  setState(() => _seciliGun = yeniGun);
                  _saatleriGetir();
                },
              ),
              const SizedBox(height: 14),
              if (_yukleniyor)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: CircularProgressIndicator(),
                  ),
                )
              else if (_hata != null)
                Text(_hata!, style: TextStyle(color: scheme.error))
              else if (_saatler.isEmpty)
                const Text('Bu gün ve yön için kayıtlı sefer saati bulunamadı.')
              else ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final s in _saatler)
                      Builder(
                        builder: (context) {
                          final saat = s['saat']?.toString() ?? '';
                          final aciklama = s['aciklama']?.toString() ?? '';
                          final gelecek = _gelecekSaatMi(saat);
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: gelecek
                                  ? scheme.primaryContainer
                                  : scheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: gelecek
                                    ? scheme.primary.withValues(alpha: 0.4)
                                    : scheme.outlineVariant,
                              ),
                            ),
                            child: Text(
                              aciklama.isNotEmpty ? '$saat ($aciklama)' : saat,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: gelecek
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: gelecek
                                    ? scheme.onPrimaryContainer
                                    : scheme.onSurface,
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
                if (_not != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _not!,
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ],
          ),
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
