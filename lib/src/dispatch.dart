import 'package:bodytmi_core/bodytmi_core.dart';

import 'assistant_commands.dart';
import 'commands.dart';
import 'daily_commands.dart';
import 'exercise_dataset_commands.dart';
import 'food_commands.dart';
import 'planning_commands.dart';
import 'removal_commands.dart';
import 'sleep_commands.dart';
import 'day_timer_commands.dart';
import 'stats_commands.dart';
import 'stored_commands.dart';

/// Whether [command] (`<group> <action>`) is a known command.
bool isCommand(String command) =>
    commandNames.contains(command) ||
    storedCommandNames.contains(command) ||
    foodCommandNames.contains(command) ||
    exerciseDatasetCommandNames.contains(command) ||
    sleepCommandNames.contains(command) ||
    dailyCommandNames.contains(command) ||
    planningCommandNames.contains(command) ||
    removalCommandNames.contains(command) ||
    statsCommandNames.contains(command) ||
    dayTimerCommandNames.contains(command) ||
    assistantCommandNames.contains(command);

/// Runs one JSON command in this process, as the CLI does: the same
/// request and response envelopes, errors as [BodyTmiException].
Future<Map<String, Object?>> executeCommand(
  String command,
  Map<String, Object?> request,
) async {
  if (assistantCommandNames.contains(command))
    return executeAssistant(command, request);
  if (dayTimerCommandNames.contains(command))
    return executeDayTimer(command, request);
  if (statsCommandNames.contains(command))
    return executeStats(command, request);
  if (planningCommandNames.contains(command))
    return executePlanning(command, request);
  if (removalCommandNames.contains(command))
    return executeRemoval(command, request);
  if (dailyCommandNames.contains(command))
    return executeDaily(command, request);
  if (sleepCommandNames.contains(command))
    return executeSleep(command, request);
  if (foodCommandNames.contains(command)) return executeFood(command, request);
  if (exerciseDatasetCommandNames.contains(command))
    return executeExerciseDataset(command, request);
  if (storedCommandNames.contains(command))
    return executeStored(command, request);
  if (commandNames.contains(command))
    return const Commands().execute(command, request);
  throw const BodyTmiException('usage', 'Unknown command/option. Use --help.');
}
