import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:bodytmi_storage/bodytmi_storage.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'l10n/strings.dart';
import 'language.dart';
import 'lock.dart';
import 'profile.dart';
import 'theme.dart';
import 'widgets.dart';

/// Opens the profile at [path], asking for the passphrase or device unlock
/// first when it is encrypted, then shows the app. A locked profile locks
/// again when the app returns after [ProfileClient.relockAfter] away (at
/// once when that is zero): the store is closed and the key forgotten.
final class BodyTmiRoot extends StatefulWidget {
  const BodyTmiRoot({
    super.key,
    required this.path,
    required this.keyStore,
    this.clock,
    this.now,
  });

  final String path;
  final DeviceKeyStore keyStore;
  final DateTime? clock;

  /// Wall clock for the away timer; tests inject one.
  final DateTime Function()? now;

  @override
  State<BodyTmiRoot> createState() => _BodyTmiRootState();
}

final class _BodyTmiRootState extends State<BodyTmiRoot>
    with WidgetsBindingObserver {
  ProfileClient? profile;
  LockMode? mode;

  /// The profile is locked with its screens kept behind the unlock screen.
  bool locked = false;
  late final away = AwayTimer(now: widget.now);
  bool _locking = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    profile?.close();
    super.dispose();
  }

  Future<void> _start() async {
    LanguageSettings.load(widget.path);
    final saved = await LockSettings.read(widget.path);
    if (!profileEncrypted(widget.path)) {
      final p = await ProfileClient.open(
        widget.path,
        keyStore: widget.keyStore,
      );
      if (saved != LockMode.none) {
        await LockSettings.write(widget.path, LockMode.none);
      }
      setState(() => profile = p);
      return;
    }
    setState(() => mode = saved == LockMode.none ? LockMode.passphrase : saved);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final p = profile;
    switch (state) {
      case AppLifecycleState.hidden || AppLifecycleState.paused:
        if (p == null || p.lock == LockMode.none) return;
        away.left();
        if (p.relockAfter == Duration.zero) _lock();
      case AppLifecycleState.resumed:
        final gone = away.returned();
        if (p != null && p.lock != LockMode.none && gone >= p.relockAfter) {
          _lock();
        }
      default:
    }
  }

  /// Locks: the screens stay (hidden, not painted) so unsaved work and the
  /// place in the app survive; the store closes and the key is forgotten.
  Future<void> _lock() async {
    final p = profile;
    if (p == null || locked || _locking) return;
    _locking = true;
    try {
      // Nothing typed into a hidden field while locked.
      FocusManager.instance.primaryFocus?.unfocus();
      setState(() {
        locked = true;
        mode = p.lock;
        _generation++;
      });
      await p.suspend();
    } finally {
      _locking = false;
    }
  }

  void _unlocked(ProfileClient p) {
    final kept = profile;
    setState(() {
      if (kept == null) {
        profile = p;
      } else {
        kept.resumeFrom(p);
      }
      locked = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = profile;
    if (p != null) {
      // One shape whether locked or not, so the app keeps its state.
      return Stack(
        textDirection: TextDirection.ltr,
        fit: StackFit.expand,
        children: [
          Visibility(
            visible: !locked,
            maintainState: true,
            child: BodyTmiApp(profile: p, clock: widget.clock),
          ),
          // Back must not reach the screens kept behind the lock.
          if (locked) _unlockApp(blockBack: true),
        ],
      );
    }
    return _unlockApp();
  }

  Widget _unlockApp({bool blockBack = false}) {
    return localizedApp(
      (locale) => MaterialApp(
        title: 'BodyTMI',
        debugShowCheckedModeBanner: false,
        locale: locale,
        supportedLocales: appSupportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        theme: appTheme(Brightness.light),
        darkTheme: appTheme(Brightness.dark),
        builder: (context, child) => KeepAboveSystemBars(child: child!),
        home: mode == null
            ? const Scaffold(body: Center(child: CircularProgressIndicator()))
            : PopScope(
                canPop: !blockBack,
                child: UnlockScreen(
                  key: ValueKey(_generation),
                  path: widget.path,
                  mode: mode!,
                  keyStore: widget.keyStore,
                  onUnlocked: _unlocked,
                ),
              ),
      ),
    );
  }
}

/// Asks for the passphrase, or runs device unlock, for an encrypted profile.
/// Both are offered: the saved mode only decides which comes first.
final class UnlockScreen extends StatefulWidget {
  const UnlockScreen({
    super.key,
    required this.path,
    required this.mode,
    required this.keyStore,
    required this.onUnlocked,
  });

  final String path;
  final LockMode mode;
  final DeviceKeyStore keyStore;
  final ValueChanged<ProfileClient> onUnlocked;

  @override
  State<UnlockScreen> createState() => _UnlockScreenState();
}

final class _UnlockScreenState extends State<UnlockScreen>
    with WidgetsBindingObserver {
  final passphrase = TextEditingController();
  String? problem;
  bool busy = false;
  bool hidden = true;

  bool _prompted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _autoPrompt());
  }

  /// Device unlock prompts on its own only while the app is on screen, never
  /// while it is in the background (a phone in a pocket).
  void _autoPrompt() {
    final state = WidgetsBinding.instance.lifecycleState;
    if (!mounted || _prompted || widget.mode != LockMode.device) return;
    if (state != null && state != AppLifecycleState.resumed) return;
    _prompted = true;
    _device();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _autoPrompt();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    passphrase.dispose();
    super.dispose();
  }

  Future<void> _open(ProfileKey key, LockMode mode) async {
    final profile = await ProfileClient.open(
      widget.path,
      key: key,
      lock: mode,
      keyStore: widget.keyStore,
    );
    await LockSettings.write(widget.path, mode);
    widget.onUnlocked(profile);
  }

  Future<void> _device() async {
    final noKey = S.of(context).noDeviceKey;
    setState(() {
      busy = true;
      problem = null;
    });
    try {
      final key = await widget.keyStore.read();
      if (key == null) {
        throw BodyTmiException('locked', noKey);
      }
      await _open(ProfileKey.fromText(key), LockMode.device);
    } on BodyTmiException catch (e) {
      if (mounted) setState(() => problem = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _passphrase() async {
    setState(() {
      busy = true;
      problem = null;
    });
    try {
      await _open(ProfileKey.fromText(passphrase.text), LockMode.passphrase);
    } on BodyTmiException catch (e) {
      if (mounted) setState(() => problem = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final device = widget.mode == LockMode.device;
    final s = S.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    Icons.lock_outline,
                    size: 48,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    s.appLocked,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (device) ...[
                    FilledButton.icon(
                      onPressed: busy ? null : _device,
                      icon: const Icon(Icons.fingerprint),
                      label: Text(s.unlock),
                    ),
                    const SizedBox(height: 24),
                    Muted(s.enterPassphraseInstead),
                    const SizedBox(height: 8),
                  ],
                  TextField(
                    controller: passphrase,
                    obscureText: hidden,
                    autofocus: !device,
                    onSubmitted: (_) => busy ? null : _passphrase(),
                    decoration: InputDecoration(
                      labelText: s.passphrase,
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        tooltip: hidden ? s.show : s.hide,
                        onPressed: () => setState(() => hidden = !hidden),
                        icon: Icon(
                          hidden ? Icons.visibility : Icons.visibility_off,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  (device ? OutlinedButton.new : FilledButton.new)(
                    onPressed: busy ? null : _passphrase,
                    child: Text(s.unlockWithPassphrase),
                  ),
                  if (!device) ...[
                    const SizedBox(height: 12),
                    TextButton.icon(
                      onPressed: busy ? null : _device,
                      icon: const Icon(Icons.fingerprint),
                      label: Text(s.useDeviceUnlock),
                    ),
                  ],
                  if (problem != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Text(
                        problem!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  if (busy)
                    const Padding(
                      padding: EdgeInsets.only(top: 16),
                      child: Center(child: CircularProgressIndicator()),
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
