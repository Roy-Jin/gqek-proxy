import '../network/api_exception.dart';

/// Mirrors the Vue project's errorMessage(): surface business/network text first.
String errorMessage(Object error) {
  if (error is ApiException) return error.message;
  final String text = error.toString();
  const String prefix = 'Exception: ';
  if (text.startsWith(prefix)) return text.substring(prefix.length);
  return text;
}
