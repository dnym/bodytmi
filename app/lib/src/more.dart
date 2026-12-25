import 'dart:io';

import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'about.dart';
import 'assistant.dart';
import 'backup.dart';
import 'clear_data.dart';
import 'day_timers.dart';
import 'diet_plan.dart';
import 'goals.dart';
import 'health_connect.dart';
import 'gyms.dart';
import 'journal.dart';
import 'l10n/strings.dart';
import 'language.dart';
import 'lock.dart';
import 'practice.dart';
import 'profile.dart';
import 'profile_facts.dart';
import 'sleep.dart';
import 'csv_import.dart';
import 'measures.dart';
import 'training_catalog.dart';
import 'widgets.dart';

/// The More tab: the other areas, the lock choice and profile tools.
final class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final profile = ProfileScope.of(context);
    final s = S.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
          child: SectionLabel(s.areas),
        ),
        _AreaGrid(
          areas: [
            (
              Icons.bedtime_outlined,
              s.areaSleep,
              s.areaSleepHint,
              () => openSleep(context),
            ),
            (
              Icons.edit_note,
              s.areaJournal,
              s.areaJournalHint,
              () => openJournal(context),
            ),
            (
              Icons.self_improvement,
              s.areaPractices,
              s.areaPracticesHint,
              () => openPractices(context),
            ),
            (
              Icons.timer_outlined,
              s.dayTimers,
              s.dayTimersHint,
              () => openDayTimers(context),
            ),
            (
              Icons.flag_outlined,
              s.areaGoals,
              s.areaGoalsHint,
              () => openGoals(context),
            ),
            (
              Icons.pie_chart_outline,
              s.areaDietPlan,
              s.areaDietPlanHint,
              () => openDietPlan(context),
            ),
            (
              Icons.straighten,
              s.measuresTitle,
              s.measuresShortHint,
              () => openMeasures(context),
            ),
            (
              Icons.forum_outlined,
              s.assistantTitle,
              s.assistantHint,
              () => openAssistant(context),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SectionCard(
          title: s.setupAndData,
          child: Column(
            children: [
              for (final (icon, title, subtitle, open) in [
                (
                  Icons.person_outline,
                  s.aboutYou,
                  s.aboutYouHint,
                  () => openProfileFacts(context),
                ),
                (
                  Icons.fitness_center_outlined,
                  s.gymsAndEquipment,
                  s.gymsAndEquipmentHint,
                  () => openGyms(context),
                ),
                (
                  Icons.directions_walk,
                  s.healthConnectSteps,
                  s.healthConnectStepsHint,
                  () => openHealthConnect(context),
                ),
                (
                  Icons.trending_up,
                  s.progressionRules,
                  s.progressionRulesHint,
                  () => openProgressionRules(context),
                ),
                (
                  Icons.category_outlined,
                  s.exerciseGroups,
                  s.exerciseGroupsHint,
                  () => openExerciseGroups(context),
                ),
                (
                  Icons.table_view_outlined,
                  s.importCsv,
                  s.importCsvHint,
                  () => openCsvImport(context),
                ),
                (
                  Icons.delete_sweep_outlined,
                  s.clearData,
                  s.clearDataHint,
                  () => openClearData(context),
                ),
              ])
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(icon),
                  title: Text(title),
                  subtitle: Text(subtitle),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: open,
                ),
            ],
          ),
        ),
        const LanguageSection(),
        const LockSection(),
        BackupSection(
          recoveryDirectory: () async =>
              '${File(profile.path).parent.path}/recovery',
        ),
        SectionCard(
          title: s.profile,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Muted(profile.path),
              if (kDebugMode) ...[
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => _loadDemo(context, profile),
                  child: Text(s.replaceWithDemo),
                ),
              ],
            ],
          ),
        ),
        const AboutSection(),
      ],
    );
  }

  Future<void> _loadDemo(BuildContext context, ProfileClient profile) async {
    final s = S.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.replaceWithDemoTitle),
        content: Text(s.replaceWithDemoBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.replace),
          ),
        ],
      ),
    );
    if (confirmed == true) await profile.replaceWithDemo();
  }
}

final class _LockOption extends StatelessWidget {
  const _LockOption(
    this.title,
    this.subtitle, {
    this.selected = false,
    this.onTap,
  });
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: selected ? null : onTap,
      child: Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? scheme.primary : scheme.outlineVariant,
          ),
          color: selected ? scheme.secondaryContainer : null,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              selected ? Icons.radio_button_checked : Icons.radio_button_off,
              color: selected ? scheme.primary : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Muted(subtitle),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The lock choice (D24): none, device unlock or passphrase.
final class LockSection extends StatefulWidget {
  const LockSection({super.key});

  @override
  State<LockSection> createState() => _LockSectionState();
}

final class _LockSectionState extends State<LockSection> {
  bool busy = false;

