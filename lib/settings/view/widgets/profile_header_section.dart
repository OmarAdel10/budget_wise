import 'package:budget_wise/l10n/l10n_extension.dart';
import 'package:budget_wise/settings/view/screens/edit_profile_screen.dart';
import 'package:budget_wise/settings/view/widgets/settings_tile.dart';
import 'package:budget_wise/settings/view_model/settings_view_model.dart';
import 'package:budget_wise/shared/constants/colors.dart';
import 'package:budget_wise/shared/constants/spacing.dart';
import 'package:budget_wise/shared/constants/text_styles.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

class ProfileHeaderSection extends StatelessWidget {
  const ProfileHeaderSection({super.key});

  @override
  Widget build(BuildContext context) {
    final displayName = context.select(
      (SettingsBloc bloc) => bloc.state.model.localProfileName,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.l10n.profile, style: AppTextStyles.heading3),
        const SizedBox(height: AppSpacing.md),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          decoration: BoxDecoration(
            color: AppColors.cardBackground,
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          ),
          child: SettingsTile(
            icon: PhosphorIconsRegular.user,
            title: context.l10n.editProfile,
            subtitle: displayName.isEmpty
                ? context.l10n.localOnly
                : displayName,
            hasPadding: true,
            paddingVertical: AppSpacing.md,
            trailing: const Icon(
              PhosphorIconsRegular.caretRight,
              color: AppColors.textSecondary,
              size: 16,
            ),
            onTap: () =>
                Navigator.of(context).pushNamed(EditProfileScreen.routeName),
          ),
        ),
      ],
    );
  }
}
