#!/usr/bin/env bash
# Local gate for this community fork (the fork has no trusted CI run):
# generators + docs hygiene + runtime bundle + analyze + the fork core tests.
#
#   tooling/check-fork.sh
#   FLUTTER=/path/to/flutter tooling/check-fork.sh
#
# Flutter tests always run with DSH_FORK=true and DSH_SELF_UPDATE=false so the
# gate pins fork behaviour even when the defaults change.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

FLUTTER_CMD="${FLUTTER:-flutter}"
if [[ "$FLUTTER_CMD" == */* || "$FLUTTER_CMD" == *\\* ]]; then
  if [[ ! -f "$FLUTTER_CMD" ]]; then
    echo "check-fork: flutter wrapper not found: $FLUTTER_CMD" >&2
    exit 1
  fi
elif ! command -v "$FLUTTER_CMD" >/dev/null 2>&1; then
  echo "check-fork: flutter not found; put it on PATH or set FLUTTER" >&2
  exit 1
fi

step() { printf '\n== %s ==\n' "$*"; }

step 'generators and docs'
python -I app/tool/l10n_merge.py --check
FLUTTER="$FLUTTER_CMD" python -I app/tool/guide_sync.py --check
python -I app/tool/make_replay_viewer.py --check
node sdk/plugin-kit/scripts/sync-skill.mjs --check
python -I tooling/check_docs_hygiene.py
python -I tooling/check_runtime_bundle.py arm64

step 'flutter analyze'
(cd app && "$FLUTTER_CMD" analyze --no-pub)

step 'fork core tests'
(cd app && "$FLUTTER_CMD" test \
  --dart-define=DSH_FORK=true \
  --dart-define=DSH_SELF_UPDATE=false \
  test/agents/dsh_only_test.dart \
  test/links/page_links_test.dart \
  test/features/feature_logic_test.dart \
  test/features/reach_catalog_test.dart \
  test/modes/slim_mode_test.dart \
  test/onboarding/parallel_setup_test.dart \
  test/settings/voice_settings_test.dart \
  test/speech \
  test/chat/composer_voice_test.dart \
  test/chat/voice_tinyasr_test.dart \
  test/chat/usage_commands_test.dart \
  test/chat/artifact_path_whitespace_test.dart \
  test/chat/artifact_download_race_test.dart \
  test/chat/image_snapshot_export_test.dart \
  test/chat/draft_store_test.dart \
  test/chat/stream_derived_views_test.dart \
  test/chat/pending_own_scroll_test.dart \
  test/common/ask_ai_test.dart \
  test/share_code/replay_viewer_sync_test.dart \
  test/share_code/conversation_authorization_test.dart \
  test/share_code/guest_fs_symlink_test.dart \
  test/share_code/share_image_privacy_test.dart \
  test/share/share_project_link_test.dart \
  test/settings/search/settings_search_test.dart \
  test/settings/update_fork_test.dart \
  test/performance/refresh_rate_test.dart \
  test/performance/refresh_rate_cold_start_test.dart \
  test/phone/phone_pages_test.dart \
  test/phone/phone_always_allow_test.dart \
  test/phone/phone_self_check_test.dart \
  test/runtime/android_background_turns_test.dart \
  test/diagnostics/diagnostics_markdown_test.dart \
  test/diagnostics/phone_diagnostics_test.dart \
  test/remote/local_connection_test.dart \
  test/engine/linux_section_test.dart)

step 'upstream-only surfaces (DSH_FORK=false)'
(cd app && "$FLUTTER_CMD" test \
  --no-pub \
  --dart-define=DSH_FORK=false \
  test/update \
  test/agents/agent_permissions_state_test.dart \
  test/agents/agent_stop_button_test.dart)

printf '\ncheck-fork: OK\n'
