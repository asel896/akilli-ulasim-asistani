import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'api_ayarlari.dart';
import 'tema_ayarlari.dart';

class SonrakiSeferRozeti extends StatefulWidget {
  const SonrakiSeferRozeti({
    super.key,
    required this.hatKodu,
    required this.yon,
  });

  final String hatKodu;
  final String yon;

  @override
  State<SonrakiSeferRozeti> createState() => _SonrakiSeferRozetiState();
}

class _SonrakiSeferRozetiState extends State<SonrakiSeferRozeti> {
  String? _metin;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _getir();
    });
  }

  Future<void> _getir() async {
    if (widget.hatKodu.isEmpty) return;
    try {
      final uri = apiUri('/hat/${widget.hatKodu}/sonraki-sefer').replace(
        queryParameters: {'yon': widget.yon},
      );
      final cevap = await http.get(uri).timeout(const Duration(seconds: 10));
      if (!mounted || cevap.statusCode != 200) return;

      final veri = jsonDecode(utf8.decode(cevap.bodyBytes));
      final saat = veri['sonraki_saat']?.toString();
      final kalan = veri['kalan_dakika'];

      if (saat == null || saat.isEmpty || kalan is! num) {
        setState(() => _metin = 'Bugün başka sefer yok');
        return;
      }

      final dk = kalan.round();
      setState(() {
        _metin = dk == 0
            ? 'Şimdi kalkıyor ($saat)'
            : 'Sonraki: ~$dk dk ($saat)';
      });
    } catch (_) {
      // Sessizce gizle; rota kartını bozmaz.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_metin == null) return const SizedBox.shrink();
    final r = TemaRenkleri.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: r.primarySoft,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: r.primary.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.directions_bus_filled_rounded, size: 13, color: r.primary),
          const SizedBox(width: 4),
          Text(
            _metin!,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: r.primary,
            ),
          ),
        ],
      ),
    );
  }
}