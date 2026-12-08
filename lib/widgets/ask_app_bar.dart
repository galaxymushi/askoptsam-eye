import 'package:flutter/material.dart';

/// The one app bar every inner screen uses.
///
/// It keeps the same back affordance, title style and action spacing across
/// the app, so a screen never invents its own header. The Eye screens pass a
/// [leading] widget (their labelled, large-touch back pill) because their users
/// are blind or low-vision and an icon alone is not enough.
class AskAppBar extends StatelessWidget implements PreferredSizeWidget {
  const AskAppBar({
    super.key,
    this.title,
    this.actions,
    this.leading,
    this.leadingWidth,
    this.showBack = true,
  });

  final String? title;
  final List<Widget>? actions;

  /// Replaces the standard back button when given.
  final Widget? leading;
  final double? leadingWidth;
  final bool showBack;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final canPop = showBack && Navigator.of(context).canPop();
    final backTooltip = MaterialLocalizations.of(context).backButtonTooltip;
    final customLeading = leading != null;
    return AppBar(
      automaticallyImplyLeading: false,
      leadingWidth: canPop ? (leadingWidth ?? (customLeading ? 150 : 56)) : 16,
      leading: !canPop
          ? null
          : customLeading
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 0, 8),
                  child: leading,
                )
              : IconButton(
                  tooltip: backTooltip,
                  icon: const Icon(Icons.chevron_left_rounded, size: 30),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
      title: title == null ? null : Text(title!),
      actions: actions,
    );
  }
}
