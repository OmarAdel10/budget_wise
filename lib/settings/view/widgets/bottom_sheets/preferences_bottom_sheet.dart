import 'package:budget_wise/l10n/l10n_extension.dart';
import 'package:budget_wise/settings/data/models/transaction_input_mode.dart';
import 'package:budget_wise/settings/view_model/settings_event.dart';
import 'package:budget_wise/settings/view_model/settings_view_model.dart';
import 'package:budget_wise/sst/data/service/voice_input.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:budget_wise/settings/view/widgets/settings_tile.dart';
import 'package:budget_wise/settings/view/widgets/tiles/bank_margin_tile.dart';
import 'package:budget_wise/settings/view/widgets/tiles/currency_settings_tile.dart';
import 'package:budget_wise/settings/view/widgets/tiles/language_settings_tile.dart';
import 'package:budget_wise/settings/view/widgets/tiles/merchant_rules_tile.dart';
import 'package:budget_wise/settings/view/widgets/tiles/month_start_day_tile.dart';
import 'package:budget_wise/settings/view/widgets/tiles/recent_transactions_count_tile.dart';
import 'package:budget_wise/settings/view/widgets/tiles/week_start_day_tile.dart';
import 'package:budget_wise/shared/constants/colors.dart';
import 'package:budget_wise/shared/constants/spacing.dart';
import 'package:budget_wise/shared/data/services/bottom_sheet_service.dart';
import 'package:flutter/material.dart';

class PreferencesBottomSheet extends StatefulWidget {
  const PreferencesBottomSheet({super.key});

  @override
  State<PreferencesBottomSheet> createState() => _PreferencesBottomSheetState();
}

class _PreferencesBottomSheetState extends State<PreferencesBottomSheet> {
  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();
  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.66,
      minChildSize: 0.5,
      maxChildSize: 0.9,
      snap: true,
      shouldCloseOnMinExtent: false,
      builder: (context, scrollController) => Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: const BoxDecoration(
          color: AppColors.primaryBackground,
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppSpacing.radiusLg),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Navigator(
          key: _navKey,
          onGenerateRoute: (settings) => BottomSheetService.pageRoute(
            child: (context) => Scaffold(
              body: Column(
                children: [
                  BottomSheetService.header(title: 'Preferences', isRoot: true),
                  const SizedBox(height: AppSpacing.md),
                  Expanded(
                    child: CustomScrollView(
                      slivers: [
                        SliverList(
                          delegate: SliverChildListDelegate([
                            const LanguageSettingsTile(),
                            const CurrencySettingsTile(),
                            if (VoiceInput.isSupported)
                              const _VoiceMainActionSwitch(),
                            const BankMarginTile(),
                            const RecentTransactionsCountTile(),
                            MonthStartDayTile(
                              scrollController: scrollController,
                            ),
                            const WeekStartDayTile(),
                            const MerchantRulesTile(),
                            const SizedBox(height: AppSpacing.lg),
                          ]),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _VoiceMainActionSwitch extends StatelessWidget {
  const _VoiceMainActionSwitch();

  @override
  Widget build(BuildContext context) {
    final voiceOnMain = context.select(
      (SettingsBloc bloc) =>
          bloc.state.model.transactionInputMode == TransactionInputMode.voice,
    );
    final l10n = context.l10n;
    void setVoiceOnMain(bool enabled) => context.read<SettingsBloc>().add(
      SettingsEventUpdateInputMode(
        enabled ? TransactionInputMode.voice : TransactionInputMode.manual,
      ),
    );

    return MergeSemantics(
      child: SettingsTile(
        icon: PhosphorIconsRegular.microphone,
        title: l10n.voiceMainAction,
        subtitle: l10n.voiceMainActionDescription,
        hasPadding: true,
        showDivider: true,
        onTap: () => setVoiceOnMain(!voiceOnMain),
        trailing: Transform.scale(
          scale: 0.7,
          child: Switch(
            value: voiceOnMain,
            activeThumbColor: AppColors.primaryAccent,
            activeTrackColor: AppColors.primaryAccent.withValues(alpha: 0.3),
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            onChanged: setVoiceOnMain,
          ),
        ),
      ),
    );
  }
}
