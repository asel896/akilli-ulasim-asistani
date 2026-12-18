import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'api_ayarlari.dart';

class KonumAramaAlani extends StatefulWidget {
  const KonumAramaAlani({
    super.key,
    required this.controller,
    required this.baslik,
    required this.ipucu,
    required this.ikon,
    required this.onChanged,
    required this.onSec,
    required this.validator,
    this.enabled = true,
    this.secili,
    this.istemciOlustur,
    this.onFieldSubmitted,
    this.textInputAction = TextInputAction.next,
  });

  final TextEditingController controller;
  final String baslik;
  final String ipucu;
  final IconData ikon;
  final bool enabled;
  final Map<String, dynamic>? secili;
  final ValueChanged<String> onChanged;
  final ValueChanged<Map<String, dynamic>> onSec;
  final FormFieldValidator<String> validator;
  final http.Client Function()? istemciOlustur;
  final ValueChanged<String>? onFieldSubmitted;
  final TextInputAction textInputAction;

  @override
  State<KonumAramaAlani> createState() => _KonumAramaAlaniState();
}

class _KonumAramaAlaniState extends State<KonumAramaAlani> {
  final FocusNode _focusNode = FocusNode();

  Timer? _debounce;
  int _istekSayaci = 0;
  List<Map<String, dynamic>> _oneriler = [];
  bool _listeAcik = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_odakDegisti);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _focusNode.removeListener(_odakDegisti);
    _focusNode.dispose();
    super.dispose();
  }

  void _odakDegisti() {
    if (!mounted) return;

    if (!_focusNode.hasFocus) {
      Future<void>.delayed(const Duration(milliseconds: 140), () {
        if (mounted && !_focusNode.hasFocus) {
          setState(() => _listeAcik = false);
        }
      });
    } else if (_oneriler.isNotEmpty) {
      setState(() => _listeAcik = true);
    }
  }

  void _metinDegisti(String deger) {
    widget.onChanged(deger);
    _debounce?.cancel();

    final temiz = deger.trim();

    if (temiz.length < 2) {
      setState(() {
        _oneriler = [];
        _listeAcik = false;
      });
    }
  }

  void _temizle() {
    _debounce?.cancel();
    widget.controller.clear();
    setState(() {
      _oneriler = [];
      _listeAcik = false;
    });
    widget.onChanged('');
  }

  Future<void> _onerileriGetir(String sorgu) async {
    final temiz = sorgu.trim();
    if (temiz.length < 2) return;

    final istekNo = ++_istekSayaci;
    final istemci = (widget.istemciOlustur ?? http.Client.new)();

    try {
      final uri = apiUri(
        '/konum/oneriler',
      ).replace(queryParameters: {'q': temiz, 'limit': '8'});

      final yanit = await istemci.get(uri).timeout(const Duration(seconds: 6));

      if (!mounted || istekNo != _istekSayaci || yanit.statusCode != 200) {
        return;
      }

      final veri = jsonDecode(utf8.decode(yanit.bodyBytes));

      if (veri is! Map) return;

      final hamListe = veri['oneriler'];

      if (hamListe is! List) return;

      final bulunan = hamListe
          .whereType<Map<String, dynamic>>()
          .map((e) => Map<String, dynamic>.from(e))
          .where((e) => (e['ad']?.toString().trim() ?? '').isNotEmpty)
          .toList();

      if (!mounted || istekNo != _istekSayaci) return;

      setState(() {
        _oneriler = bulunan;
        _listeAcik = bulunan.isNotEmpty;
      });
    } catch (_) {
      // Öneri alınamazsa kullanıcı yer adını elle yazmaya devam edebilir.
    } finally {
      istemci.close();
    }
  }

  List<String> _oneriHatlariniCikar(Map<String, dynamic> oneri) {
    final hatlar = <String>[];
    final hamHatlar = oneri['hatlar'];

    if (hamHatlar is List) {
      for (final h in hamHatlar) {
        final kod = h?.toString().trim() ?? '';

        if (kod.isNotEmpty && !hatlar.contains(kod)) {
          hatlar.add(kod);
        }
      }
    }

    if (hatlar.isEmpty) {
      final aciklama = oneri['aciklama']?.toString() ?? '';
      final eslesme = RegExp(r'Hatlar:\s*([^\n]+)').firstMatch(aciklama);

      if (eslesme != null) {
        for (final parca in eslesme.group(1)!.split(',')) {
          final kod = parca.trim();

          if (kod.isNotEmpty && !hatlar.contains(kod)) {
            hatlar.add(kod);
          }
        }
      }
    }

    return hatlar;
  }

  void _oneriTiklandi(Map<String, dynamic> oneri) {
    _debounce?.cancel();

    setState(() {
      _listeAcik = false;
      _oneriler = [];
    });

    widget.onSec(oneri);
  }

  @override
  Widget build(BuildContext context) {
    final seciliVar = widget.secili != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: widget.controller,
          focusNode: _focusNode,
          enabled: widget.enabled,
          onChanged: _metinDegisti,
          validator: widget.validator,
          onFieldSubmitted: (v) {
            setState(() => _listeAcik = false);
            widget.onFieldSubmitted?.call(v);
          },
          textInputAction: widget.textInputAction,
          decoration: InputDecoration(
            labelText: widget.baslik,
            hintText: widget.ipucu,
            prefixIcon: Icon(widget.ikon),
            suffixIcon: ValueListenableBuilder<TextEditingValue>(
              valueListenable: widget.controller,
              builder: (context, value, _) {
                final metinVar = value.text.isNotEmpty;
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (metinVar && widget.enabled)
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 17),
                        tooltip: 'Temizle',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                        visualDensity: VisualDensity.compact,
                        onPressed: _temizle,
                      ),
                    if (seciliVar)
                      const Padding(
                        padding: EdgeInsets.only(right: 10),
                        child: Icon(
                          Icons.check_circle_rounded,
                          size: 18,
                          color: Color(0xFF0F5C54),
                        ),
                      )
                    else
                      IconButton(
                        icon: const Icon(Icons.search_rounded, size: 20),
                        tooltip: 'Önerileri göster',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 36,
                          minHeight: 36,
                        ),
                        visualDensity: VisualDensity.compact,
                        onPressed: widget.enabled
                            ? () => _onerileriGetir(widget.controller.text)
                            : null,
                      ),
                  ],
                );
              },
            ),
            border: const OutlineInputBorder(),
          ),
        ),
        if (_listeAcik && _oneriler.isNotEmpty && widget.enabled)
          Container(
            margin: const EdgeInsets.only(top: 6),
            constraints: const BoxConstraints(maxHeight: 240),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x140F172A),
                  blurRadius: 14,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(vertical: 4),
              itemCount: _oneriler.length,
              separatorBuilder: (_, _) =>
                  const Divider(height: 1, color: Color(0xFFF1F5F9)),
              itemBuilder: (context, index) {
                final oneri = _oneriler[index];
                final tur = oneri['tur']?.toString() ?? 'yer';
                final ad = oneri['ad']?.toString() ?? '';
                final aciklama = oneri['aciklama']?.toString() ?? '';
                final hatlar = _oneriHatlariniCikar(oneri);

                return InkWell(
                  onTap: () => _oneriTiklandi(oneri),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              tur == 'durak'
                                  ? Icons.directions_bus_rounded
                                  : Icons.place_outlined,
                              size: 17,
                              color: const Color(0xFF0F5C54),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                ad,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (aciklama.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Padding(
                            padding: const EdgeInsets.only(left: 25),
                            child: Text(
                              aciklama,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: Color(0xFF475569),
                              ),
                            ),
                          ),
                        ],
                        if (hatlar.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Padding(
                            padding: const EdgeInsets.only(left: 25),
                            child: Wrap(
                              spacing: 4,
                              runSpacing: 4,
                              children: [
                                for (final hat in hatlar)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFE6F4F1),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      hat,
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF0F5C54),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}