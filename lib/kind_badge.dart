import 'package:material_ui/material_ui.dart';

/// 「RAW+JPEG」「RAW」「JPEG」のバッジ
class KindBadge extends StatelessWidget {
  const KindBadge(this.kind, {super.key});

  final String kind;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final highlight = kind == 'RAW+JPEG';
    return DecoratedBox(
      decoration: BoxDecoration(
        color: highlight ? colorScheme.primary : Colors.black54,
        borderRadius: .circular(4),
      ),
      child: Padding(
        padding: const .symmetric(horizontal: 6, vertical: 2),
        child: Text(
          kind,
          style: TextStyle(
            fontSize: 11,
            fontWeight: .bold,
            color: highlight ? colorScheme.onPrimary : Colors.white,
          ),
        ),
      ),
    );
  }
}
