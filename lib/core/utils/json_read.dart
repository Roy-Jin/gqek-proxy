/// Lenient JSON readers matching the JS coercion used by the Vue3 project.
String jsonText(Object? value) {
  if (value == null) return '';
  if (value is String) return value;
  if (value is num || value is bool) return value.toString();
  return '';
}

/// Null-abort variant is not needed: JS treats null and "" the same for these fields.
String? jsonTextOrNull(Object? value) {
  if (value == null) return null;
  return jsonText(value);
}

int jsonInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(jsonText(value).trim()) ?? 0;
}

double? jsonDoubleOrNull(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse(jsonText(value).trim());
}

List<Map<String, dynamic>> jsonMapList(Object? value) {
  if (value is! List) return const <Map<String, dynamic>>[];
  return value
      .whereType<Map>()
      .map((Map item) => item.cast<String, dynamic>())
      .toList(growable: false);
}

Map<String, dynamic>? jsonMap(Object? value) {
  if (value is! Map) return null;
  return value.cast<String, dynamic>();
}
