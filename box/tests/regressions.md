# Regression ledger: every real bug and the test that guards it

Every real bug that was fixed, and the test that fails when it comes back. An id is `layer/test_file.py::Class` (every test of the
class), `layer/test_file.py::Class::test_name`, or `layer/test_file.mjs::the test's name`. `fast/test_layout.py` resolves every id of this file, so renaming or deleting a guard
is a decision made here too. Layer `fast` runs in `sh tests/run.sh`; `slow` runs in Podman (`sh dev/test-slow.sh`) because it needs a pty
or Chromium. When you fix a bug, add its test and one row.

The first rows come from the test-suite review of version 1 (its records are in the git history:
`git show 0a276369:box/docs/history/test-suite-review/summary.md`). Rows whose bug lived only in tmux or ttyd went with them; the
real-stop row of the sysop has no guard since its only test drove a real tmux.

## Named in the brief of the review

| Bug | Test | Layer |
|---|---|---|
| redact: quadratic time (100000 dashes took 110 s) | `fast/test_tabs_redact_dos.py::RedactTimeTest::test_adversarial_inputs_are_fast` | fast |
| redact: the JWT lookbehind (`\beyJ` let a hyphen in front hide it; the speed fix kept that) | `fast/test_tabs_redact_dos.py::RedactBehaviourTest::test_a_jwt_after_a_dash_is_redacted_as_it_was_before_the_speed_fix` | fast |
| redact: a secret split by the colour markers, by hard line breaks, by the cut of a long line | `fast/test_tabs.py::TestScreenSecretsAndMarkers` | fast |
| status.json written by two threads (reader and main) lost the newest state | `fast/test_sysop_service.py::StatusFile::test_two_threads_writing_status_json_leave_the_newest_state` | fast |
| the busy footer of an agent cut off in a narrow pane | `fast/test_tabs.py::TestAgentState::test_busy_in_a_narrow_pane_where_the_footer_is_cut` | fast |
| Esc (any key) on an open dialog of an agent is the user's decision: high risk, an approval at every autonomy level | `fast/test_sysop_policy.py::AgentTabs::test_a_dialog_on_the_screen_makes_every_key_high_esc_included`, `fast/test_sysop_policy.py::HooksReadlineAndDialogs::test_a_dialog_on_the_screen_of_a_tab_that_does_not_say_claude_is_an_agents_dialog` | fast |
| a dialog that opens while an action waits stops it | `fast/test_sysop_mcp.py::ServerWait::test_a_dialog_that_opens_while_an_action_waits_stops_it` | fast |
| the Whisper silence goal: a recording with no sound reached the recognizer and became a goal | `fast/test_voice_service.py::Words::test_nobody_spoke_is_an_empty_text`, `fast/test_voice_service.py::Words::test_a_recording_with_no_sound_never_reaches_the_recognizer` | fast |
| the stale fuse marker: one failed probe of native overlay left `.has-mount-program` = true, then every run died with "fuse: device not found" | `fast/test_serve_steps.py::NestedPodmanState::test_without_a_usable_fuse_the_stale_marker_is_removed_before_the_service_starts`, `fast/test_serve_steps.py::NestedPodmanState::test_a_usable_fuse_device_or_a_marker_that_says_false_leaves_the_marker_alone`, `slow/test_nested_fuse_real.py::NestedWithoutFuse` (needs a nested Podman: CI) | fast + slow |
| the serve test wiped the nested Podman state (runtime folder) of the box that ran it | `fast/test_serve_steps.py::NestedPodmanState::test_a_serve_test_never_points_step_8_at_the_real_runtime_folder_of_podman` | fast |
| audit rotation: the log grew for ever, two writers threw a generation away | `fast/test_sysop_soak.py::AuditLimit`, `fast/test_sysop_service.py::Flood::test_the_audit_file_rotates_instead_of_growing_without_bound` | fast |
| the disk full: the service, its log, the end of a goal and the watcher no longer die | `fast/test_sysop_soak.py::ServiceOnAFullDisk`, `fast/test_sysop_soak.py::LogOnAFullDisk`, `fast/test_sysop_soak.py::FullDiskEnds`, `fast/test_sysop_soak.py::FailedGoalOnAFullDisk`, `fast/test_sysop_soak.py::McpWithoutAudit` | fast |
| the burst Enter: a burst of sends failed; the Enter is its own step after a pause, a swallowed Enter is pressed once more | `fast/test_tabs.py::TestSend::test_run_is_text_then_a_separate_enter_after_the_pause`, `fast/test_tabs.py::TestSend::test_a_swallowed_enter_is_pressed_once_more_and_the_text_is_not_typed_again` | fast |

## Sysop, tabs and voice (the other findings of the soak and e2e runs)

