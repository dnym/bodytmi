import 'dart:async';
import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';

import 'body.dart';
import 'body_entry.dart';
import 'day_timers.dart';
import 'food.dart';
import 'format.dart';
import 'help.dart';
import 'l10n/strings.dart';
import 'language.dart';
import 'health_connect.dart' show refreshStepsQuietly;
import 'measure_reminder.dart' show showDueMeasurements;
import 'reminders.dart';
import 'more.dart';
import 'my_foods.dart' show importSharedBytes;
import 'shared_file.dart';
import 'profile.dart';
import 'quick_entry.dart';
import 'theme.dart';
import 'today.dart';
import 'train.dart';

final class BodyTmiApp extends StatelessWidget {
  const BodyTmiApp({super.key, required this.profile, this.clock});

  final ProfileClient profile;

  /// Fixed time for tests and screenshots.
  final DateTime? clock;

  @override
  Widget build(BuildContext context) => ProfileScope(
    profile: profile,
    child: localizedApp(
      (locale) => MaterialApp(
        title: 'BodyTMI',
        debugShowCheckedModeBanner: false,
        locale: locale,
        supportedLocales: appSupportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        theme: appTheme(Brightness.light),
        darkTheme: appTheme(Brightness.dark),
        // Android draws apps behind the system navigation bar (edge to
        // edge); keep every screen, sheet and dialog above it.
        builder: (context, child) => KeepAboveSystemBars(child: child!),
        home: HomeShell(clock: clock),
      ),
    ),
  );
}

/// Design A: five fixed destinations in a bottom navigation bar.
final class HomeShell extends StatefulWidget {
  const HomeShell({super.key, this.clock});
  final DateTime? clock;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

final class _HomeShellState extends State<HomeShell> {
  int index = 0;
  bool _stepsRefreshed = false;

  /// The day the Food tab shows, as days from today; Log food logs there.
  final foodDay = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    // A recipe file opened with or shared to BodyTMI: imported (after its
    // preview) once the app is unlocked and showing.
    listenForSharedFiles();
    sharedFileArrived.addListener(_takeSharedFile);
    tappedReminder.addListener(_openReminder);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _takeSharedFile();
      _openReminder();
      if (Platform.isAndroid) {
        if (notifier case final LocalNotifier n) unawaited(n.listen());
      }
      if (mounted) loadMeals(ProfileScope.of(context));
    });
  }

  Future<void> _takeSharedFile() async {
    final bytes = await takeSharedFile();
    if (bytes == null || !mounted) return;
    await importSharedBytes(context, bytes);
  }

  /// Opens the entry sheet of a tapped measurement reminder, after
  /// unlocking when the profile is locked.
  Future<void> _openReminder() async {
    final payload = tappedReminder.value;
    if (payload == null || !mounted) return;
    tappedReminder.value = null;
    if (payload == dayTimerPayload) {
      await openDayTimers(context);
      return;
    }
    await showDueMeasurements(
      context,
      measurementsOf(payload),
      clock: widget.clock,
    );
  }

  Timer? _reminders;

  @override
  void dispose() {
    _reminders?.cancel();
    tappedReminder.removeListener(_openReminder);
    sharedFileArrived.removeListener(_takeSharedFile);
    foodDay.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Health Connect exists only on Android phones (not in tests).
    if (!_stepsRefreshed && Platform.isAndroid) {
      _stepsRefreshed = true;
      final profile = ProfileScope.of(context);
      refreshStepsQuietly(profile);
      refreshRemindersQuietly(profile);
      unawaited(syncDayTimerChimes(profile).catchError((_) {}));
    } else if (Platform.isAndroid) {
      // Something was logged: it may no longer be due.
      final profile = ProfileScope.of(context);
      if (movesReminders(profile.lastWrite)) {
        _reminders?.cancel();
        _reminders = Timer(
          const Duration(seconds: 3),
          () => refreshRemindersQuietly(profile),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.clock ?? DateTime.now();
    final s = S.of(context);
    final titles = [s.tabToday, s.tabTrain, s.tabFood, s.tabBody, s.tabMore];
    final screens = [
      TodayScreen(
        clock: widget.clock,
        openTab: (i) => setState(() => index = i),
      ),
      const TrainScreen(),
      FoodScreen(clock: widget.clock, dayOffset: foodDay),
      BodyScreen(clock: widget.clock),
      const MoreScreen(),
    ];
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 72,
        actions: [
          if (index == 1)
            const Padding(
              padding: EdgeInsets.only(right: 8),
              child: HelpButton(HelpTopic.training),
            ),
          if (index == 3)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: IconButton.filledTonal(
                tooltip: s.logBody,
                onPressed: () => showBodyEntry(context, clock: widget.clock),
                icon: const Icon(Icons.add),
              ),
            ),
          if (index == 0)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: IconButton.filledTonal(
                tooltip: s.quickAdd,
                onPressed: () => showQuickAdd(context, clock: widget.clock),
                icon: const Icon(Icons.add),
              ),
            ),
        ],
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(titles[index]),
            if (index == 0)
              Text(
                Fmt.of(context).longDate(now),
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.of(context).muted,
                ),
              ),
          ],
        ),
      ),
      body: IndexedStack(index: index, children: screens),
      floatingActionButton: index == 2
          ? FloatingActionButton.extended(
              onPressed: () => openFoodEntry(
                context,
                clock: widget.clock,
                day: foodDay.value == 0
                    ? null
                    : DateTime(now.year, now.month, now.day + foodDay.value),
              ),
              icon: const Icon(Icons.add),
              label: Text(s.addFood),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) => setState(() => index = i),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.wb_sunny_outlined),
            selectedIcon: const Icon(Icons.wb_sunny),
            label: s.tabToday,
          ),
          NavigationDestination(
            icon: const Icon(Icons.fitness_center_outlined),
            selectedIcon: const Icon(Icons.fitness_center),
            label: s.tabTrain,
          ),
          NavigationDestination(
            icon: const Icon(Icons.restaurant_outlined),
            selectedIcon: const Icon(Icons.restaurant),
            label: s.tabFood,
          ),
          NavigationDestination(
            icon: const Icon(Icons.show_chart_outlined),
            selectedIcon: const Icon(Icons.show_chart),
            label: s.tabBody,
          ),
          NavigationDestination(
            icon: const Icon(Icons.more_horiz),
            label: s.tabMore,
          ),
        ],
      ),
    );
  }
}

/// Pads the whole app above the system navigation bar (three-button or
/// gesture), filling the strip below with the background colour. The
/// keyboard inset is reduced by the same amount, so sheets sit on the
/// keyboard without an extra gap.
final class KeepAboveSystemBars extends StatelessWidget {
  const KeepAboveSystemBars({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final bottom = media.viewPadding.bottom;
    return ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: MediaQuery(
          data: media.copyWith(
            padding: media.padding.copyWith(bottom: 0),
            viewPadding: media.viewPadding.copyWith(bottom: 0),
            viewInsets: media.viewInsets.copyWith(
              bottom: (media.viewInsets.bottom - bottom).clamp(
                0,
                double.infinity,
              ),
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}
