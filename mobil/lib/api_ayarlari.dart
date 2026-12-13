const String apiTemelAdres = String.fromEnvironment(
  'API_URL',
  defaultValue: 'http://127.0.0.1:8000',
);

Uri apiUri(String yol) {
  final temel = apiTemelAdres.replaceFirst(RegExp(r'/+$'), '');
  final duzeltilmisYol = yol.startsWith('/') ? yol : '/$yol';

  return Uri.parse('$temel$duzeltilmisYol');
}
