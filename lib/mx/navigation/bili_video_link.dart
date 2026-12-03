import 'package:PiliPlus/utils/id_utils.dart';

abstract final class BiliVideoLink {
  static final _sharedUrl = RegExp(
    r'''(?:https?://|bilibili://)[^\s<>"'，。！？、）】]+''',
    caseSensitive: false,
  );
  static final _episode = RegExp(r'^(?:ep|ss)[1-9]\d*$');

  static bool isBilibiliHost(String host) =>
      host == 'bilibili.com' || host.endsWith('.bilibili.com');

  static bool _videoId(String id) =>
      IdUtils.bvRegexExact.hasMatch(id) || IdUtils.avRegexExact.hasMatch(id);

  static bool isVideo(Uri uri) {
    if (uri.userInfo.isNotEmpty) return false;
    final path = uri.pathSegments.where((part) => part.isNotEmpty).toList();
    if (uri.scheme == 'bilibili') {
      return switch ((uri.host, path)) {
        ('video', [final id]) =>
          _videoId(id) || IdUtils.digitOnlyRegExp.hasMatch(id),
        ('pgc', ['season', final id]) ||
        ('pgc', ['season', 'ep', final id]) ||
        (
          'bangumi',
          ['season', final id],
        ) => IdUtils.digitOnlyRegExp.hasMatch(id),
        _ => false,
      };
    }
    if (uri.scheme != 'http' && uri.scheme != 'https') return false;
    if (uri.host == 'b23.tv') return path.isNotEmpty;
    if (!isBilibiliHost(uri.host)) return false;
    return switch (path) {
      ['video', final id] ||
      ['h5' || 'mobile' || 'v', 'video', final id] ||
      [final id] => _videoId(id),
      ['bangumi' || 'cheese', 'play', final id] => _episode.hasMatch(id),
      _ => false,
    };
  }

  static Uri? parse(String input) {
    final text = input.trim();
    if (text.isEmpty) return null;
    if (_videoId(text)) {
      return Uri.https('www.bilibili.com', '/video/$text');
    }
    final direct = Uri.tryParse(
      text.startsWith('//')
          ? 'https:$text'
          : text.contains('://')
          ? text
          : 'https://$text',
    );
    if (!text.contains(RegExp(r'\s')) && direct != null && isVideo(direct)) {
      return direct;
    }
    for (final match in _sharedUrl.allMatches(text)) {
      final uri = Uri.tryParse(match.group(0)!);
      if (uri != null && isVideo(uri)) return uri;
    }
    return null;
  }
}