| Bug | Test | Layer |
|---|---|---|
| the sysop waited for an agent up to minutes, 30 s at a time, and the user could not use it | `fast/test_sysop_mcp.py::Wait::test_a_goal_waits_a_short_time_in_all_then_wait_is_refused`, `fast/test_sysop_mcp.py::FollowUp` | fast |
| `wait` compared a regular expression as a text, so it always ran to its end | `fast/test_sysop_mcp.py::Wait::test_until_is_a_text_or_a_regular_expression` | fast |
| "tell me when it ends" was lost when the turn ended first, or took the end of the turn before for the answer | `fast/test_sysop_feed.py::FollowUpTests` | fast |
| the Enter of every message waited 3 s: herdr-core took the text of swarmbox-tabs for the user's keys | `fast/test_tabs.py::TestSend::test_the_text_is_sent_as_automatic_input_not_as_the_user_s_keys` | fast |
| a goal with a byte that is not UTF-8 killed the service | `fast/test_sysop_service.py::Surrogates` | fast |
| a flood of rejected goals filled the folders | `fast/test_sysop_service.py::Flood::test_rejected_goals_keep_little_and_the_folders_are_pruned_while_it_runs` | fast |
| a goal entered the queue before its files: the main loop could start it in between, and the audit said `queued` after `running` (state.json written by two threads) | `fast/test_sysop_service.py::QueueOrder::test_a_goal_the_main_loop_takes_at_once_is_not_written_back_to_queued` | fast |
| a stop request was removed before the queue was emptied: a goal sent once `swarmbox-sysop stop` said "taken" was dropped as stopped | `fast/test_sysop_service.py::Stopping::test_a_goal_sent_once_the_stop_was_taken_is_not_dropped_by_it` | fast |
| a goal admitted while a stop-all was taken: it was started after the stop said the queue was dropped, or a goal for the running goal went back to `queued` | `fast/test_sysop_service.py::StopDuringAdmission` | fast |
| two prepares at once: the second watcher's SIGUSR1 reached the first before its handler was set and killed it, so no sysop service came up | `fast/test_sysop_addon.py::PrepareRace::test_a_watcher_poked_the_moment_it_takes_its_lock_lives_and_starts_the_service` | fast |
| the service died and nothing started it again: the watcher restarts it after 1, 2, 4 ... 30 s, gives up on a status 2, the goals in flight are marked `failed`, and (G32) the queued ones run again | `fast/test_sysop_watch.py::Scripted`, `fast/test_sysop_watch.py::RealService`, `fast/test_sysop_service.py::OwnProcess::test_kill_and_restart_loses_the_goal_in_flight_runs_the_queued_ones_and_tells_the_next_goal` | fast |
| the locks of `swarmbox-tabs` (one per tab) survive a killed holder | `fast/test_tabs_locks.py::Locks` | fast |
| the log of a daemon grew; output must follow the rotated file | `fast/test_sysop_soak.py::LogRotation` | fast |
| two SIGTERMs in a row left a traceback (voice) | `fast/test_voice_soak.py::TwoSigterms` | fast |
| the end of a digest was told before its file was there: who starts an agent began without it | `fast/test_sysop_digest.py::EventsTest::test_nobody_is_told_that_none_comes_between_the_new_file_and_the_end_of_the_wait` | fast |
| a burst of recordings: at most N recognizers, a fixed busy answer, the places come back | `fast/test_voice_soak.py::Burst` | fast |
| the body that trickles in held a place for ever | `fast/test_gateway_door.mjs::a request that never comes whole is let go` | fast |
| a framed page must not get the voice controls (frame-ancestors, X-Frame-Options) | `fast/test_gateway_studio.mjs::a page runs only the scripts of the Studio, and talks only to the address it was asked at` | fast |
| a turn of the model left running after an error of the service, or its death | `fast/test_sysop_model.py::OnTheFake`, `fast/test_sysop_service.py::OwnProcess` | fast |
| tabs: a busy agent is refused unless `--queue`; Esc interrupts a busy agent | `fast/test_tabs.py::TestSend::test_a_busy_agent_is_refused_unless_queue` | fast |
| tabs: locks per tab survive a killed holder | `fast/test_tabs_locks.py` | fast |
| the risk of a text typed into a shell or an agent (slash and bang, hooks, readline, history expansion, state builtins, reads of the login) | `fast/test_sysop_policy.py::RiskTable`, `fast/test_sysop_policy.py::HooksReadlineAndDialogs`, `fast/test_sysop_policy.py::ShellInput`, `fast/test_sysop_policy.py::LineEnds` | fast |

## Host, installer, box start and the shell of the box

