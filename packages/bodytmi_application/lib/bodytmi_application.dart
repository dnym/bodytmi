/// Headless use cases, usable from CLI and a future Flutter adapter.
library;

export 'src/training_service.dart';
export 'src/session_codec.dart';

// Preserve the application API while sharing timestamp validation with domain types.
export 'package:bodytmi_core/bodytmi_core.dart' show parseInstant;
export 'src/body_mass_service.dart';
export 'src/training_repository.dart';
export 'src/training_archive.dart';
export 'src/progression_decision.dart';
export 'src/followed_settings.dart';
export 'src/progression_anchor.dart';
export 'src/progression_evaluation.dart';
export 'src/role_progression_preview.dart';
export 'src/stored_progression_service.dart';
export 'src/progression_reconciliation.dart';
export 'src/reconciliation_receipt.dart';
export 'src/canonical_json.dart';
export 'src/program_service.dart';
export 'src/stored_body_mass_service.dart';
export 'src/effective_mass_service.dart';
export 'src/timing_service.dart';
export 'src/window_deadlines.dart';
export 'src/window_clock.dart';
export 'src/session_window_clock.dart';
export 'src/session_window_review.dart';
export 'src/window_checkpoint.dart';
export 'src/round_progress.dart';
export 'src/window_repeat_preview.dart';
export 'src/window_repeat_cursor.dart';
export 'src/window_repeat_execution.dart';
export 'src/execution_service.dart';
export 'src/training_analytics.dart';
export 'src/family_service.dart';
export 'src/catalog_service.dart';
export 'src/equipment_service.dart';
export 'src/gym_binding.dart';
export 'src/blueprint_service.dart';
export 'src/catalog_import_service.dart';
export 'src/observation_service.dart';
export 'src/observation_import_service.dart';
export 'src/csv_import_service.dart';
export 'src/diet_records.dart';
export 'src/food_service.dart';
export 'src/diary_service.dart';
export 'src/energy_calibration.dart';
export 'src/reference_service.dart';
export 'src/sleep_service.dart';
export 'src/sleep_import_service.dart';
export 'src/food_export.dart';
export 'src/food_import_service.dart';
export 'src/practice_service.dart';
export 'src/activity_service.dart';
export 'src/daily_metrics.dart';
export 'src/planning_service.dart';
export 'src/energy_service.dart';
export 'src/diet_service.dart';
export 'src/programme_service.dart';
export 'src/plan_service.dart';
export 'src/review_service.dart';
export 'src/body_service.dart';
export 'src/preset_service.dart';
export 'src/catalog_search.dart';
export 'src/save_back.dart';
export 'src/load_arrangement_status.dart';
export 'src/derived_target_graph_service.dart';

export 'src/contextual_records.dart';
export 'src/extended_records.dart';

export 'src/derived_workout_preview.dart';
export 'src/derived_plan_session.dart';

export 'src/repeat_checkpoint.dart';

export 'src/repeat_history.dart';
export 'src/lever_link.dart';
export 'src/lever_link_service.dart';
export 'src/link_retirement.dart';
export 'src/shared_lever_application.dart';
export 'src/shared_track_view.dart';
export 'src/history_import_service.dart';
export 'src/block_progression.dart';
export 'src/block_progression_service.dart';
export 'src/workout_archive_service.dart';
export 'src/training_max_service.dart';
