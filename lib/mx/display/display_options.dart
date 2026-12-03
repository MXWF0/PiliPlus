import 'package:PiliPlus/models/common/enum_with_label.dart';

enum HdrPreset implements EnumWithLabel {
  automatic('自动', 'auto', 'auto'),
  passthrough('保留 HDR', 'yes', 'auto'),
  soft('柔和映射', 'no', 'bt.2390');

  const HdrPreset(this.label, this.colorHint, this.toneMapping);

  @override
  final String label;
  final String colorHint;
  final String toneMapping;
}
