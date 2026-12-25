import 'package:kinos/providers/api_provider.dart';

const _tmdbPosterBaseUrl = 'https://image.tmdb.org/t/p/w500';

String? tmdbUrl(String base, String? path) {
  if (path == null) return null;
  final trimmed = path.trim();
  if (trimmed.isEmpty) return null;
  if (hasHttpScheme(trimmed)) return trimmed;
  return '$base$trimmed';
}

String? resolveImageUrl({
  required String? path,
  String? serverUrl,
  String tmdbBase = _tmdbPosterBaseUrl,
}) {
  if (path == null || path.trim().isEmpty) return path;
  final trimmed = path.trim();

  if (hasHttpScheme(trimmed)) {
    return trimmed;
  }

  final tmdb = tmdbUrl(tmdbBase, trimmed);
  if (tmdb != null) return tmdb;

  return resolveServerUrl(path: trimmed, serverUrl: serverUrl);
}

String? resolveServerUrl({required String? path, required String? serverUrl}) {
  if (path == null || path.trim().isEmpty) return path;
  final trimmed = path.trim();

  if (hasHttpScheme(trimmed)) {
    return trimmed;
  }

  if (serverUrl == null || serverUrl.trim().isEmpty) return trimmed;
  final cleanServerUrl = serverUrl.trim();

  final needsSlash = !cleanServerUrl.endsWith('/') && !trimmed.startsWith('/');
  return '$cleanServerUrl${needsSlash ? '/' : ''}$trimmed';
}
