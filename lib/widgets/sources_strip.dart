import 'package:flutter/material.dart';

import '../l10n.dart';
import '../theme.dart';

/// Trust strip: the real logos of the organisations whose guidance the
/// eye information follows. Logos sit on an always-white plate so they
/// stay legible in dark mode. Attribution is reference only; it does not
/// claim partnership or endorsement by these organisations.
///
/// Used under the Library header and under the chat welcome greeting.
class SourcesStrip extends StatelessWidget {
  const SourcesStrip({
    super.key,
    this.margin = const EdgeInsets.fromLTRB(22, 14, 22, 2),
    this.boxed = true,
  });

  final EdgeInsetsGeometry margin;

  /// True: logos on the white rounded plate (Library). False: plain logo
  /// row with no rectangle behind it (chat welcome area).
  final bool boxed;

  static const _logos = <(String, String)>[
    ('assets/branding/sources/who.png', 'WHO'),
    ('assets/branding/sources/nhs-england.png', 'NHS England'),
    ('assets/branding/sources/iapb.png', 'IAPB'),
  ];

  @override
  Widget build(BuildContext context) {
    final t = L10nScope.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t.get('sourcesCaption'),
          textAlign: TextAlign.start,
          style: TextStyle(
            fontSize: 12,
            color: isDark && !boxed ? AppColors.darkMuted : AppColors.muted,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            for (final (asset, name) in _logos)
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: double.infinity,
                      height: boxed ? 40 : 34,
                      child: Image.asset(
                        asset,
                        fit: BoxFit.contain,
                        alignment: Alignment.center,
                        semanticLabel: name,
                        filterQuality: FilterQuality.medium,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: isDark && !boxed
                            ? AppColors.darkMuted
                            : AppColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );

    if (!boxed) {
      return Padding(padding: margin, child: content);
    }

    return Padding(
      padding: margin,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: content,
      ),
    );
  }
}
