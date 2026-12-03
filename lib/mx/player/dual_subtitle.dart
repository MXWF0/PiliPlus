import 'dart:convert';

import 'package:PiliPlus/mx/player/subtitle_geometry.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

abstract final class DualSubtitle {
  static double stepDelay(double seconds, int milliseconds) =>
      ((seconds * 1000).round() + milliseconds).clamp(-5000, 5000) / 1000;

  // 0 disables the secondary track, -1 chooses another language.
  static int secondaryIndex(int main, int choice, List<String> languages) {
    if (main <= 0 || main > languages.length || choice == 0 || choice == main) {
      return 0;
    }
    if (choice > 0) return choice <= languages.length ? choice : 0;
    final primary = _language(languages[main - 1]);
    final index = languages.indexWhere((code) {
      final language = _language(code);
      return language.isNotEmpty &&
          language != primary &&
          language != 'local' &&
          language != 'und';
    });
    return index + 1;
  }

  static String _language(String code) =>
      code.toLowerCase().replaceFirst('ai-', '').split('-').first;
}

typedef _Cue = ({int start, int end, String text});

class SubtitleTimeline {
  SubtitleTimeline.parse(String source) {
    final normalized = source.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    for (final block in normalized.split(_blankLine)) {
      final lines = const LineSplitter().convert(block.trimLeft());
      if (lines.length < 2 || lines.first.startsWith('NOTE')) continue;
      final time = lines.indexWhere((line) => line.contains(' --> '));
      if (time < 0 || time > 1) continue;
      final match = _timing.firstMatch(lines[time].trim());
      if (match == null) continue;
      final start = _milliseconds(match[1]!);
      final end = _milliseconds(match[2]!);
      if (end <= start) continue;
      final cue = lines
          .skip(time + 1)
          .join('\n')
          .replaceAll(_markup, '')
          .replaceAllMapped(_entity, (match) => _entities[match[0]]!)
          .trim();
      if (cue.isNotEmpty) _cues.add((start: start, end: end, text: cue));
    }
    _cues.sort((a, b) => a.start.compareTo(b.start));
    var end = 0;
    for (final cue in _cues) {
      if (cue.end > end) end = cue.end;
      _lastEnd.add(end);
    }
  }

  static final _blankLine = RegExp(r'\n[ \t]*\n');
  static final _timing = RegExp(
    r'^((?:\d+:)?\d{2}:\d{2}[.,]\d{3})\s+-->\s+'
    r'((?:\d+:)?\d{2}:\d{2}[.,]\d{3})(?:\s|$)',
  );
  static final _markup = RegExp(r'<[^>]+>');
  static const _entities = {
    '&amp;': '&',
    '&lt;': '<',
    '&gt;': '>',
    '&nbsp;': '\u00a0',
    '&lrm;': '\u200e',
    '&rlm;': '\u200f',
  };
  static final _entity = RegExp(_entities.keys.join('|'));

  static int _milliseconds(String code) {
    final seconds = code.substring(0, code.length - 4).split(':');
    return seconds.fold(0, (total, part) => total * 60 + int.parse(part)) *
            1000 +
        int.parse(code.substring(code.length - 3));
  }

  final _cues = <_Cue>[];
  final _lastEnd = <int>[];
  bool get isEmpty => _cues.isEmpty;

  String textAt(Duration position, double delay) {
    final timestamp = position.inMilliseconds - (delay * 1000).round();
    var lo = 0;
    var hi = _cues.length;
    while (lo < hi) {
      final mid = (lo + hi) ~/ 2;
      if (_lastEnd[mid] <= timestamp) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return [
      for (var i = lo; i < _cues.length && _cues[i].start <= timestamp; i++)
        if (_cues[i].end > timestamp) _cues[i].text,
    ].join('\n');
  }
}

class DualSubtitleOverlay extends StatefulWidget {
  const DualSubtitleOverlay({
    super.key,
    required this.player,
    required this.timeline,
    required this.configuration,
    required this.delay,
    required this.secondaryAbove,
    required this.onUpdatePadding,
    this.onOccupied,
  });

  final Player player;
  final SubtitleTimeline? timeline;
  final SubtitleViewConfiguration configuration;
  final double delay;
  final bool secondaryAbove;
  final ValueChanged<EdgeInsets>? onUpdatePadding;
  final ValueChanged<double>? onOccupied;