| Bug (CHANGELOG, git log, security review) | Test | Layer |
|---|---|---|
| a host reboot left the runtime folder of the nested Podman with the old boot ID | `fast/test_serve_steps.py::NestedPodmanState::test_a_stale_runtime_folder_of_nested_podman_is_removed_before_the_service_starts` | fast |
| after a reboot the run folder was not writable, no ready marker, `up` timed out | `fast/test_serve_steps.py::RunFolderNotWritable` | fast |
| the logs of the box grew for ever (cut to the last megabyte past 4 MiB) | `fast/test_serve_logs.py::Trimmer` | fast |
| a supervisor that ended by itself left a pid file whose USR1 kills; a crash loop gives up after five exits | `fast/test_serve_steps.py::Supervisor` | fast |
| the glint of the banner left letters behind and rewrote whole rows | *(retired — `banner.sh` was removed)* | — |
| security review SR-01: an image reference that starts with `-` | `fast/test_security_review.py::ImageReferenceTest` | fast |
| SR-02, SR-03: private folders, no write through a planted symlink at a predictable temporary name, a lock released by a signal | `fast/test_security_review.py::TempFileTest`, `fast/test_security_review.py::ModeTest`, `fast/test_security_review.py::CleanupTest` | fast |
| SR-04: `cloudflare.json` with mode 600, written to a new file renamed over the old one | `fast/test_cloudflare_setup.py::TestSafetyAndErrors`, `fast/test_security_review.py::TokenTest` | fast |
| SR-05: a helper archive with absolute, `..`, link or device members | `fast/test_host_update.py::FailureTest` | fast |
| `config set` refused shell metacharacters; the config file is parsed, never sourced | `fast/test_security_review.py::QuotingTest`, `fast/test_security_review.py::ConfigParsingTest` | fast |
| the update tests broke at the version they used | `fast/test_host_update.py::NewerVersionLiteralsTest` | fast |
| the installer accepted a placeholder image name | `fast/test_install.py::InstallRunTest` | fast |
| no progress shown while the image was pulled; the percent went back, a Nerd Font glyph, `unpack` | `fast/test_pull_ui.py::WholePull`, `fast/test_pull_ui.py::WholePullUnpack`, `fast/test_host_update.py::PullProgressTest` | fast |
| two `up` at once made two boxes; a killed `up` left a lock | `fast/test_host_up.py::LockTest` | fast |
| `--web` on an existing box: the connector was not brought up | `fast/test_host_connector.py::ConnectorTest` | fast |
| ports are published on 127.0.0.1 by default; a new container gets an init and the time zone of the host | `fast/test_host_create_flags.py::KeyTest::test_ports_default_is_loopback_only`, `fast/test_host_create_flags.py::KeyTest::test_init_1_emits_init_0_does_not`, `fast/test_host_create_flags.py::KeyTest::test_tz_local_zone_and_off` | fast |
| `yolo` with an agent that is no command, or is `yolo`, called itself | `fast/test_bashrc_fragment.py::Yolo` | fast |
| the auto-approve flags go only to the interactive prompt of an agent, never to `claude update` or `claude mcp ...`; agents are functions, not aliases | `fast/test_addon_agent_shell.py::ClaudeShell`, `fast/test_addon_agent_shell.py::ThroughTheFragment` | fast |
| macOS: BSD `stat`, extended attributes, a long temporary folder; the 100-character socket path | `fast/test_host_config.py::ModeCheckTest`, `fast/test_host_socket.py::BoundaryTest` | fast |
| with `BROWSER_URL` set the Chrome DevTools MCP attaches to that browser (the unprefixed variable is not read) | `fast/test_mcp_registry.py::McpCase` | fast |
| the colours of the Claude Code theme in tmux: `CLAUDE_CODE_TMUX_TRUECOLOR` is set in the shell of the box | `fast/test_theme.py` | fast |
| the npm installers of the addons wrote into the home (node-gyp headers, logs) | `fast/test_addon_opencode.py::InstallTest::test_writes_nothing_outside_the_prefix` | fast |
| an addon whose program is the shim looped, a manifest with a path or a glob as VERSION or COMMANDS, a self-updating addon pinned | `fast/test_addon_shim.py::LoopGuard`, `fast/test_addon_use_remove.py::HostileManifests`, `fast/test_addon_use_remove.py::Use::test_self_updating_addon_is_refused`, `fast/test_addon_install.py::InstallSelf` | fast |
| `swarmbox-addon` sourced dirs.sh in its main shell (`remove`, and for a while every command): dirs.sh sets `SB_RUN_DIR` and the other folders unconditionally, so the installer, `prepare.sh`, the program and `swarmbox-agents` got `/tmp/swarmbox` and the real state folder instead of the caller's, and a test reached the live box | `fast/test_addon_prepare.py::CallerFoldersTest` | fast |
| the wizard for the voice installer: unknown models and versions are refused before any download, a checksum is checked before the download | `fast/test_addon_voice.py::InstallTests` | fast |
| after `swarmbox stop` and `up`, Podman remounted the box's `/tmp/swarmbox` tmpfs root-owned with mode 1755, and with `/dev/kvm` (`--group-add=keep-groups`) the agent's `sudo` fails, so serve wrote no marker and `up` timed out: the tmpfs is given `mode=1777` | `fast/test_host_create_flags.py::AlwaysAppliedTest::test_the_always_applied_flags_of_8_3`, `slow/smoke_image.py` step `up-lifecycle` | fast + slow |
| a creation that failed (a busy port) left the warden folder it made in the state folder | `fast/test_host_up.py::CreateTest::test_a_failed_run_removes_only_the_container_of_its_cidfile`, `fast/test_host_up.py::CreateTest::test_a_failed_run_keeps_a_warden_folder_that_was_there_before` | fast |
| the nested Podman run without `/dev/fuse` | `fast/test_serve_steps.py::NestedPodmanState`, `slow/test_nested_fuse_real.py::NestedWithoutFuse` | fast + slow |
| with `GPU=auto` every `RUN` of a nested `podman build` failed (`unresolvable CDI devices nvidia.com/gpu=all`): the CDI spec of the box was in `/var/run/cdi`, which buildah does not read; it is in `/etc/cdi` now and the old one is removed | `fast/test_gpu.py::GpuSetupTest::test_the_spec_an_earlier_version_left_in_var_run_cdi_is_removed_so_the_device_is_defined_once` | fast |

