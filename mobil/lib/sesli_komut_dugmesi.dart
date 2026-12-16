import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

class SesliKomutDugmesi extends StatefulWidget {
  const SesliKomutDugmesi({
    super.key,
    required this.controller,
    required this.onMetinAlindi,
    this.enabled = true,
  });

  final TextEditingController controller;
  final VoidCallback onMetinAlindi;
  final bool enabled;

  @override
  State<SesliKomutDugmesi> createState() => _SesliKomutDugmesiState();
}

class _SesliKomutDugmesiState extends State<SesliKomutDugmesi> {
  final stt.SpeechToText _konusma = stt.SpeechToText();

  bool _dinliyor = false;
  bool _hazirlaniyor = false;
  bool _hazir = false;

  void _bildir(String mesaj) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(mesaj)));
  }

  Future<void> _mikrofonaBas() async {
    if (_hazirlaniyor) return;

    if (_dinliyor) {
      await _konusma.stop();

      if (mounted) {
        setState(() => _dinliyor = false);
      }
      return;
    }

    setState(() => _hazirlaniyor = true);

    try {
      if (!_hazir) {
        _hazir = await _konusma.initialize(
          onStatus: (durum) {
            if (!mounted) return;

            if (durum == 'done' || durum == 'notListening') {
              setState(() => _dinliyor = false);
            }
          },
          onError: (hata) {
            if (!mounted) return;

            setState(() => _dinliyor = false);

            _bildir(
              'Konuşma algılanamadı veya mikrofon izni verilmedi. '
              'Tekrar deneyebilirsin.',
            );
          },
        );
      }

      if (!mounted) return;

      if (!_hazir) {
        _bildir(
          'Sesli komut kullanılamıyor. '
          'Mikrofon iznini ve cihaz ayarlarını kontrol et.',
        );
        return;
      }

      // konusma sürerken kullanici alani elle degistirirse
      // yeni metni konuşma sonucu ile ezme
      final baslangicMetni = widget.controller.text;

      if (!mounted) return;
      setState(() => _dinliyor = true);

      await _konusma.listen(
        listenOptions: stt.SpeechListenOptions(localeId: 'tr_TR'),
        onResult: (sonuc) {
          if (!mounted || !sonuc.finalResult) return;

          final metin = sonuc.recognizedWords.trim();

          if (metin.isEmpty) return;

          if (widget.controller.text != baslangicMetni) {
            _bildir('Metin değiştirildiği için sesli sonuç eklenmedi.');
            return;
          }

          widget.controller.value = TextEditingValue(
            text: metin,
            selection: TextSelection.collapsed(offset: metin.length),
          );

          widget.onMetinAlindi();
        },
      );

      if (!mounted) return;

      if (mounted && _dinliyor) {
        _bildir('Dinliyorum. Gitmek istediğin yeri söyle.');
      }
    } catch (hata) {
      if (!mounted) return;

      setState(() => _dinliyor = false);
      _bildir('Sesli komut hatası: $hata');
    } finally {
      if (mounted) {
        setState(() => _hazirlaniyor = false);
      }
    }
  }

  @override
  void didUpdateWidget(covariant SesliKomutDugmesi oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (!widget.enabled && oldWidget.enabled && _dinliyor) {
      unawaited(_konusma.cancel());
      _dinliyor = false;
    }
  }

  @override
  void dispose() {
    unawaited(_konusma.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: _dinliyor ? 'Dinlemeyi durdur' : 'Sesli komut',
      onPressed: widget.enabled && !_hazirlaniyor ? _mikrofonaBas : null,
      icon: Icon(
        _dinliyor ? Icons.mic : Icons.mic_none,
        color: _dinliyor ? Colors.red : null,
      ),
    );
  }
}
