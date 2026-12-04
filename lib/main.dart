import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart'
    show FlutterQuillLocalizations;
import 'package:mobo_todo/core/providers/logout_view_model.dart';
import 'package:mobo_todo/core/services/fresh_install_guard.dart';
import 'package:mobo_todo/core/services/session_service.dart';
import 'package:mobo_todo/core/theme/theme_provider.dart';
import 'package:mobo_todo/features/company/providers/company_provider.dart';
import 'package:mobo_todo/features/login/pages/credentials_screen.dart';
import 'package:mobo_todo/features/profile/providers/profile_provider.dart';
import 'package:mobo_todo/features/settings/providers/settings_provider.dart';
import 'package:mobo_todo/core/theme/app_theme.dart';
import 'package:mobo_todo/features/onboarding/splashscreen.dart';
import 'package:mobo_todo/features/activity%20screen/provider/activity_provider.dart';
import 'package:mobo_todo/features/activity%20screen/provider/old_acitivity_provider.dart';
import 'package:mobo_todo/features/addTask%20screen/provider/personal_stage_provider.dart';
import 'package:mobo_todo/features/dashboard%20screen/provider/dash_board_provider.dart';
import 'package:mobo_todo/features/addTask%20screen/provider/tag_provider.dart';
import 'package:mobo_todo/features/addTask%20screen/provider/add_task_provider.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_details_provider.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_provider.dart';
import 'package:mobo_todo/core/globalkey/global_keys.dart';
import 'package:provider/provider.dart';

/// Dismisses the keyboard on every navigation.
///
/// A field left focused when a screen is pushed (e.g. the task list's search
/// box) keeps that focus while the new screen sits on top of it. Popping back
/// then hands focus straight back to it, so the keyboard silently reopens
/// behind whatever screen comes back into view — most visibly, task detail
/// back to the task list. Closing it on both the push and the pop covers
/// every screen in the app rather than each one unfocusing before it
/// navigates away.
class _KeyboardDismissingNavigatorObserver extends NavigatorObserver {
  void _unfocus() => FocusManager.instance.primaryFocus?.unfocus();

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _unfocus();

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _unfocus();
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Before anything reads saved sessions or passwords.
  await FreshInstallGuard.run();
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),

        ChangeNotifierProvider(create: (context) => DashBoardProvider()),
        ChangeNotifierProvider(create: (context) => TaskProvider()),
        ChangeNotifierProvider(create: (context) => TagProvider()),
        ChangeNotifierProvider(create: (context) => AddTaskProvider()),
        ChangeNotifierProvider(create: (context) => TaskDetailsProvider()),
        ChangeNotifierProvider(create: (context) => PersonalStageProvider()),
        ChangeNotifierProvider(create: (context) => ActivityProvider()),
        ChangeNotifierProvider(create: (context) => OldAcitivityProvider()),
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ChangeNotifierProvider(create: (_) => ProfileProvider()),
        ChangeNotifierProvider(create: (_) => LogoutViewModel()),
        ChangeNotifierProvider<SessionService>.value(
          value: SessionService.instance,
        ),
        // Provide CompanyProvider globally and initialize companies on app start
        ChangeNotifierProvider(
          create: (_) {
            final p = CompanyProvider();
            // Kick off initial load from server; will show loading in selector
            p.initialize();
            return p;
          },
        ),
      ],
      child: MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    return Consumer<ThemeProvider>(
      builder: (context, provider, child) {
        return MaterialApp(
          scaffoldMessengerKey: scaffoldMessengerKey,
          navigatorObservers: [_KeyboardDismissingNavigatorObserver()],
          debugShowCheckedModeBanner: false,
          // Tapping anywhere that isn't another tappable widget (including
          // another text field, which wins the gesture and takes focus itself)
          // drops focus from the current field, for every screen at once.
          builder: (context, child) => GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
            child: child,
          ),
          title: 'Mobo todo App',
          // The task description editor is a QuillEditor/QuillSimpleToolbar
          // pair, which looks up FlutterQuillLocalizations.delegate from the
          // ambient Localizations — without it in the app, opening a task
          // for edit throws a "no Localizations found" error the moment the
          // toolbar builds.
          localizationsDelegates: const [
            FlutterQuillLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: provider.themeMode,
          // Entry decides between login flow and home based on saved session
          home: SplashScreen(),
          onGenerateRoute: (settings) {
            if (settings.name == '/login') {
              final args = settings.arguments as Map<String, dynamic>?;
              return MaterialPageRoute(
                builder: (_) => CredentialsScreen(
                  url: (args?['url'] ?? '') as String,
                  database: (args?['database'] ?? '') as String,
                ),
              );
            }
            return null;
          },
        );
      },
    );
  }
}
