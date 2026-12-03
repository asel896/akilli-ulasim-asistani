import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

class KonumAramaAlani extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      enabled: enabled,
      onChanged: onChanged,
      validator: validator,
      onFieldSubmitted: onFieldSubmitted,
      textInputAction: textInputAction,
      decoration: InputDecoration(
        labelText: baslik,
        hintText: ipucu,
        prefixIcon: Icon(ikon),
        border: const OutlineInputBorder(),
      ),
    );
  }
}