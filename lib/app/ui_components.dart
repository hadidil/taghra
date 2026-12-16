import 'package:flutter/material.dart';

import 'theme.dart';

/// Width and directional insets adapt without clamping the user's text size.
class TaghraPage extends StatelessWidget {
  const TaghraPage({
    super.key,
    required this.child,
    this.maxWidth = TaghraSpacing.formWidth,
  });
  final Widget child;
  final double maxWidth;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, size) => Align(
      alignment: AlignmentDirectional.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding: EdgeInsetsDirectional.all(
            TaghraSpacing.screenInset(size.maxWidth),
          ),
          child: child,
        ),
      ),
    ),
  );
}

class TaghraCard extends StatelessWidget {
  const TaghraCard({super.key, required this.child, this.featured = false});
  final Widget child;
  final bool featured;
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.surface,
        gradient: featured
            ? LinearGradient(
                begin: AlignmentDirectional.topStart,
                end: AlignmentDirectional.bottomEnd,
                colors: [p.featureWash, p.featureEnd],
              )
            : null,
        borderRadius: BorderRadius.circular(featured ? 24 : 16),
        border: Border.all(color: p.outlineSubtle),
        boxShadow: featured && Theme.of(context).brightness == Brightness.light
            ? [
                BoxShadow(
                  color: const Color(0xFF684827).withValues(alpha: .08),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.all(16),
        child: child,
      ),
    );
  }
}

class TaghraButton extends StatelessWidget {
  const TaghraButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.saving = false,
    this.secondary = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool saving;
  final bool secondary;
  @override
  Widget build(BuildContext context) {
    final content = Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        if (saving)
          const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        Text(label, textAlign: TextAlign.center),
      ],
    );
    return Semantics(
      liveRegion: saving,
      label: saving ? 'Saving' : null,
      child: secondary
          ? OutlinedButton(onPressed: saving ? null : onPressed, child: content)
          : FilledButton(onPressed: saving ? null : onPressed, child: content),
    );
  }
}

class TaghraField extends StatelessWidget {
  const TaghraField({
    super.key,
    required this.label,
    this.controller,
    this.errorText,
    this.onChanged,
    this.keyboardType,
  });
  final String label;
  final TextEditingController? controller;
  final String? errorText;
  final ValueChanged<String>? onChanged;
  final TextInputType? keyboardType;
  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    onChanged: onChanged,
    keyboardType: keyboardType,
    textInputAction: TextInputAction.done,
    decoration: InputDecoration(
      labelText: label,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      errorText: errorText,
    ),
  );
}

Future<T?> showTaghraSheet<T>({
  required BuildContext context,
  required String title,
  required WidgetBuilder builder,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
      ? AnimationStyle.noAnimation
      : const AnimationStyle(duration: Duration(milliseconds: 200)),
  builder: (context) => SingleChildScrollView(
    padding: EdgeInsetsDirectional.fromSTEB(
      20,
      4,
      20,
      20 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.headlineSmall),
        ),
        const SizedBox(height: 16),
        builder(context),
      ],
    ),
  ),
);