## Web terminal, page and strip

| Bug | Test | Layer |
|---|---|---|
| accents typed alone were dropped: the web server always runs with a UTF-8 locale | `fast/test_block_launcher.py::Launcher::test_a_block_has_a_utf8_locale_whatever_the_host_said_so_an_accent_typed_alone_is_not_dropped` | fast |
| a brace lost in a merge left an `@media` block of app.css open: every rule after it (the first-run tour) applied only on narrow screens | `fast/test_web_css.py::Braces` | fast |
| `swarmbox-NAME restart` signalled a stale, garbage or unsafe pid (0, 1, -1) | `fast/test_block_launcher.py::Launcher::test_restart_signals_the_supervisor_that_the_file_names_and_nothing_else` | fast |
| the voice page: light, answers, denied microphone, blur ends the recording, a mic and a light only | `fast/test_voice_web.py` | fast |
| the Home Screen app on an iPhone that does take Safari's Allow kept the microphone open after each recording (the orange light, the sound of it stopping) | `fast/test_voice_web.py::VoiceClient::test_the_home_screen_app_keeps_no_stream_where_the_microphone_is_granted_for_good` | fast |
| Settings › Addons: a long install (local-models, several GB) answered only at its end, the voice front cut the silent request at 120 s and the page said "Failed to fetch": an action is now a job that answers at once | `fast/test_core_jobs.mjs::a job tells what it does while it runs, and what it did` | fast |
| local-models: a model whose header has an array of booleans (Inkling 2 Mini's sliding_window_pattern) could not be added ("an array of type 7 in the header") | `fast/test_models_plan.py::Layout::test_the_sliding_window_layers_come_from_the_files_array_of_booleans` | fast |
| local-models: a catalogue entry that names an engine backend that is not one (or a file of no known format) ran on llama.cpp anyway; now a clear error, and a 503 no_engine from the service | `fast/test_models_backends.py::Selection::test_an_unknown_format_or_backend_is_a_clear_error`, `fast/test_models_backends.py::Unload::test_a_model_of_an_unknown_backend_is_a_503_with_a_sentence` | fast |
| agent cards: the next step taken from the wrong axis (needing you must beat uncommitted files, a conflict must beat commits to merge, a merged worktree says Safe to close); the whole matrix of `~/cards-taxonomy.md` | `fast/test_card_status.py::CardStatus` | fast |
| the Chat's calls hang for ever: the gateway read the body of a named action (X-SwarmBox-Action) and the proxy to the engine waited for it | `fast/test_core_chat.mjs::the same request again gets the first answer, and another one under its name is refused` | fast |
| a terminal whose conversation began with pasted text became an empty chat: it was looked for in the list of past ones, which left out what had no plain first prompt | `fast/test_chat_adapters.py::Adapters::test_claude_a_conversation_that_begins_with_a_paste_or_a_picture_is_one_to_go_on_with`, `fast/test_chat_engine.py::Chat::test_a_terminal_whose_conversation_is_not_found_stays_open` | fast |
| the Chat moves a reader who went up: older messages push the line being read, or a new one pulls the page to the end | `slow/test_chat_browser.py::TheChatPage::test_a_long_conversation_stays_still_for_a_reader_who_went_up` | slow |
| agent cards: a real worktree's card stops following its work (clean, uncommitted, to merge, conflict, merged) or says the wrong next step | `slow/test_studio_cards.py::TheAgentCard::test_a_worktree_steps_through_the_work_axis` | slow |
| the keyboard flow of round 4: Alt+A and Esc lose the focus, Alt+1..3 leave it outside the terminal, the arrows stop moving the one Tab stop of the list, Esc on the worktree popover loses the card's button | `slow/test_studio_cards.py::TheAgentCard::test_the_keyboard_flow` | slow |
| open: the next-step badge of a card is a plain span, so Enter cannot open the worktree popover from it (an expected failure until it is a control) | `slow/test_studio_cards.py::TheAgentCard::test_enter_on_the_next_step_badge_opens_the_popover` | slow |
| the Inbox at the top of the agent list grew and shrank with every answer that came or was read, moving every card under it up and down; and a quiet card's last answer was 1.8 px taller than the message it replaced, so an answer that came moved the cards below | `slow/test_studio_sidebar.py::TheAgentList::test_3_what_waits_on_you_and_the_last_answer` | slow |
| on a phone the tide advanced but nothing showed it: the drawer's idle agents had no z, a touch screen hid the dock's `zZz`, and rows jumped to their doze and dock (mostly while the drawer was closed) | `slow/test_studio_sidebar.py::TheTideOnAPhone::test_the_drawer_shows_who_sleeps_and_slides_what_the_tide_moves` | slow |
| Every preview opened in the Studio's panel said "did not load" at once: its server probe was a fetch the page's CSP (connect-src 'self') always refused | `fast/test_page_panel.py::PagePanel::test_a_preview_the_page_may_not_fetch_still_loads_in_its_frame` | fast |
| A URL with a long host (`http://localhost:5173/docs.html`) was read as a path too, so a tap on it on a phone waited for a stat of the box and did nothing | `fast/test_viewer_files.py::FilePreviewTests::test_the_path_of_a_url_with_a_long_host_is_not_a_file_of_the_box` | fast |
| A shared preview whose server was down showed the browser's broken-frame page in the Studio's frame: the proxy's own 502/504 page refused any framer | `fast/test_previews.py::TestProxy::test_the_page_of_a_shared_port_with_no_server_may_be_framed_by_the_studio_as_its_preview` | fast |
| A preview behind a login was a blank page in the installed app and the Previews panel: the login page refuses the frame, whose `load` fires all the same | `fast/test_page_panel.py::PagePanel::test_a_preview_whose_address_needs_a_sign_in_shows_the_card_and_opens_again_after_it`, `fast/test_previews.py::TestProxy::test_the_box_answers_its_own_two_paths_of_a_preview_and_returns_only_to_its_studio` | fast |
| `renderMarkdown('## ')` never ended and froze the page: a line that its own rule and the paragraph rule both refused (an empty heading, a stray `\r` or U+2028 in a heading or a list item) | `fast/test_viewer_render.py::ViewerRenderTests::test_markdown_ends_for_a_text_cut_anywhere_and_for_a_line_no_rule_takes` | fast |

## Repository machinery, CI and release

| Bug | Test | Layer |
|---|---|---|
| a step with `: ` in its name makes GitHub show no job; a step with neither `run` nor `uses` | `fast/test_workflows.py::BothWorkflows` | fast |
| the macOS job named a test file by hand (a copy of a list): its list is in one place | `fast/test_workflows.py::Ci::test_linux_runs_fast_and_slow_and_macos_runs_the_list_in_one_place`, `fast/test_layout.py::Layout::test_the_macos_list_names_existing_fast_files` | fast |
| the real-installer step in CI did not fail when the tests failed (no pipefail) | `fast/test_workflows.py::Ci` | fast |
| a release: placeholders, a gate or a release check that fails puts the files back, a CI failure leaves no tag, a wrong checksum or version is a failure, the image tags agree | `fast/test_release_script.py::FullRelease`, `fast/test_release_script.py::FailedRelease`, `fast/test_release_script.py::PublishedScript`, `fast/test_release_script.py::ImageVerification` | fast |
| the release check modifies nothing; a tag on another commit than HEAD fails | `fast/test_release_check.py::ReadOnly`, `fast/test_release_check.py::VersionAndTag` | fast |
| the gate passed only with the variables of the developer's terminal | `fast/test_dev_check.py::CheckScriptTest` | fast |
| the test image drifts from the product image (and must not bring tmux or ttyd back) | `fast/test_layout.py::Layout::test_the_test_image_has_no_tmux_or_ttyd_either`, `fast/test_dockerfile.py::Pins` | fast |
| old names of the addon concept; default names written as literals | `fast/test_guard_names.py::TheRepository`, `fast/test_guard_names.py::TheOldNamesScanner` | fast |
| a test that leaks a process, or starts a real tmux on a machine that is not a container | `fast/test_runner.py`, `fast/test_layout.py` | fast |
| the mutation harness: a plan replays the same mutants, the helper modules of the tests are followed | `fast/test_mutate.py` | fast |
| the Dockerfile stops installing `swarmbox-attach`, or stops making a script copied to `/usr/local/bin` executable | `fast/test_dockerfile.py::Image::test_one_command_is_on_the_path_and_the_programs_are_executable` | fast |
| a test of the sysop addon split its panel into the tmux server of the machine that ran the suite | `fast/test_sysop_addon.py::Tree` and `tests/support/sysop_support.py::Env` give a private socket, `TMUX_TMPDIR` and `TMPDIR` | fast |
| a SIGTERM that reached the voice service while it started the thread of a request was logged and ignored: the web stop waited 3 s | `fast/test_voice_soak.py::TwoSigterms::test_the_handler_ends_the_service_once_and_ignores_the_next_sigterm`, `fast/test_voice_service.py::Serve` | fast |
| `dev/release.sh --bump-only` left its backup of the changelog in `/tmp` | `fast/test_release_script.py::Bump::test_bump_only_rewrites_the_three_files_and_commits_nothing` | fast |
| `serve` waited for ever for a child that got its TERM between its fork and its own `trap` (the box stopped only at the `podman stop` timeout; a loaded machine hung `test_serve_steps.py`) | `fast/test_entrypoint.py::StopChildren::test_a_child_that_lost_the_first_term_still_ends_and_serve_goes_on` | fast |
| The bundled `/app.js` never ran and the Studio stayed on its splash, with no error: a dynamic `import('./settings.js')` in `voice.js` made esbuild wrap settings.js and all it reaches in async lazy inits, and the `settings.js` <-> `settings-*.js` cycle awaited itself | `slow/smoke_image.py::SmokeImage` | slow |

## Fixes of code that no longer exists

The fixes of the first commits (the memory MCP server and its WAL and busy timeout, the hooks of the memory agent, `start.sh` messages, the Playwright and Vite
installs, the port 8338 -> 8889 of the memory dashboard, `CLAUDE.md` deployment) are of files that were deleted before version 1 (`git log --diff-filter=D`):
nothing is left to regress. The `swarmbox-migrate` of the 2.0 layout was dropped with them. The fixes of the shell fragment, the installer, `swarmbox update`,
the web terminal and the image that are still in the tree are the rows above.
| A schedule due again in the moment its last goal ended was skipped as still running until its next period: the goal's state.json said it was over before its run was in the history and its slot was free (the G37 test failed on a busy box, which refused Push now) | `fast/test_sysop_service.py::Automations::test_a_run_seen_over_is_already_in_its_history_and_the_next_due_time_fires_at_once` | fast |
| The previews gallery's probe reached the stub servers of the test suite and failed tests that count what their stub receives | `fast/test_core_previews.mjs::the servers of agents, of the box and of its tests are left out; what an agent starts for its person is not` | fast |
| swarmbox power took the read a terminal gets as it starts for a person, so every new box (and tab) stayed awake for 10 minutes | `fast/test_core_power.mjs::what the machine says of the box` | fast |
| swarmbox power read the cgroup's cpu.stat, which in a box whose cgroup is not its own (a nested box) is the host's: someone else's work kept the box awake | `fast/test_core_power.mjs::what the machine says of the box` | fast |
| swarmbox-mcp add, for a server still missing a secret, told to run `swarmbox-mcp secret NAME KEY` with KEY literal instead of the secret's name | `fast/test_mcp_cli.py::Secrets::test_add_without_its_secret_prints_the_command_that_sets_it` | fast |
| Settings > MCP, "Find a server" answered "the MCP Registry cannot be reached" on every search: the Studio runs under `node --lite-mode`, which has no WebAssembly, and fetch() parses HTTP with WebAssembly ("fetch failed") | `fast/test_http_client.py::LiteMode::test_requests_work_without_webassembly` | fast |
| The copilot and grok installs read `--version | head -n 1` under pipefail: when head left before the program's second line, SIGPIPE failed the install at random (CI of 0.4.10) | `fast/test_addon_copilot.py::CopilotInstall::test_a_version_whose_second_line_comes_after_a_pause_still_installs`, `fast/test_addon_grok.py::GrokInstall::test_a_version_whose_second_line_comes_after_a_pause_still_installs` | fast |
| The Web Studio's agent list grouped repositories in the order of their first agent, so closing that agent moved its repository down and another one up (and changed both colours) | `fast/test_sidebar_order.py::SidebarOrderTest::test_closing_the_first_agent_of_the_first_group_moves_no_group` | fast |
| Every Studio reconnect (a phone waking, a reload) refilled the terminal with only 500 lines of history whatever the scrollback setting (3,000 by default): the attach used hc-client's default | `fast/test_core_rooms.mjs::a client asks for the lines it keeps, within what there is` | fast |
| Switching between a shell and an agent in the Web Studio resized the agent twice (claim measured before the last-prompt row came or went, then the fit after it): the agent redrew its screen, Claude Code printed its conversation again | `fast/test_tab_switch_size.py::TabSwitchSize::test_the_bar_row_stays_for_every_tab_blank_on_a_shell` | fast |
| The Sysop in focus gave the terminal zero width: the PTY went to 20 columns and back (and one column short, then right), the agent redrew each time | `fast/test_terminal_resizes.py::TerminalResizes::test_a_terminal_with_no_room_keeps_its_size_and_comes_back_without_a_resize` | fast |
| Dragging the Sysop panel's edge sent the PTY a size at each pause of the hand | `fast/test_terminal_resizes.py::TerminalResizes::test_the_drag_of_the_sysop_edge_resizes_once_at_its_end` | fast |
| On an upright phone, the keyboard's short window read as a turned phone: smaller font, more columns, a resize at each keyboard (53x26 -> 62x30) | `fast/test_terminal_resizes.py::TerminalResizes::test_an_upright_phone_is_upright_with_its_keyboard_up`, `fast/test_terminal_resizes.py::TerminalResizes::test_the_font_stays_while_the_keyboard_is_up` | fast |
| Pinning the phone's row of terminal keys resized the terminal (44 px, two rows) each time | `fast/test_phone_terminal.py::PhoneTerminal::test_the_pinned_row_of_keys_keeps_the_terminal_size_too` | fast |
| The Sysop started a long command in a shell, replied "I will tell you when it ends" and never did: a goal ends at done, a shell reported no state for a trigger to follow, and nothing checked the promise | `fast/test_sysop_feed.py::TriggerTests::test_the_end_of_a_command_or_a_turn_is_done_and_idle`, `fast/test_sysop_automations.py::Tools::test_done_is_sent_back_once_when_a_shell_command_it_typed_still_runs_and_nothing_follows_it` | fast |
| The automatic Tier 1 cleanup pruned dangling nested images at boot, under a pull in flight (CI smoke: busybox "size is not known") | `fast/test_disk.py::CleanTest::test_clean_safe_runs_agents_and_dangling_podman_only`, `fast/test_containers.py::ContainersCli::test_prune_dangling_older_than_passes_the_until_filter` | fast |
| The tour's Sysop step lit only the small toggle button, never the open Sysop panel | `fast/test_ui_tour.py::Tour::test_sysop_step_lights_the_open_panel_else_its_toggle` | fast |
| In the iPhone's Home Screen app, a Speak tapped before the box answered about its voice fell to the browser's recognition, which there starts and hears nothing (worked after reopening the app) | `fast/test_voice_web.py::FirstUse::test_a_tap_before_the_box_answered_waits_for_it_and_then_records_the_box_s_way`, `fast/test_voice_engines_web.py::TheHomeScreenApp::test_the_box_is_the_only_way_and_without_it_speak_says_so_and_listens_to_nothing` | fast |
| a tap on Speak showed nothing until the system gave the microphone (up to a second on an iPhone) | `fast/test_voice_web.py::VoiceClient::test_a_tap_shows_the_bar_before_the_microphone_opens_and_a_discard_meanwhile_leaves_the_next_tap_alone` | fast |
| With the phone's keyboard up or its row of keys pinned, the selection view slid up with the terminal: its bar (Cancel, Copy) was cut under the header | `slow/test_studio_browser.py::StudioInTheBrowser::test_phone_the_selection_bar_is_whole_over_the_pinned_row_of_keys`, `slow/test_studio_browser.py::StudioInTheBrowser::test_phone_the_selection_bar_is_whole_with_the_keyboard_up` | slow |
| A tab whose first request was typed by a Sysop goal (a prompt sent by voice) got its name only when the turn ended, minutes later | `fast/test_sysop_autoname_worktree.py::AutoNamerTest::test_a_request_the_sysop_typed_names_the_tab_while_its_goal_still_runs` | fast |
| The auto-namer called the model on the thread that reads the events, so those of the other tabs were lost meanwhile (784 in two weeks) | `fast/test_sysop_autoname_worktree.py::AutoNamerTest::test_the_feed_goes_on_while_a_naming_call_runs` | fast |
| The auto-namer read only the first 280 characters of a prompt, so a tab was named after the example it began with, not what it asked for | `fast/test_sysop_usermsgs.py::UserMsgsTest::test_a_long_request_keeps_its_start_and_its_end` | fast |
| A request that names no subject ("follow /tmp/x.md") got one naming call 3 s after it was sent, then none until its turn ended | `fast/test_sysop_autoname_worktree.py::AutoNamerTest::test_a_request_that_tells_no_subject_is_looked_at_again_while_its_turn_runs` | fast |
| Antigravity writes the first prompt of a conversation twice (without and with its id), read as two sessions: the auto-namer got no request | `fast/test_sysop_usermsgs.py::UserMsgsTest::test_agy_writes_the_first_prompt_twice_and_it_is_one_conversation` | fast |
| The events of a tab had the folder as `~/...`: no prompt was found for it, and each event of the Web Studio looked like a new project, which reset the wait between automatic names | `fast/test_sysop_feed.py::FeedTests::test_a_turn_a_question_and_the_end_of_the_tab_are_told_in_order` | fast |
| With Settings open the notice of a lost connection was behind it, so a click that waited for the box looked dead; the terminal said the same again in a second notice | `slow/test_studio_browser.py::StudioInTheBrowser::test_a_box_that_does_not_answer_is_told_once_over_the_open_settings` |
| A click in Settings while the machine slept or was being suspended said "Could not save" and was lost | `slow/test_studio_browser.py::StudioInTheBrowser::test_a_change_made_while_the_box_is_away_waits_and_is_saved_once` |
| Two tabs launched at once took the same name and one failed with a 500 | `fast/test_tabs.py::TestTabs::test_two_opened_at_once_take_two_names` | fast |
| A panel, or a page of the Studio in its own tab, told of a box that did not answer in words of its own or not at all, and lost what was asked | `slow/test_studio_browser.py::StudioInTheBrowser::test_the_studios_other_pages_have_the_one_card_in_the_panel_and_in_a_tab_of_their_own`, `fast/test_page_panel.py::PagePanel::test_a_page_opened_while_the_box_is_away_loads_by_itself_when_it_answers`, `fast/test_box_calls.py::NoRequestAroundTheCard` |
| On an iPhone, Backspace held in the terminal took one character and stopped: iOS repeats it only with text before the caret, and xterm.js keeps its textarea empty | `fast/test_phone_terminal.py::PhoneTerminal::test_on_ios_the_textarea_has_text_to_delete_and_only_the_key_s_deletions_are_sent`, `slow/test_studio_browser.py::StudioInTheBrowser::test_phone_a_held_backspace_deletes_from_the_terminal_s_line_on_ios` | fast |
| A chat whose connection died without a word (a phone that changed network) stood on its last line for good while the agent went on; and what the page drew ended timers of other parts of the Studio | `slow/test_chat_browser.py::TheChatPage::test_a_connection_that_died_without_a_word_is_opened_again`, `fast/test_core_listen.mjs::a client that says nothing, not even a pong, is let go` |
| A Markdown table with one or two dashes in its separator (`:--`) was drawn as plain text in the Chat and the viewer | `fast/test_viewer_render.py::ViewerRenderTests::test_markdown_lists_nest_and_hold_blocks`, `fast/test_chat_page.py::ChatPage::test_a_text_cut_anywhere_never_shows_its_signs` |
| In the Chat, each command that started folded the ones before it, and its end opened the newest again | `fast/test_chat_page.py::ChatPage::test_a_step_behind_the_line_never_comes_back_while_the_agent_works` |
| The end of a turn in a Chat was taken for the state of a terminal, and the terminal left the list | `fast/test_tabs.py::TestCommand::test_a_turn_that_ends_leaves_its_terminal_where_it_is` | fast |
| A new agent's first answer took up to 20 s to show on its card: that it had no transcript yet was remembered | `fast/test_core_replies.mjs::the first answer of a new agent is there at the next look, and a rollout that comes later a moment after` | fast |
| What was typed in the cockpit before its terminal was there was dropped without a word | `fast/test_cockpit_box.mjs::what is typed right after a terminal is chosen or opened is for that one, whole` | fast |
| The services of the box ran with all of V8 after the old server left, about 9 MB more in the core alone | `fast/test_block_launcher.py::Launcher::test_a_service_runs_in_the_small_mode_of_node_and_what_it_starts_does_not` | fast |
| A first message to Codex, grok or OpenCode was typed and never sent: what the terminal drew filled the pipe of the one that typed | `fast/test_herdr_backend.py::HerdrTabsTest::test_a_terminal_that_draws_a_lot_meanwhile_does_not_hold_back_the_enter` | fast |
| Codex 0.180 stood at "Trust this folder?" in a new repository, in auto-approve mode, and its session was "starting" for ever | `fast/test_addon_codex.py::CodexTrust::test_a_repository_is_trusted_once_for_its_folders_and_its_worktrees` | fast |
| Codex left a message of more than about a hundred characters in its box, unsent: the Enter came while it still took in the text | `fast/test_tabs.py::TestApi::test_the_enter_waits_until_an_agent_has_drawn_the_text`, `fast/test_herdr_backend.py::HerdrTabsTest::test_a_long_text_is_one_paste_for_an_agent_that_takes_pastes` | fast |
| A chat asked twice to go to the terminal, by a core that fell in the middle, was refused as "already moving" though it went | `fast/test_chat_engine.py::Chat::test_a_move_asked_again_while_it_is_made_is_the_same_move` | fast |
| The first message to OpenCode stayed in its box: it ignores the Enter until its models are loaded, and nothing read that it was still there | `fast/test_addon_opencode.py::ScreenTest::test_a_text_is_in_its_box_until_it_is_among_the_messages` | fast |
