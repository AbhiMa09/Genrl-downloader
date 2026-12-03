import 'dart:convert';
import 'dart:io';

import '../constants/app_version.dart';

const String kLatestReleaseApiUrl =
    'https://api.github.com/repos/AbhiMa09/Genrl-downloader/releases/latest';
const String kReleasesPageUrl =
    'https://github.com/AbhiMa09/Genrl-downloader/releases';

class AppUpdateInfo {
  final String latestVersion;
  final String releaseUrl;
  final String releaseName;

  const AppUpdateInfo({
    required this.latestVersion,
    required this.releaseUrl,
    required this.releaseName,
  });
}

List<int> _parseSemver(String raw) {
  final cleaned = raw
      .trim()
      .replaceFirst(RegExp(r'^[vV]'), '')
      .split(RegExp(r'[+-]'))
      .first;
  final parts = cleaned.split('.');
  return List<int>.generate(
    3,
    (i) => i < parts.length ? (int.tryParse(parts[i]) ?? 0) : 0,
  );
}

/// Returns true if [latest] is strictly newer than [current] (major.minor.patch).
bool isNewerVersion(String latest, String current) {
  final a = _parseSemver(latest);
  final b = _parseSemver(current);
  for (var i = 0; i < 3; i++) {
    if (a[i] > b[i]) return true;
    if (a[i] < b[i]) return false;
  }
  return false;
}

/// Checks GitHub's latest release for a newer version. Returns null if up-to-date or unreachable.
Future<AppUpdateInfo?> checkForAppUpdate({
  String currentVersion = kAppVersion,
}) async {
  if (Platform.environment.containsKey('FLUTTER_TEST')) return null;

  final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
  try {
    final request = await client.getUrl(Uri.parse(kLatestReleaseApiUrl));
    request.headers.set(HttpHeaders.userAgentHeader, 'genrl-downloader');
    request.headers.set(
      HttpHeaders.acceptHeader,
      'application/vnd.github+json',
    );
    final response = await request.close().timeout(const Duration(seconds: 6));
    if (response.statusCode != 200) return null;

    final body = await response.transform(utf8.decoder).join();
    final json = jsonDecode(body);
    if (json is! Map<String, dynamic>) return null;

    final tag = json['tag_name']?.toString().trim() ?? '';
    if (tag.isEmpty || !isNewerVersion(tag, currentVersion)) return null;

    final url = json['html_url']?.toString().trim();
    final name = json['name']?.toString().trim();
    return AppUpdateInfo(
      latestVersion: tag,
      releaseUrl: (url != null && url.isNotEmpty) ? url : kReleasesPageUrl,
      releaseName: (name != null && name.isNotEmpty) ? name : tag,
    );
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}

/// Opens [url] in the user's default browser.
Future<void> openReleaseUrl(String url) async {
  try {
    if (Platform.isWindows) {
      await Process.run('cmd', ['/c', 'start', '', url]);
    } else if (Platform.isMacOS) {
      await Process.run('open', [url]);
    } else {
      await Process.run('xdg-open', [url]);
    }
  } catch (_) {}
}
