import 'package:PiliPlus/grpc/bilibili/community/service/dm/v1.pb.dart';

typedef DanmakuFilterSettings = ({bool merge, bool smart, bool featured});

abstract final class DanmakuSmartFilter {
  static final _fullWidth = RegExp(r'[\uFF01-\uFF5E]');
  static final _separators = RegExp(r'[\s\p{P}\p{Z}]', unicode: true);
  static final _whitespace = RegExp(r'\s');
  static final _laugh = RegExp(r'^([哈嘿呵])\1+$');
  static final _grass = RegExp(r'^草+$');
  static final _digits = RegExp(r'^23{3,}$');

  static String normalize(String input) {
    final widthNormalized = input
        .replaceAllMapped(
          _fullWidth,
          (match) => String.fromCharCode(match[0]!.codeUnitAt(0) - 0xfee0),
        )
        .toLowerCase();
    final text = widthNormalized.replaceAll(_separators, '');
    if (text.isEmpty) return widthNormalized.replaceAll(_whitespace, '');
    if (_laugh.hasMatch(text)) return text.substring(0, 2);
    if (_grass.hasMatch(text)) return '草';
    if (_digits.hasMatch(text)) return '2333';
    return text;
  }

  static bool isFeatured(DanmakuElem element) {
    if (element.isSelf ||
        element.weight >= 8 ||
        element.likeCount.toInt() >= 5 ||
        element.count >= 3 ||
        _special(element)) {
      return true;
    }
    final runes = normalize(element.content).runes;
    return runes.length >= 14 && runes.toSet().length >= 8;
  }

  static bool _special(DanmakuElem element) =>
      element.mode >= 7 ||
      element.colorful == .VipGradualColor ||
      (element.color != 0 && element.color != 0xffffff);

  // Use the first cue as the anchor so a continuous stream of repeats
  // can still produce a new cue after each eight-second window.
  static List<DanmakuElem> fold(
    Iterable<DanmakuElem> elements, {
    required bool smart,
  }) {
    final input = smart
        ? (elements.toList()..sort((a, b) => a.progress.compareTo(b.progress)))
        : elements;
    final buckets = <(String, int, bool), int>{};
    final normalized = smart ? <String, String>{} : null;
    final result = <DanmakuElem>[];
    final copied = <int>{};
    for (final item in input) {
      if (item.isSelf || (smart && item.mode >= 7)) {
        result.add(item);
        continue;
      }
      final content = item.content;
      var text = content;
      if (normalized != null) {
        final short = content.length <= 12;
        final cached = short ? normalized[content] : null;
        text = cached ?? normalize(content);
        if (short && cached == null && normalized.length < 256) {
          normalized[content] = text;
        }
      }
      final key = (text, smart ? item.mode : 0, smart && _special(item));
      final index = buckets[key];
      if (text.isEmpty ||
          index == null ||
          (smart && item.progress - result[index].progress >= 8000)) {
        buckets[key] = result.length;
        result.add(item);
        continue;
      }

      var anchor = result[index];
      final total =
          (anchor.count == 0 ? 1 : anchor.count) +
          (item.count == 0 ? 1 : item.count);
      if (smart &&
          (item.weight > anchor.weight ||
              (item.weight == anchor.weight &&
                  item.likeCount > anchor.likeCount))) {
        anchor = item.deepCopy()..progress = anchor.progress;
        result[index] = anchor;
        copied.add(index);
      } else if (copied.add(index)) {
        result[index] = anchor = anchor.deepCopy();
      }
      anchor.count = total;
    }
    return result;
  }

  static Map<int, List<DanmakuElem>> indexSmart(
    (List<List<DanmakuElem>>, bool) input,
  ) {
    final (segments, featured) = input;
    final index = <int, List<DanmakuElem>>{};
    for (final element in fold(
      segments.expand((segment) => segment),
      smart: true,
    )) {
      if (!featured || isFeatured(element)) {
        (index[element.progress ~/ 100] ??= []).add(element);
      }
    }
    return index;
  }
}