  @override
  Widget build(BuildContext context) {
    final profile = ProfileScope.of(context);
    final mode = profile.lock;
    final s = S.of(context);
    return SectionCard(
      title: s.lock,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _LockOption(
            s.noLock,
            s.noLockHint,
            selected: mode == LockMode.none,
            onTap: busy ? null : () => _choose(LockMode.none),
          ),
          _LockOption(
            s.deviceUnlock,
            s.deviceUnlockHint,
            selected: mode == LockMode.device,
            onTap: busy ? null : () => _choose(LockMode.device),
          ),
          _LockOption(
            s.passphrase,
            s.passphraseHint,
            selected: mode == LockMode.passphrase,
            onTap: busy ? null : () => _choose(LockMode.passphrase),
          ),
          if (mode == LockMode.passphrase)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: busy ? null : () => _choose(LockMode.passphrase),
                child: Text(s.changePassphrase),
              ),
            ),
          if (mode != LockMode.none)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Expanded(child: Text(s.lockAgainAfter)),
                  DropdownButton<Duration>(
                    value: profile.relockAfter,
                    onChanged: busy
                        ? null
                        : (d) => d == null ? null : profile.setRelockAfter(d),
                    items: [
                      for (final d in relockChoices)
                        DropdownMenuItem(
                          value: d,
                          child: Text(
                            d == Duration.zero
                                ? s.immediately
                                : d.inHours >= 1
                                ? '${d.inHours} h'
                                : '${d.inMinutes} min',
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          if (busy)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: LinearProgressIndicator(),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Muted(s.lockEncryptionNote),
          ),
        ],
      ),
    );
  }

  Future<void> _choose(LockMode next) async {
    final profile = ProfileScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final s = S.of(context);
    String? passphrase;
    switch (next) {
      case LockMode.passphrase:
        passphrase = await showDialog<String>(
          context: context,
          builder: (_) => const _PassphraseDialog(),
        );
        if (passphrase == null) return;
      case LockMode.device:
        if (!await _confirm(
          s.useDeviceUnlockTitle,
          s.useDeviceUnlockBody,
          s.useDeviceUnlock,
        )) {
          return;
        }
      case LockMode.none:
        if (!await _confirm(
          s.removeLockTitle,
          s.removeLockBody,
          s.removeLock,
        )) {
          return;
        }
    }
    setState(() => busy = true);
    try {
      await profile.setLock(next, passphrase: passphrase);
      messenger.showSnackBar(
        SnackBar(
          content: Text(switch (next) {
            LockMode.none => s.lockRemoved,
            LockMode.device => s.lockedWithDevice,
            LockMode.passphrase => s.lockedWithPassphrase,
          }),
        ),
      );
    } on BodyTmiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> _confirm(String title, String body, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(S.of(context).cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ==
      true;
}

final class _PassphraseDialog extends StatefulWidget {
  const _PassphraseDialog();

  @override
  State<_PassphraseDialog> createState() => _PassphraseDialogState();
}

final class _PassphraseDialogState extends State<_PassphraseDialog> {
  final first = TextEditingController();
  final second = TextEditingController();
  String? problem;

  @override
  void dispose() {
    first.dispose();
    second.dispose();
    super.dispose();
  }

  void _done() {
    final s = S.of(context);
    if (first.text.runes.length < 8) {
      setState(() => problem = s.passphraseTooShort);
    } else if (first.text != second.text) {
      setState(() => problem = s.passphrasesDiffer);
    } else {
      Navigator.pop(context, first.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      title: Text(s.setPassphrase),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: first,
            obscureText: true,
            autofocus: true,
            decoration: InputDecoration(labelText: s.passphrase),
          ),
          TextField(
            controller: second,
            obscureText: true,
            onSubmitted: (_) => _done(),
            decoration: InputDecoration(labelText: s.repeatPassphrase),
          ),
          const SizedBox(height: 12),
          Muted(s.passphraseWarning),
          if (problem != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                problem!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.cancel),
        ),
        FilledButton(onPressed: _done, child: Text(s.lockAction)),
      ],
    );
  }
}

/// The app's language: the phone's, English or Swedish. Kept on this phone.
final class LanguageSection extends StatelessWidget {
  const LanguageSection({super.key});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final path = ProfileScope.of(context).path;
    return SectionCard(
      title: s.language,
      child: ValueListenableBuilder(
        valueListenable: appLanguage,
        builder: (context, language, _) => SegmentedButton<AppLanguage>(
          segments: [
            ButtonSegment(
              value: AppLanguage.phone,
              label: Text(s.languagePhone),
            ),
            // Each language is named in itself.
            const ButtonSegment(
              value: AppLanguage.english,
              label: Text('English'),
            ),
            const ButtonSegment(
              value: AppLanguage.swedish,
              label: Text('Svenska'),
            ),
          ],
          selected: {language},
          showSelectedIcon: false,
          onSelectionChanged: (v) => LanguageSettings.save(path, v.single),
        ),
      ),
    );
  }
}

/// The areas of the app beyond the tabs, as tiles: places to go, not
/// settings.
final class _AreaGrid extends StatelessWidget {
  const _AreaGrid({required this.areas});
  final List<(IconData, String, String, VoidCallback)> areas;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget tile((IconData, String, String, VoidCallback) a) {
      final (icon, title, subtitle, open) = a;
      return Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: open,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: scheme.primaryContainer,
                  foregroundColor: scheme.onPrimaryContainer,
                  child: Icon(icon),
                ),
                const SizedBox(height: 10),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Muted(subtitle),
              ],
            ),
          ),
        ),
      );
    }

    // Two per row, equally tall; an odd last tile keeps half the width.
    return Column(
      children: [
        for (var i = 0; i < areas.length; i += 2)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: tile(areas[i])),
                  const SizedBox(width: 8),
                  Expanded(
                    child: i + 1 < areas.length
                        ? tile(areas[i + 1])
                        : const SizedBox(),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
