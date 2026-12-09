import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter/material.dart';
import '../constants/colors.dart';
import '../constants/text_styles.dart';

enum CustomButtonType { primary, secondary }

class CustomButton extends StatelessWidget {
  final String text;
  final VoidCallback onPressed;
  final CustomButtonType type;
  final bool isLoading;
  final bool enabled;
  final Widget? leftIcon;
  final Widget? rightIcon;
  final Color? color;
  final double? height;
  final EdgeInsets? padding;
  final double? borderRadius;
  final Color? borderColor;
  final double borderWidth;
  final bool hasWidthInfinity;
  final Color? textColor;
  final double scallingFactor;

  const CustomButton({
    super.key,
    required this.text,
    required this.onPressed,
    this.type = CustomButtonType.primary,
    this.isLoading = false,
    this.enabled = true,
    this.leftIcon,
    this.rightIcon,
    this.color,
    this.height,
    this.padding,
    this.borderRadius,
    this.borderColor,
    this.borderWidth = 1,
    this.hasWidthInfinity = true,
    this.textColor,
    this.scallingFactor = 1.0,
  });

  @override
  Widget build(BuildContext context) {
    final backgroundColor =
        color ??
        (type == CustomButtonType.primary
            ? AppColors.primaryAccent
            : AppColors.cardBackground);

    final defaultsTextColor = type == CustomButtonType.primary
        ? AppColors.textInverse
        : AppColors.textPrimary;

    return SizedBox(
      height: height,
      width: hasWidthInfinity ? double.infinity : null,
      child: ElevatedButton(
        onPressed: enabled && !isLoading ? onPressed : null,
        style: ElevatedButton.styleFrom(
          shape: borderRadius != null
              ? RoundedRectangleBorder(
                  borderRadius: BorderRadiusGeometry.circular(borderRadius!),
                )
              : null,
          padding: padding,
          backgroundColor: backgroundColor,
          foregroundColor: defaultsTextColor,
          disabledBackgroundColor: backgroundColor.withValues(alpha: 0.5),
          side: borderColor != null
              ? BorderSide(color: borderColor!, width: borderWidth)
              : null,
        ),
        child: isLoading
            ? SizedBox(
                height: 20,
                width: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: defaultsTextColor,
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (leftIcon != null) ...[
                    leftIcon!,
                    const SizedBox(width: 8),
                  ],
                  AutoSizeText(
                    text,
                    minFontSize: 10,
                    textScaleFactor: scallingFactor,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.button.copyWith(
                      color: textColor ?? defaultsTextColor,
                    ),
                  ),
                  if (rightIcon != null) ...[
                    const SizedBox(width: 8),
                    rightIcon!,
                  ],
                ],
              ),
      ),
    );
  }
}
