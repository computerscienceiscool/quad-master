import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'services/storage_service.dart';
import 'services/notification_service.dart';
import 'services/quick_actions_service.dart';
import 'models/app_state.dart';
import 'screens/home_screen.dart';
import 'screens/setup_screen.dart';

/// Clears the undo offer when the user changes screen. Dialogs, bottom
/// sheets and popup menus are not screens, so opening and closing them
/// keeps it.
class UndoClearingObserver extends NavigatorObserver {
  final AppState appState;

  UndoClearingObserver(this.appState);

  @override
  void didPush(Route route, Route? previousRoute) => _screenChanged(route);

  @override
  void didPop(Route route, Route? previousRoute) => _screenChanged(route);

  void _screenChanged(Route route) {
    if (route is! PageRoute) return;
    final pending = appState.lastCompletedTask;
    if (pending == null) return;

    // The navigator reports routes while it builds, and listeners must not
    // be notified during a build, so clear once it is done. A completion
    // made in the meantime keeps its undo.
    scheduleMicrotask(() {
      if (identical(appState.lastCompletedTask, pending)) {
        appState.clearUndoState();
      }
    });
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await runQuadMaster();
}

/// Open storage and run the app. If that fails, run [StartupErrorApp],
/// which shows the reason and runs this again on Retry.
///
/// [openStorage] and [createNotifications] supply the services (defaults:
/// Hive storage and the platform notifications), and [runWidget] shows the
/// root widget (default: runApp).
Future<void> runQuadMaster({
  Future<StorageService> Function() openStorage = _openStorage,
  NotificationService Function()? createNotifications,
  void Function(Widget app) runWidget = runApp,
}) async {
  final StorageService storageService;
  try {
    storageService = await openStorage();
  } catch (e, stack) {
    debugPrint('Quad Master could not start: $e\n$stack');
    runWidget(StartupErrorApp(
      error: e,
      onRetry: () => runQuadMaster(
        openStorage: openStorage,
        createNotifications: createNotifications,
        runWidget: runWidget,
      ),
    ));
    return;
  }

  final notificationService =
      (createNotifications ?? NotificationService.new)();

  runWidget(QuadMasterRoot(
    storage: storageService,
    notifications: notificationService,
  ));

  // Set up notifications without holding up the first frame. Scheduling
  // waits for this to finish, and it never throws.
  unawaited(notificationService.init());
}

/// Open the Hive storage
Future<StorageService> _openStorage() async {
  await StorageService.initHive();
  final storageService = StorageService();
  await storageService.init();
  return storageService;
}

ThemeData _buildTheme() => ThemeData(
      useMaterial3: true,
      fontFamily: 'Roboto',
      colorScheme: ColorScheme.fromSeed(
        seedColor: Colors.amber,
        brightness: Brightness.light,
      ),
    );

/// The app with its state, created from [storage] and [notifications]
class QuadMasterRoot extends StatelessWidget {
  const QuadMasterRoot({
    super.key,
    required this.storage,
    required this.notifications,
  });

  final StorageService storage;
  final NotificationService notifications;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => AppState(storage, notifications),
        ),
      ],
      child: const QuadMasterApp(),
    );
  }
}

class QuadMasterApp extends StatefulWidget {
  const QuadMasterApp({super.key});

  @override
  State<QuadMasterApp> createState() => _QuadMasterAppState();
}

class _QuadMasterAppState extends State<QuadMasterApp>
    with WidgetsBindingObserver {
  final QuickActionsService _quickActions = QuickActionsService();
  String? _initialQuickAction;
  UndoClearingObserver? _undoObserver;

  // Whether the app was hidden or paused since it was last resumed
  bool _wasAway = false;
  // The day of the last refresh made on resume
  DateTime _lastRefreshDay = _today();

  static DateTime _today() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    // Initialize quick actions
    _quickActions.initialize((String action) {
      if (!mounted) return;
      setState(() {
        _initialQuickAction = action;
      });
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        _wasAway = true;
      case AppLifecycleState.inactive:
        break;
      case AppLifecycleState.resumed:
        // The day may have changed while the app was away. Losing and
        // regaining focus on the same day (inactive, then resumed) needs
        // no refresh, which would also end the undo offer.
        final today = _today();
        if (_wasAway || today != _lastRefreshDay) {
          _lastRefreshDay = today;
          unawaited(context.read<AppState>().refreshForToday());
        }
        _wasAway = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AppState>(
      builder: (context, appState, child) {
        // One observer for the life of the navigator
        if (_undoObserver?.appState != appState) {
          _undoObserver = UndoClearingObserver(appState);
        }

        return MaterialApp(
          title: 'Quad Master',
          debugShowCheckedModeBanner: false,
          navigatorObservers: [_undoObserver!],
          theme: _buildTheme(),
          home: !appState.isInitialized
              ? const Center(child: CircularProgressIndicator())
              : appState.hasBoard
                  ? HomeScreen(initialAction: _initialQuickAction)
                  : const SetupScreen(),
        );
      },
    );
  }
}

/// Shown when the app cannot start, with the reason and a Retry button
class StartupErrorApp extends StatefulWidget {
  const StartupErrorApp({
    super.key,
    required this.error,
    required this.onRetry,
  });

  /// Why the app could not start
  final Object error;

  /// Tries to start the app again
  final Future<void> Function() onRetry;

  @override
  State<StartupErrorApp> createState() => _StartupErrorAppState();
}

class _StartupErrorAppState extends State<StartupErrorApp> {
  bool _retrying = false;

  Future<void> _retry() async {
    setState(() => _retrying = true);
    try {
      await widget.onRetry();
    } finally {
      // Still here when the retry failed too
      if (mounted) setState(() => _retrying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Quad Master',
      debugShowCheckedModeBanner: false,
      theme: _buildTheme(),
      home: Builder(
        builder: (context) {
          final textTheme = Theme.of(context).textTheme;
          return Scaffold(
            body: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(32),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Quad Master could not start',
                          style: textTheme.titleLarge,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        SelectableText(
                          '${widget.error}',
                          style: textTheme.bodyMedium,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 32),
                        FilledButton(
                          onPressed: _retrying ? null : _retry,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
