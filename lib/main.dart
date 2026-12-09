import 'dart:async';
import 'dart:developer';

import 'package:budget_wise/app_entry/view/initialization_loading_screen.dart';
import 'package:budget_wise/l10n/app_localizations.dart';
import 'package:budget_wise/main_navigation/view/screens/main_screen.dart';
import 'package:budget_wise/notifications/data/repositories/notification_repository.dart';
import 'package:budget_wise/routes/routes.dart';
import 'package:budget_wise/sst/data/service/voice_input.dart';
import 'package:budget_wise/settings/view_model/settings_state.dart';
import 'package:budget_wise/settings/view_model/settings_view_model.dart';
import 'package:budget_wise/shared/app_providers.dart';
import 'package:budget_wise/shared/app_theme.dart';
import 'package:budget_wise/shared/utils/background_tasks.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toastification/toastification.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AppBootstrapper());
}

class AppBootstrapper extends StatefulWidget {
  const AppBootstrapper({super.key});

  @override
  State<AppBootstrapper> createState() => _AppBootstrapperState();
}

class _AppBootstrapperState extends State<AppBootstrapper> {
  static const _startupChannel = MethodChannel('com.budget_wise/init');

  final _progressNotifier = ValueNotifier<double>(0.0);
  final _statusNotifier = ValueNotifier<String>('Opening your local budget…');
  SharedPreferences? _prefs;
  bool _startupFailed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_signalAndroidStartup('onFlutterReady'));
    unawaited(VoiceInput.initializeDiagnostics());
    unawaited(_initApp());
  }

  Future<void> _initApp() async {
    try {
      final (prefs, directory) = await (
        SharedPreferences.getInstance(),
        _storageDirectory(),
      ).wait;
      if (!mounted) return;
      _progressNotifier.value = 0.5;

      final storage = await HydratedStorage.build(storageDirectory: directory);
      if (!mounted) {
        await storage.close();
        return;
      }

      HydratedBloc.storage = storage;
      setState(() => _prefs = prefs);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(_signalAndroidStartup('onLocalAppDrawn'));
        _startOptionalServices();
      });
    } catch (error, stackTrace) {
      log('Could not open local storage', error: error, stackTrace: stackTrace);
      if (mounted) setState(() => _startupFailed = true);
    }
  }

  Future<HydratedStorageDirectory> _storageDirectory() async {
    if (kIsWeb) return HydratedStorageDirectory.web;
    final directory = await getApplicationDocumentsDirectory();
    return HydratedStorageDirectory(directory.path);
  }

  Future<void> _signalAndroidStartup(String method) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _startupChannel.invokeMethod<void>(method);
    } on PlatformException catch (error, stackTrace) {
      log(
        'Android startup signal failed',
        error: error,
        stackTrace: stackTrace,
      );
    } on MissingPluginException catch (error, stackTrace) {
      log(
        'Android startup bridge unavailable',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  void _startOptionalServices() {
    if (kIsWeb) return;
    final platform = defaultTargetPlatform;
    if (platform == TargetPlatform.android) {
      unawaited(
        _runOptionalService('background tasks', () async {
          await BackgroundTasks.initialize();
          await BackgroundTasks.scheduleTasks();
        }),
      );
    }
    if (const {
      TargetPlatform.android,
      TargetPlatform.iOS,
      TargetPlatform.macOS,
    }.contains(platform)) {
      unawaited(
        _runOptionalService(
          'notifications',
          NotificationRepository.notificationInit,
        ),
      );
    }
  }

  Future<void> _runOptionalService(
    String name,
    Future<void> Function() initialize,
  ) async {
    try {
      await initialize();
    } catch (error, stackTrace) {
      log('Could not initialize $name', error: error, stackTrace: stackTrace);
    }
  }

  void _retryStartup() {
    _progressNotifier.value = 0.0;
    setState(() => _startupFailed = false);
    unawaited(_initApp());
  }

  @override
  void dispose() {
    _progressNotifier.dispose();
    _statusNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prefs = _prefs;
    if (prefs != null) {
      return AppProviders.initProviders(const BudgetWise(), prefs);
    }

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: _startupFailed
          ? Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'BudgetWise could not open your local data.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _retryStartup,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),
            )
          : InitializationLoadingScreen(
              progressNotifier: _progressNotifier,
              statusNotifier: _statusNotifier,
            ),
    );
  }
}

class BudgetWise extends StatefulWidget {
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();
  const BudgetWise({super.key});

  @override
  State<BudgetWise> createState() => _BudgetWiseState();
}

class _BudgetWiseState extends State<BudgetWise> {
  @override
  Widget build(BuildContext context) {
    return BlocBuilder<SettingsBloc, SettingsState>(
      builder: (context, state) {
        String initialRoute = MainScreen.routeName;
        //! un-comment after redesign onBoradingScreens
        // if (!state.model.isOnboardingCompleted) {
        //   initialRoute = OnboardingScreen.routeName;
        // } else if (state.model.localAuthEnabled) {
        //   initialRoute = LocalAuthScreen.routeName;
        // }
        return ToastificationWrapper(
          child: MaterialApp(
            navigatorKey: BudgetWise.navigatorKey,
            onGenerateTitle: (context) =>
                AppLocalizations.of(context)!.appTitle,
            debugShowCheckedModeBanner: false,
            theme: AppTheme.darkTheme,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: const [Locale('en'), Locale('ar')],
            locale: Locale(state.model.language),
            onGenerateRoute: Routes.onGenerateRoutes(context),
            initialRoute: initialRoute,
          ),
        );
      },
    );
  }
}
