import 'package:material_ui/material_ui.dart';

import '../../core/theme/nav_icons.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/widgets.dart';

/// Temporary screen for tabs that aren't built yet (replaced phase by phase).
class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({super.key, required this.title, required this.glyph});

  final String title;
  final NavGlyph glyph;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            NavIcon(glyph, size: 36, color: c.text5),
            const SizedBox(height: Insets.lg),
            Text(title, style: OrtistsType.h3),
            const SizedBox(height: Insets.sm),
            const WallLabel('(Coming soon)'),
          ],
        ),
      ),
    );
  }
}
