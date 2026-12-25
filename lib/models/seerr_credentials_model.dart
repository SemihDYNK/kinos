// ignore_for_file: invalid_annotation_target

import 'package:freezed_annotation/freezed_annotation.dart';

part 'seerr_credentials_model.freezed.dart';
part 'seerr_credentials_model.g.dart';

@Freezed(copyWith: true)
abstract class SeerrCredentialsModel with _$SeerrCredentialsModel {
  const SeerrCredentialsModel._();

  const factory SeerrCredentialsModel({
    @Default("") String serverUrl,
    @Default("") String apiKey,
    @Default("") String sessionCookie,
    @Default({}) Map<String, String> customHeaders,
  }) = _SeerrCredentialsModel;

  bool get isConfigured {
    return serverUrl.isNotEmpty && (apiKey.isNotEmpty || sessionCookie.isNotEmpty);
  }

  /// Kinos : une clé API est déjà enregistrée pour [url].
  bool hasApiKeyFor(String url) => apiKey.isNotEmpty && isFor(url);

  /// Kinos : [url] est ce Seerr, à la barre finale et à la casse près.
  bool isFor(String url) => _address(serverUrl) == _address(url);

  static String _address(String url) =>
      '${Uri.tryParse(url.trim()) ?? url.trim()}'.replaceFirst(RegExp(r'/+$'), '');

  factory SeerrCredentialsModel.fromJson(Map<String, dynamic> json) => _$SeerrCredentialsModelFromJson(json);

  /// Overrides the generated toString (which would print [apiKey],
  /// [sessionCookie] and [customHeaders] in clear) — declaring it directly
  /// on this class, rather than the generated `_$SeerrCredentialsModel`
  /// mixin, makes Dart's normal method resolution prefer this one. Presence
  /// only, never the value: this is what ends up in logs, uncaught-error
  /// reports and the Flutter DevTools widget inspector.
  @override
  String toString() {
    String redacted(String value) => value.isEmpty ? '' : '<redacted>';
    return 'SeerrCredentialsModel(serverUrl: $serverUrl, '
        'apiKey: ${redacted(apiKey)}, sessionCookie: ${redacted(sessionCookie)}, '
        'customHeaders: ${customHeaders.isEmpty ? '{}' : '<redacted>'})';
  }
}
