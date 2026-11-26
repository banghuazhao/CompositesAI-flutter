import 'package:flutter/material.dart';
import 'package:swiftcomp/util/app_theme.dart';

class LoginButton extends StatelessWidget {
  final String title;
  final bool enable;
  final bool isLoading;
  final VoidCallback? onPressed;
  final String? progressLabel;

  const LoginButton(this.title,
      {super.key,
      this.enable = true,
      this.isLoading = false,
      this.onPressed,
      this.progressLabel});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final foreground =
        enable && !isLoading ? colors.onPrimary : colors.onSurfaceVariant;
    return FractionallySizedBox(
      widthFactor: 1,
      child: MaterialButton(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
        ),
        height: 48,
        elevation: 0,
        disabledElevation: 0,
        hoverElevation: 0,
        focusElevation: 0,
        highlightElevation: 0,
        onPressed: enable && !isLoading ? onPressed : null,
        disabledColor: colors.surfaceContainerHighest,
        color: colors.primary,
        child: isLoading
            ? SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: foreground,
                  semanticsLabel: progressLabel,
                ),
              )
            : Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelLarge?.copyWith(color: foreground),
              ),
      ),
    );
  }
}