  @override
  State<DualSubtitleOverlay> createState() => _DualSubtitleOverlayState();
}

class _DualSubtitleOverlayState extends State<DualSubtitleOverlay> {
  late Stream<String> _secondaryText = _textStream();

  Stream<String> _textStream() {
    final timeline = widget.timeline;
    if (timeline == null) return const Stream.empty();
    final delay = widget.delay;
    return widget.player.stream.position
        .map((position) => timeline.textAt(position, delay))
        .distinct();
  }

  @override
  void didUpdateWidget(covariant DualSubtitleOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.player != widget.player ||
        oldWidget.timeline != widget.timeline ||
        oldWidget.delay != widget.delay) {
      _secondaryText = _textStream();
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: widget.player.stream.subtitle,
    initialData: widget.player.state.subtitle,
    builder: (context, primary) => StreamBuilder(
      key: ObjectKey(_secondaryText),
      stream: _secondaryText,
      initialData:
          widget.timeline?.textAt(
            widget.player.state.position,
            widget.delay,
          ) ??
          '',
      builder: (context, secondary) => DualSubtitleLines(
        primary: primary.requireData.first,
        secondary: secondary.requireData,
        configuration: widget.configuration,
        secondaryAbove: widget.secondaryAbove,
        onUpdatePadding: widget.onUpdatePadding,
        onOccupied: widget.onOccupied,
      ),
    ),
  );
}

class DualSubtitleLines extends StatefulWidget {
  const DualSubtitleLines({
    super.key,
    required this.primary,
    required this.secondary,
    required this.configuration,
    required this.secondaryAbove,
    this.onUpdatePadding,
    this.onOccupied,
  });

  final String primary;
  final String secondary;
  final SubtitleViewConfiguration configuration;
  final bool secondaryAbove;
  final ValueChanged<EdgeInsets>? onUpdatePadding;
  final ValueChanged<double>? onOccupied;

  @override
  State<DualSubtitleLines> createState() => _DualSubtitleLinesState();
}

class _DualSubtitleLinesState extends State<DualSubtitleLines> {
  double? _dragBottom;

  @override
  Widget build(BuildContext context) {
    final config = widget.configuration;
    final padding = config.padding.copyWith(bottom: _dragBottom);
    Widget child = Column(
      mainAxisSize: .min,
      crossAxisAlignment: .center,
      spacing: 2,
      children: [
        if (widget.secondaryAbove && widget.secondary.isNotEmpty)
          _line(widget.secondary, secondary: true),
        if (widget.primary.isNotEmpty) _line(widget.primary),
        if (!widget.secondaryAbove && widget.secondary.isNotEmpty)
          _line(widget.secondary, secondary: true),
      ],
    );
    if (widget.onOccupied case final report?) {
      child = SubtitleGeometry(
        bottomPadding: padding.bottom,
        report: report,
        child: child,
      );
    }
    return Padding(
      padding: padding,
      child: Align(
        alignment: .bottomCenter,
        child: widget.onUpdatePadding == null
            ? child
            : GestureDetector(
                onVerticalDragUpdate: (details) => setState(() {
                  _dragBottom = (padding.bottom - details.delta.dy).clamp(
                    0,
                    200,
                  );
                }),
                onVerticalDragEnd: (_) {
                  widget.onUpdatePadding!(padding);
                  setState(() => _dragBottom = null);
                },
                onVerticalDragCancel: () => setState(() => _dragBottom = null),
                child: child,
              ),
      ),
    );
  }

  Widget _line(String text, {bool secondary = false}) {
    final config = widget.configuration;
    final size = config.style.fontSize!;
    Widget paint(TextStyle style) => Text(
      text,
      style: secondary ? style.copyWith(fontSize: size * .82) : style,
      textAlign: config.textAlign,
      textScaler: TextScaler.noScaling,
    );
    final glyphs = Stack(
      clipBehavior: .none,
      children: [
        if (config.strokeStyle case final stroke?) paint(stroke),
        paint(config.style),
      ],
    );
    return secondary ? Opacity(opacity: .85, child: glyphs) : glyphs;
  }
}
