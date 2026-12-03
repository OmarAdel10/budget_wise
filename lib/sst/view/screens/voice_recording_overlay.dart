import 'dart:math' as math;

import 'package:budget_wise/shared/constants/colors.dart';
import 'package:budget_wise/shared/constants/spacing.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'voice_transaction_sheet.dart';

PageRouteBuilder<int> voiceRecordingOverlay({
  required Rect Function() buttonBounds,
  required String barrierLabel,
}) => PageRouteBuilder<int>(
  opaque: false,
  barrierColor: Colors.black54,
  barrierLabel: barrierLabel,
  transitionDuration: const Duration(milliseconds: 340),
  reverseTransitionDuration: const Duration(milliseconds: 340),
  pageBuilder: (_, _, _) => const VoiceTransactionSheet(showWaveform: true),
  transitionsBuilder: (context, animation, _, child) {
    final inset = MediaQuery.viewInsetsOf(context);
    final padding = MediaQuery.viewPaddingOf(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return LayoutBuilder(
      builder: (context, bounds) {
        const margin = 12.0;
        final bottom =
            bounds.maxHeight - math.max(inset.bottom, padding.bottom) - margin;
        final availableHeight = math.max(1.0, bottom - padding.top - margin);
        final panelHeight = math.min(bounds.maxHeight / 3, availableHeight);
        final panel = Rect.fromLTRB(
          padding.left + margin,
          bottom - panelHeight,
          bounds.maxWidth - padding.right - margin,
          bottom,
        );
        return AnimatedBuilder(
          animation: animation,
          child: child,
          builder: (context, child) {
            final progress = reduceMotion
                ? 1.0
                : Curves.easeInOutCubic.transform(animation.value);
            final rect = Rect.lerp(buttonBounds(), panel, progress)!;
            final contents = ((progress - .15) / .55).clamp(0.0, 1.0);
            return Stack(
              children: [
                Positioned.fromRect(
                  rect: rect,
                  child: IgnorePointer(
                    ignoring: animation.status != AnimationStatus.completed,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                      child: ColoredBox(
                        color: Color.lerp(
                          AppColors.primaryAccent,
                          AppColors.primaryBackground,
                          progress,
                        )!,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (contents < 1)
                              Opacity(
                                opacity: 1 - contents,
                                child: const Icon(
                                  PhosphorIconsBold.microphone,
                                  color: Colors.white,
                                ),
                              ),
                            Opacity(
                              opacity: contents,
                              child: OverflowBox(
                                alignment: Alignment.bottomCenter,
                                minWidth: panel.width,
                                maxWidth: panel.width,
                                minHeight: panel.height,
                                maxHeight: panel.height,
                                child: Material(
                                  type: MaterialType.transparency,
                                  child: child,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  },
);
