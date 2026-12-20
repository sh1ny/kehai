# Tasks

## Test map

Every `#### Scenario:` in the change's specs, one row each (931 rows). New or changed behaviour starts `red`. The 46 scenarios that ride along unchanged inside a MODIFIED requirement keep their existing passing test and start `green`; each group that owns them has a task that re-runs those tests. The test name is the scenario name; the test file is the requirement's file under the capability's test folder. The week-one terminal gates (G1 to G5) are not scenarios: they are the `[user]` and `[evidence]` tasks of groups 2, 3 and 19.

| Requirement | Scenario | Test file | Test name | State |
|---|---|---|---|---|
| agent-loop → Exchanges and steps | Interrupt after the end record is queued | `test/loop/exchanges_and_steps_test.dart` | Interrupt after the end record is queued | green |
| agent-loop → Exchanges and steps | Prompt answered after one tool round | `test/loop/driver_test.dart` | prompt answered after one ls round records two steps on consecutive turns | green |
| agent-loop → Exchanges and steps | Prompt while an exchange runs | `test/loop/exchanges_and_steps_test.dart` | Prompt while an exchange runs | green |
| agent-loop → Exchanges and steps | Duplicate submit while its exchange runs | `test/loop/exchanges_and_steps_test.dart` | Duplicate submit while its exchange runs | green |
| agent-loop → Exchanges and steps | Steer queued when the model answers | `test/loop/exchanges_and_steps_test.dart` | Steer queued when the model answers | green |
| agent-loop → Exchanges and steps | Steer queued at a native-compaction stop | `test/loop/exchanges_and_steps_test.dart` | Steer queued at a native-compaction stop | green |
| agent-loop → Exchanges and steps | Tool round at the step limit | `test/loop/exchanges_and_steps_test.dart` | Tool round at the step limit | green |
| agent-loop → Exchanges and steps | Tool round at a native-compaction stop | `test/loop/exchanges_and_steps_test.dart` | Tool round at a native-compaction stop | green |
| agent-loop → Exchanges and steps | Native-compaction stop on the last allowed step | `test/loop/exchanges_and_steps_test.dart` | Native-compaction stop on the last allowed step | green |
| agent-loop → Exchanges and steps | Calibration step with a new boundary and a tool call | `test/loop/exchanges_and_steps_test.dart` | Calibration step with a new boundary and a tool call | green |
| agent-loop → Requests rebuilt from the tree | Tool output is the composed envelope | `test/loop/request_builder_test.dart` | tool output is the stored model text byte for byte | green |
| agent-loop → Requests rebuilt from the tree | Resumed session | `test/loop/request_builder_test.dart` | resumed session request holds earlier items and cancelled calls' outputs | green |
| agent-loop → Requests rebuilt from the tree | Instructions from the exchange's context | `test/loop/context_test.dart` | Instructions built from the captured context a step uses the context captured at its exchange start | green |
| agent-loop → Requests rebuilt from the tree | Session from before this change | `test/loop/requests_rebuilt_from_the_tree_test.dart` | Session from before this change | green |
| agent-loop → Requests rebuilt from the tree | Legacy session resumed under another model | `test/loop/requests_rebuilt_from_the_tree_test.dart` | Legacy session resumed under another model | green |
| agent-loop → Requests rebuilt from the tree | Boundary in a tool step | `test/loop/compaction_test.dart` | agent-loop: Boundary in a tool step | green |
| agent-loop → Requests rebuilt from the tree | Incompatible boundary | `test/loop/compaction_test.dart` | agent-loop: Incompatible boundary | green |
| agent-loop → Requests rebuilt from the tree | Reasoning from another model, no boundary | `test/loop/requests_rebuilt_from_the_tree_test.dart` | Reasoning from another model, no boundary | green |
| agent-loop → Requests rebuilt from the tree | Reasoning from another model after an instruction change | `test/loop/requests_rebuilt_from_the_tree_test.dart` | Reasoning from another model after an instruction change | green |
| agent-loop → Requests rebuilt from the tree | Steer on a cancelled step | `test/loop/requests_rebuilt_from_the_tree_test.dart` | Steer on a cancelled step | green |
| agent-loop → Interrupt | Interrupt during a model stream | `test/loop/interrupt_test.dart` | interrupt mid-stream records cancelled step with partial text | green |
| agent-loop → Interrupt | Interrupt while tools run | `test/loop/interrupt_test.dart` | interrupt cancels running bash and withdraws the open prompt | green |
| agent-loop → Interrupt | Interrupt while the step commits | `test/loop/interrupt_test.dart` | interrupt during the step commit cancels both writes before any effect | green |
| agent-loop → Interrupt | Interrupt when idle | `test/loop/interrupt_test.dart` | idle interrupt records nothing and replies no exchange running | green |
| agent-loop → Interrupt | Interrupt while the end record flushes | `test/loop/interrupt_test.dart` | Interrupt while the end record flushes | green |
| agent-loop → Step limit | Runaway loop | `test/loop/step_limit_test.dart` | Runaway loop | green |
| agent-loop → Step limit | Normal exchange | `test/loop/driver_test.dart` | three-step exchange records no step limit | green |
| agent-loop → Step limit | Native-compaction stop on the 200th step | `test/loop/step_limit_test.dart` | Native-compaction stop on the 200th step | green |
| agent-loop → Step limit | Retry on the last allowed step | `test/loop/step_limit_test.dart` | Retry on the last allowed step | green |
| context-compaction → Native boundary and lineage | Two compaction items | `test/loop/compaction_test.dart` | context-compaction: Two compaction items | green |
| context-compaction → Native boundary and lineage | Rewind across boundary | `test/loop/compaction_test.dart` | context-compaction: Rewind across boundary | green |
| context-compaction → Native boundary and lineage | Changed model or instructions | `test/loop/compaction_test.dart` | context-compaction: Changed model or instructions | green |
| context-compaction → Native boundary and lineage | Suffix reasoning from another model | `test/loop/compaction/native_boundary_and_lineage_test.dart` | Suffix reasoning from another model | green |
| context-compaction → Preserved state and safe absence | Replay and fork after compaction | `test/loop/compaction/preserved_state_and_safe_absence_test.dart` | Replay and fork after compaction | green |
| context-compaction → Preserved state and safe absence | Unsupported policy stays explicit | `test/loop/compaction_test.dart` | context-compaction: Unsupported policy stays explicit | green |
| context-compaction → Preserved state and safe absence | Mixed lineage history | `test/loop/compaction/preserved_state_and_safe_absence_test.dart` | Mixed lineage history | green |
| engine-rpc → Additive v1 fields in hello | Hello fields | `test/rpc/additive_v1_fields_in_hello_test.dart` | Hello fields | green |
| engine-rpc → Additive v1 fields in hello | Line client ignores new fields | `test/rpc/additive_v1_fields_in_hello_test.dart` | Line client ignores new fields | green |
| engine-rpc → Permission prompts carry their choices | Prefix grant offered | `test/rpc/permission_prompts_carry_their_choices_test.dart` | Prefix grant offered | green |
| engine-rpc → Permission prompts carry their choices | No grant for a chained command | `test/rpc/permission_prompts_carry_their_choices_test.dart` | No grant for a chained command | green |
| engine-rpc → Grant directory always present | Directory reached through a link | `test/rpc/grant_directory_always_present_test.dart` | Directory reached through a link | green |
| engine-rpc → Questions carry choices and free text | Question with choices and free text | `test/rpc/questions_carry_choices_and_free_text_test.dart` | Question with choices and free text | green |
| engine-rpc → Grant answers only for permission prompts | Free-text answer that reads like a grant | `test/rpc/grant_answers_only_for_permission_prompts_test.dart` | Free-text answer that reads like a grant | green |
| engine-rpc → Grant answers only for permission prompts | Relayed question choice named like a grant | `test/rpc/grant_answers_only_for_permission_prompts_test.dart` | Relayed question choice named like a grant | green |
| engine-rpc → Grant answers only for permission prompts | Path grant without a word count | `test/rpc/grant_answers_only_for_permission_prompts_test.dart` | Path grant without a word count | green |
| engine-rpc → Answer with a grant scope | Prefix answer | `test/rpc/answer_with_a_grant_scope_test.dart` | Prefix answer | green |
| engine-rpc → Answer with a grant scope | Whole-command answer is exact | `test/rpc/answer_with_a_grant_scope_test.dart` | Whole-command answer is exact | green |
| engine-rpc → Answer with a grant scope | Prefix too long | `test/rpc/answer_with_a_grant_scope_test.dart` | Prefix too long | green |
| engine-rpc → Child models after a switch | Three roles after a switch | `test/rpc/child_models_after_a_switch_test.dart` | Three roles after a switch | green |
| engine-rpc → Select model and effort | Select while idle | `test/rpc/select_model_and_effort_test.dart` | Select while idle | green |
| engine-rpc → Select model and effort | Unknown model | `test/rpc/select_model_and_effort_test.dart` | Unknown model | green |
| engine-rpc → Selection while a turn runs | Model switch while a turn runs | `test/rpc/selection_while_a_turn_runs_test.dart` | Model switch while a turn runs | green |
| engine-rpc → Selection while a turn runs | Effort while a turn runs | `test/rpc/selection_while_a_turn_runs_test.dart` | Effort while a turn runs | green |
| engine-rpc → Model switch checks | Select a model | `test/rpc/model_switch_checks_test.dart` | Select a model | green |
| engine-rpc → Model switch checks | Compacted under another model | `test/rpc/model_switch_checks_test.dart` | Compacted under another model | green |
| engine-rpc → Selection checked at submit | Submit after a rewind invalidates a switch | `test/rpc/selection_checked_at_submit_test.dart` | Submit after a rewind invalidates a switch | green |
| engine-rpc → Selection checked at submit | Rewind committing while a submit checks | `test/rpc/selection_checked_at_submit_test.dart` | Rewind committing while a submit checks | green |
| engine-rpc → Selection checked at submit | Rewind leaves a compatible boundary | `test/rpc/selection_checked_at_submit_test.dart` | Rewind leaves a compatible boundary | green |
| engine-rpc → Status names its selection | Switch accepted before the exchange ends | `test/rpc/status_names_its_selection_test.dart` | Switch accepted before the exchange ends | green |
| engine-rpc → Status names its selection | Switch accepted while a status is being written | `test/rpc/status_names_its_selection_test.dart` | Switch accepted while a status is being written | green |
| engine-rpc → Status names its selection | Two statuses for one selection | `test/rpc/status_names_its_selection_test.dart` | Two statuses for one selection | green |
| engine-rpc → Status names its selection | Commit between a status and a replacement snapshot | `test/rpc/status_names_its_selection_test.dart` | Commit between a status and a replacement snapshot | green |
| engine-rpc → Status names its selection | Selection changes while an exchange-end status waits in the pump | `test/rpc/status_names_its_selection_test.dart` | Selection changes while an exchange-end status waits in the pump | green |
| engine-rpc → Status names its selection | Exchange-end status discarded before materialization | `test/rpc/status_names_its_selection_test.dart` | Exchange-end status discarded before materialization | green |
| engine-rpc → Reasoning items across a model switch | Earlier reasoning under another model | `test/rpc/reasoning_items_across_a_model_switch_test.dart` | Earlier reasoning under another model | green |
| engine-rpc → Reasoning items across a model switch | Model switch after an instruction change | `test/rpc/reasoning_items_across_a_model_switch_test.dart` | Model switch after an instruction change | green |
| engine-rpc → Steer command | Steer reply | `test/rpc/steer_command_test.dart` | Steer reply | green |
| engine-rpc → Steer command | Steer for an exchange that stopped | `test/rpc/steer_command_test.dart` | Steer for an exchange that stopped | green |
| engine-rpc → Steer command | Admission refused by a closed writer | `test/rpc/steer_command_test.dart` | Admission refused by a closed writer | green |
| engine-rpc → Steer command | Over-long steer line | `test/rpc/steer_command_test.dart` | Over-long steer line | green |
| engine-rpc → Steer replies | Known id after its exchange ended | `test/rpc/steer_replies_test.dart` | Known id after its exchange ended | green |
| engine-rpc → Ready for the next submit | Submit right after completion | `test/rpc/ready_for_the_next_submit_test.dart` | Submit right after completion | green |
| engine-rpc → Bounded result reads | Tail of a result | `test/rpc/bounded_result_reads_test.dart` | Tail of a result | green |
| engine-rpc → Bounded result reads | Interrupt during a long read | `test/rpc/bounded_result_reads_test.dart` | Interrupt during a long read | green |
| engine-rpc → Bounded result reads | Client stops reading output | `test/rpc/bounded_result_reads_test.dart` | Client stops reading output | green |
| engine-rpc → Bounded result reads | Too many reads | `test/rpc/bounded_result_reads_test.dart` | Too many reads | green |
| engine-rpc → Bounded result reads | Handle not in the tree | `test/rpc/bounded_result_reads_test.dart` | Handle not in the tree | green |
| engine-rpc → Bounded result reads | Completed reads remain charged while output stalls | `test/rpc/bounded_result_reads_test.dart` | Completed reads remain charged while output stalls | green |
| engine-rpc → Asynchronous output pauses command reading | Asynchronous result crosses the reliable-output threshold | `test/rpc/asynchronous_output_pauses_command_reading_test.dart` | Asynchronous result crosses the reliable-output threshold | green |
| engine-rpc → Asynchronous output pauses command reading | Output exactly at the threshold | `test/rpc/asynchronous_output_pauses_command_reading_test.dart` | Output exactly at the threshold | green |
| engine-rpc → Asynchronous output pauses command reading | Initial snapshot reservation at the threshold | `test/rpc/asynchronous_output_pauses_command_reading_test.dart` | Initial snapshot reservation at the threshold | green |
| engine-rpc → Output failure stops the engine | Output failure while command reading is paused | `test/rpc/output_failure_stops_the_engine_test.dart` | Output failure while command reading is paused | green |
| engine-rpc → Output failure stops the engine | Output failure while command reading is enabled | `test/rpc/output_failure_stops_the_engine_test.dart` | Output failure while command reading is enabled | green |
| engine-rpc → Engine exit skips its failed output | Final RPC flush fails after input EOF | `test/rpc/engine_exit_skips_its_failed_output_test.dart` | Final RPC flush fails after input EOF | green |
| engine-rpc → Engine exit skips its failed output | Startup failure output fails | `test/rpc/engine_exit_skips_its_failed_output_test.dart` | Startup failure output fails | green |
| engine-rpc → Engine exit skips its failed output | Clean RPC exit keeps its final flush | `test/rpc/engine_exit_skips_its_failed_output_test.dart` | Clean RPC exit keeps its final flush | green |
| engine-rpc → Failed result read is addressed | File read fails after dispatch | `test/rpc/failed_result_read_is_addressed_test.dart` | File read fails after dispatch | green |
| engine-rpc → Failed result read is addressed | File failure after the timeout | `test/rpc/failed_result_read_is_addressed_test.dart` | File failure after the timeout | green |
| engine-rpc → Result read deadline | Read stalls past the deadline | `test/rpc/result_read_deadline_test.dart` | Read stalls past the deadline | green |
| engine-rpc → Result read deadline | Late completion after the timeout | `test/rpc/result_read_deadline_test.dart` | Late completion after the timeout | green |
| engine-rpc → Result read deadline | Four stalled reads and another request | `test/rpc/result_read_deadline_test.dart` | Four stalled reads and another request | green |
| engine-rpc → Full grant table marked on the prompt | Prompt with a full table | `test/rpc/full_grant_table_marked_on_the_prompt_test.dart` | Prompt with a full table | green |
| engine-rpc → Steer text per step bounded | Two large steers | `test/rpc/steer_text_per_step_bounded_test.dart` | Two large steers | green |
| engine-rpc → Steer text per step bounded | Attachment releases the steer byte allowance | `test/rpc/steer_text_per_step_bounded_test.dart` | Attachment releases the steer byte allowance | green |
| engine-rpc → Empty result pages | Start past the end | `test/rpc/empty_result_pages_test.dart` | Start past the end | green |
| engine-rpc → Empty result pages | Empty result | `test/rpc/empty_result_pages_test.dart` | Empty result | green |
| engine-rpc → Result replies correlated by id | Same range on different handles | `test/rpc/result_replies_correlated_by_id_test.dart` | Same range on different handles | green |
| engine-rpc → Result replies correlated by id | Longest accepted id | `test/rpc/result_replies_correlated_by_id_test.dart` | Longest accepted id | green |
| engine-rpc → Result replies correlated by id | Overlong id | `test/rpc/result_replies_correlated_by_id_test.dart` | Overlong id | green |
| engine-rpc → Result replies correlated by id | Two reads ending at the same line | `test/rpc/result_replies_correlated_by_id_test.dart` | Two reads ending at the same line | green |
| engine-rpc → Fixed reply destinations | Selection refused by destination | `test/rpc/fixed_reply_destinations_test.dart` | Selection refused by destination | green |
| engine-rpc → Fixed reply destinations | Interrupt failure addressed | `test/rpc/fixed_reply_destinations_test.dart` | Interrupt failure addressed | green |
| engine-rpc → Result ids in use | Fixed destination as a result id | `test/rpc/result_ids_in_use_test.dart` | Fixed destination as a result id | green |
| engine-rpc → Result ids in use | Result id equal to a running submit | `test/rpc/result_ids_in_use_test.dart` | Result id equal to a running submit | green |
| engine-rpc → Result ids in use | Id reused while a read runs | `test/rpc/result_ids_in_use_test.dart` | Id reused while a read runs | green |
| engine-rpc → Result id checked before capacity | Reused id while every slot is held | `test/rpc/result_id_checked_before_capacity_test.dart` | Reused id while every slot is held | green |
| engine-rpc → Result id checked before capacity | Reused id of a timed-out read | `test/rpc/result_id_checked_before_capacity_test.dart` | Reused id of a timed-out read | green |
| engine-rpc → Result id checked before capacity | Fresh id after a timeout | `test/rpc/result_id_checked_before_capacity_test.dart` | Fresh id after a timeout | green |
| engine-rpc → Result read limits | Tail longer than the result | `test/rpc/result_read_limits_test.dart` | Tail longer than the result | green |
| engine-rpc → Result read limits | Byte cap | `test/rpc/result_read_limits_test.dart` | Byte cap | green |
| engine-rpc → Result read limits | Escaping counts | `test/rpc/result_read_limits_test.dart` | Escaping counts | green |
| engine-rpc → Result read limits | Empty result | `test/rpc/result_read_limits_test.dart` | Empty result | green |
| engine-rpc → Result read limits | Clamped tail exceeds one reply | `test/rpc/result_read_limits_test.dart` | Clamped tail exceeds one reply | green |
| engine-rpc → Result reader memory | Line far over the cap | `test/rpc/result_reader_memory_test.dart` | Line far over the cap | green |
| engine-rpc → Result line decoding | Malformed bytes between valid lines | `test/rpc/result_line_decoding_test.dart` | Malformed bytes between valid lines | green |
| engine-rpc → Result line decoding | Character across the cut | `test/rpc/result_line_decoding_test.dart` | Character across the cut | green |
| engine-rpc → Result line decoding | CRLF split across chunks | `test/rpc/result_line_decoding_test.dart` | CRLF split across chunks | green |
| engine-rpc → Result line decoding | Standalone CR kept | `test/rpc/result_line_decoding_test.dart` | Standalone CR kept | green |
| engine-rpc → Result line decoding | Character across a chunk boundary | `test/rpc/result_line_decoding_test.dart` | Character across a chunk boundary | green |
| engine-rpc → Result read ranges and long lines | Overlong line | `test/rpc/result_read_ranges_and_long_lines_test.dart` | Overlong line | green |
| engine-rpc → Result read ranges and long lines | Line much larger than the cap | `test/rpc/result_read_ranges_and_long_lines_test.dart` | Line much larger than the cap | green |
| engine-rpc → Result read ranges and long lines | Invalid range | `test/rpc/result_read_ranges_and_long_lines_test.dart` | Invalid range | green |
| engine-rpc → Result read ranges and long lines | Start past the end | `test/rpc/result_read_ranges_and_long_lines_test.dart` | Start past the end | green |
| engine-rpc → Result read ranges and long lines | Invalid range on an empty result | `test/rpc/result_read_ranges_and_long_lines_test.dart` | Invalid range on an empty result | green |
| engine-rpc → Result reads at shutdown | Shutdown during a read | `test/rpc/result_reads_at_shutdown_test.dart` | Shutdown during a read | green |
| engine-rpc → Result reads at shutdown | End of input with a file gate that never opens | `test/rpc/result_reads_at_shutdown_test.dart` | End of input with a file gate that never opens | green |
| engine-rpc → Result reads at shutdown | Fatal shutdown after a read timed out | `test/rpc/result_reads_at_shutdown_test.dart` | Fatal shutdown after a read timed out | green |
| engine-rpc → Dismiss command | One id for two targets | `test/rpc/dismiss_command_test.dart` | One id for two targets | green |
| engine-rpc → Dismiss command | Retry after a lost reply | `test/rpc/dismiss_command_test.dart` | Retry after a lost reply | green |
| engine-rpc → Dismiss command | Dismiss while a turn runs | `test/rpc/dismiss_command_test.dart` | Dismiss while a turn runs | green |
| engine-rpc → Dismiss command | Dismiss refused while an interrupt is outstanding | `test/rpc/dismiss_command_test.dart` | Dismiss refused while an interrupt is outstanding | green |
| engine-rpc → Reply destinations never shared | Steer named after an outstanding interrupt | `test/rpc/reply_destinations_never_shared_test.dart` | Steer named after an outstanding interrupt | green |
| engine-rpc → Reply destinations never shared | Status of a recorded request named interrupt | `test/rpc/reply_destinations_never_shared_test.dart` | Status of a recorded request named interrupt | green |
| engine-rpc → Signals and client loss | Ctrl-C reaches the engine | `test/rpc/process_test.dart` | [unix] SIGINT to the engine does not stop the exchange | green |
| engine-rpc → Signals and client loss | Client exits mid-exchange | `test/rpc/signals_and_client_loss_test.dart` | Client exits mid-exchange | green |
| engine-rpc → Signals and client loss | Output failure after input EOF | `test/rpc/signals_and_client_loss_test.dart` | Output failure after input EOF | green |
| engine-rpc → Materialization then ordered updates | Client tree matches the engine | `test/rpc/materialization_then_ordered_updates_test.dart` | Client tree matches the engine | green |
| engine-rpc → Materialization then ordered updates | Shutdown commits after update publication stops | `test/rpc/materialization_then_ordered_updates_test.dart` | Shutdown commits after update publication stops | green |
| engine-rpc → Materialization then ordered updates | Shutdown after the attachment decision | `test/rpc/materialization_then_ordered_updates_test.dart` | Shutdown after the attachment decision | green |
| engine-rpc → Materialization then ordered updates | Commit before initial snapshot materialization | `test/rpc/materialization_then_ordered_updates_test.dart` | Commit before initial snapshot materialization | green |
| engine-rpc → Materialization then ordered updates | Rewind committed | `test/rpc/materialization_then_ordered_updates_test.dart` | Rewind committed | green |
| engine-rpc → Materialization then ordered updates | Rewind crosses the droppable limit | `test/rpc/materialization_then_ordered_updates_test.dart` | Rewind crosses the droppable limit | green |
| engine-rpc → Materialization then ordered updates | Rewind while a resync is pending | `test/rpc/materialization_then_ordered_updates_test.dart` | Rewind while a resync is pending | green |
| engine-rpc → Materialization then ordered updates | Offsets after resume | `test/rpc/materialization_then_ordered_updates_test.dart` | Offsets after resume | green |
| engine-rpc → Materialization then ordered updates | Torn tail followed by request recovery | `test/rpc/materialization_then_ordered_updates_test.dart` | Torn tail followed by request recovery | green |
| engine-rpc → Resync of a slow client | Client stops reading | `test/rpc/resync_of_a_slow_client_test.dart` | Client stops reading | green |
| engine-rpc → Resync of a slow client | Stalled reader below the droppable threshold | `test/rpc/resync_of_a_slow_client_test.dart` | Stalled reader below the droppable threshold | green |
| engine-rpc → Resync of a slow client | Mixed droppable backlog crosses the limit | `test/rpc/resync_of_a_slow_client_test.dart` | Mixed droppable backlog crosses the limit | green |
| engine-rpc → Resync of a slow client | Repeated overflow while stalled | `test/rpc/resync_of_a_slow_client_test.dart` | Repeated overflow while stalled | green |
| engine-rpc → Resync of a slow client | Commands while output is stalled | `test/rpc/resync_of_a_slow_client_test.dart` | Commands while output is stalled | green |
| engine-rpc → Resync of a slow client | Client keeps up | `test/rpc/resync_of_a_slow_client_test.dart` | Client keeps up | green |
| engine-rpc → Resync of a slow client | Droppable overflow despite a prompt reader | `test/rpc/resync_of_a_slow_client_test.dart` | Droppable overflow despite a prompt reader | green |
| engine-rpc → Resync of a slow client | Prompt reader during rewind | `test/rpc/resync_of_a_slow_client_test.dart` | Prompt reader during rewind | green |
| engine-rpc → Resync of a slow client | Second rewind before the first resync is consumed | `test/rpc/resync_of_a_slow_client_test.dart` | Second rewind before the first resync is consumed | green |
| engine-rpc → Interrupt, answer and status | Status after a crash | `test/rpc/process_test.dart` | status of a request killed mid-exchange is interrupted effect-uncertain | green |
| engine-rpc → Interrupt, answer and status | Unknown request | `test/rpc/server_test.dart` | status of an unknown id is not-admitted | green |
| engine-rpc → Interrupt, answer and status | Wrong answer | `test/rpc/server_test.dart` | answer outside the choices errors and the prompt stays open | green |
| engine-rpc → Interrupt, answer and status | Interrupt during the end record's flush | `test/rpc/interrupt_answer_and_status_test.dart` | Interrupt during the end record's flush | green |
| engine-rpc → Interrupt, answer and status | Interrupt during the request completion's flush | `test/rpc/interrupt_answer_and_status_test.dart` | Interrupt during the request completion's flush | green |
| engine-rpc → Interrupt, answer and status | Status after an interrupt before the end record | `test/rpc/interrupt_answer_and_status_test.dart` | Status after an interrupt before the end record | green |
| line-client → Client over the engine process | Start | `test/client/client_over_the_engine_process_test.dart` | Start | green |
| line-client → Client over the engine process | Engine cannot start | `test/client/client_over_the_engine_process_test.dart` | Engine cannot start | green |
| line-client → Client over the engine process | Piped input selects the line client | `test/client/client_over_the_engine_process_test.dart` | Piped input selects the line client | green |
| line-client → Native Windows and Linux | Windows console | `test/client/native_windows_and_linux_test.dart` | Windows console | green |
| line-client → Native Windows and Linux | Non-terminal input | `test/client/process_test.dart` | piped two lines run in order and exit at end of input | green |
| line-client → Answering prompts | Allow a command | `test/client/client_test.dart` | typing 1 at a permission prompt sends allow for its key | green |
| line-client → Answering prompts | Two permission prompts | `test/client/client_test.dart` | second prompt is queued and each answer binds to one key | green |
| line-client → Answering prompts | Refused answer keeps the active prompt | `test/client/client_test.dart` | refused answer keeps the active prompt and the queue | green |
| line-client → Answering prompts | Withdrawal advances the queue | `test/client/client_test.dart` | withdrawals remove queued keys and advance the active one | green |
| line-client → Answering prompts | Invalid choice | `test/client/client_test.dart` | invalid choice is refused locally and asked again | green |
| line-client → Answering prompts | Late refusal after a withdrawal | `test/client/answering_prompts_test.dart` | Late refusal after a withdrawal | green |
| line-client → Ctrl-C | Interrupt a running exchange | `test/client/client_test.dart` | two Ctrl-C while running send exactly one interrupt | green |
| line-client → Ctrl-C | Engine stuck on exit | `test/client/client_test.dart` | engine still alive 15 s after stdin closes is killed | green |
| line-client → Ctrl-C | Engine ending its agents on exit | `test/client/client_test.dart` | the exit grace outlasts the shutdown of an agent job | green |
| line-client → Ctrl-C | Interrupt across exchanges | `test/client/ctrl_c_test.dart` | Interrupt across exchanges | green |
| reasoning-effort → Effort precedence and default | Flag overrides config | `test/cli/effort_test.dart` | flag effort overrides user config in rpc startup | green |
| reasoning-effort → Effort precedence and default | Config alone | `test/cli/effort_test.dart` | config effort reaches request without flag | green |
| reasoning-effort → Effort precedence and default | Resume without selection | `test/cli/effort_test.dart` | resume without effort does not inherit historical selection | green |
| reasoning-effort → Effort precedence and default | Explicit none | `test/cli/effort_test.dart` | explicit none reaches wire rather than omission | green |
| reasoning-effort → Effort precedence and default | Select between exchanges | `test/loop/effort/effort_precedence_and_default_test.dart` | Select between exchanges | green |
| reasoning-effort → Effort precedence and default | Select is not carried across a restart | `test/loop/effort/effort_precedence_and_default_test.dart` | Select is not carried across a restart | green |
| reasoning-effort → Consistent effort on requests | Tool round and safe retry | `test/loop/driver_test.dart` | tool follow-up and permitted retry keep selected effort | green |
| reasoning-effort → Consistent effort on requests | Backend rejects selected effort | `test/loop/driver_test.dart` | invalid request for effort fails without downgrade or resend | green |
| reasoning-effort → Consistent effort on requests | Select during an exchange | `test/loop/effort/consistent_effort_on_requests_test.dart` | Select during an exchange | green |
| reasoning-effort → Internal agents inherit effort | Parent override reaches reviewer | `test/jobs/agent_effort_test.dart` | reviewer child inherits parent override across role model selection | green |
| reasoning-effort → Internal agents inherit effort | Config changes before launch | `test/jobs/agent_effort_test.dart` | child inherits provider default despite edited config | green |
| reasoning-effort → Internal agents inherit effort | Select before a launch in the same exchange | `test/loop/effort/internal_agents_inherit_effort_test.dart` | Select before a launch in the same exchange | green |
| result-store → Immutable full-result bytes | Large result stored whole | `test/results/result_store_test.dart` | 50 MiB result stored whole with backpressure | green |
| result-store → Immutable full-result bytes | Producer fails after emitting output | `test/results/result_store_test.dart` | producer failure finalizes the accepted prefix | green |
| result-store → Immutable full-result bytes | Storage fails during write | `test/results/result_store_test.dart` | storage failure returns no descriptor and names the temp file | green |
| result-store → Immutable full-result bytes | Overlong line cut for an RPC read | `test/results/immutable_full_result_bytes_test.dart` | Overlong line cut for an RPC read | green |
| session-tree → Journal-only rewind | Rewind removes later turn-anchored state | `test/session/rewind_test.dart` | rewind restores end-of-turn state and keeps meta | green |
| session-tree → Journal-only rewind | Invalid rewind target is rejected | `test/session/rewind_test.dart` | invalid rewind target is rejected | green |
| session-tree → Journal-only rewind | Rewind survives replay | `test/session/rewind_test.dart` | two rewinds survive replay | green |
| session-tree → Journal-only rewind | Rewind that restores a running exchange | `test/session/journal_only_rewind_test.dart` | Rewind that restores a running exchange | green |
| session-tree → Request admission and outcome correlation | Duplicate after rewind is not re-executed | `test/session/requests_test.dart` | duplicate after rewind returns recorded outcome | green |
| session-tree → Request admission and outcome correlation | Simultaneous duplicate admissions | `test/session/requests_test.dart` | simultaneous duplicate admissions admit exactly once | green |
| session-tree → Request admission and outcome correlation | Request id collision | `test/session/requests_test.dart` | request id collision is rejected including concurrently | green |
| session-tree → Request admission and outcome correlation | Dismiss is not admitted | `test/session/request_admission_and_outcome_correlation_test.dart` | Dismiss is not admitted | green |
| session-tree → Resume finalizes interrupted requests | Admitted request becomes interrupted | `test/session/resume_finalizes_interrupted_requests_test.dart` | Admitted request becomes interrupted | green |
| session-tree → Resume finalizes interrupted requests | Recovery append fails | `test/session/requests_test.dart` | recovery append failure fails the open | green |
| session-tree → Resume finalizes interrupted requests | Delivered steer settled | `test/session/resume_finalizes_interrupted_requests_test.dart` | Delivered steer settled | green |
| session-tree → Resume finalizes interrupted requests | Undelivered steer dropped | `test/session/resume_finalizes_interrupted_requests_test.dart` | Undelivered steer dropped | green |
| session-tree → Resume finalizes interrupted requests | Fork reuses a steer id | `test/session/resume_finalizes_interrupted_requests_test.dart` | Fork reuses a steer id | green |
| session-tree → Resume finalizes interrupted requests | Recovery cut partway | `test/session/resume_finalizes_interrupted_requests_test.dart` | Recovery cut partway | green |
| session-tree → Stale steer recorded as failed | Duplicate of a stale drop after reopen | `test/session/stale_steer_recorded_as_failed_test.dart` | Duplicate of a stale drop after reopen | green |
| terminal-client → Fullscreen client start | Terminal start | `test/tui/client/fullscreen_client_start_test.dart` | Terminal start | green |
| terminal-client → Fullscreen client start | Output redirected | `test/tui/client/fullscreen_client_start_test.dart` | Output redirected | green |
| terminal-client → Fullscreen client start | Engine fails at start | `test/tui/client/fullscreen_client_start_test.dart` | Engine fails at start | green |
| terminal-client → Terminal-safe text | Escape sequence in tool output | `test/tui/client/terminal_safe_text_test.dart` | Escape sequence in tool output | green |
| terminal-client → Terminal-safe text | Literal escape notation | `test/tui/client/terminal_safe_text_test.dart` | Literal escape notation | green |
| terminal-client → Terminal-safe text | Invalid surrogate | `test/tui/client/terminal_safe_text_test.dart` | Invalid surrogate | green |
| terminal-client → Tabs in safe text | Tab in an approval target | `test/tui/client/tabs_in_safe_text_test.dart` | Tab in an approval target | green |
| terminal-client → Line feeds in safe text | Line feed in a target | `test/tui/client/line_feeds_in_safe_text_test.dart` | Line feed in a target | green |
| terminal-client → Safe text in the exit printout | Literal escape in the printout | `test/tui/client/safe_text_in_the_exit_printout_test.dart` | Literal escape in the printout | green |
| terminal-client → Screen layout | Running turn | `test/tui/client/screen_layout_test.dart` | Running turn | green |
| terminal-client → Screen layout | Small window | `test/tui/client/screen_layout_test.dart` | Small window | green |
| terminal-client → Dock limits | Long target at the minimum size | `test/tui/client/dock_limits_test.dart` | Long target at the minimum size | green |
| terminal-client → Dock limits | Everything at once at the minimum size | `test/tui/client/dock_limits_test.dart` | Everything at once at the minimum size | green |
| terminal-client → Dock growth order | Target gets the spare rows | `test/tui/client/dock_growth_order_test.dart` | Target gets the spare rows | green |
| terminal-client → Dock growth order | Ten choices with a turn running and a queue | `test/tui/client/dock_growth_order_test.dart` | Ten choices with a turn running and a queue | green |
| terminal-client → Dock growth order | Ten choices at the minimum size | `test/tui/client/dock_growth_order_test.dart` | Ten choices at the minimum size | green |
| terminal-client → Minimum window | Window too small | `test/tui/client/minimum_window_test.dart` | Window too small | green |
| terminal-client → Queue and composer rows | Many queued messages | `test/tui/client/queue_and_composer_rows_test.dart` | Many queued messages | green |
| terminal-client → Transcript from the tree | Step commits after streaming | `test/tui/client/transcript_from_the_tree_test.dart` | Step commits after streaming | green |
| terminal-client → Transcript from the tree | Steer block | `test/tui/client/transcript_from_the_tree_test.dart` | Steer block | green |
| terminal-client → Transcript from the tree | Resync mid-stream | `test/tui/client/transcript_from_the_tree_test.dart` | Resync mid-stream | green |
| terminal-client → Transcript from the tree | Rewind | `test/tui/client/transcript_from_the_tree_test.dart` | Rewind | green |
| terminal-client → Tool cards | Folded bash card | `test/tui/client/tool_cards_test.dart` | Folded bash card | green |
| terminal-client → Tool cards | Running card | `test/tui/client/tool_cards_test.dart` | Running card | green |
| terminal-client → Tool cards | Card from a snapshot | `test/tui/client/tool_cards_test.dart` | Card from a snapshot | green |
| terminal-client → Folded tail across replies | Four large lines | `test/tui/client/folded_tail_across_replies_test.dart` | Four large lines | green |
| terminal-client → Folded tail across replies | Oversized first tail line | `test/tui/client/folded_tail_across_replies_test.dart` | Oversized first tail line | green |
| terminal-client → Folded tail across replies | Recovery after a partly committed tail | `test/tui/client/folded_tail_across_replies_test.dart` | Recovery after a partly committed tail | green |
| terminal-client → Visible result pages pinned | Cache saturated by the viewport | `test/tui/client/visible_result_pages_pinned_test.dart` | Cache saturated by the viewport | green |
| terminal-client → Visible result pages pinned | Replies out of order before a frame | `test/tui/client/visible_result_pages_pinned_test.dart` | Replies out of order before a frame | green |
| terminal-client → Visible result pages pinned | Slow head unit | `test/tui/client/visible_result_pages_pinned_test.dart` | Slow head unit | green |
| terminal-client → Visible result pages pinned | Credits held when a new card scrolls in | `test/tui/client/visible_result_pages_pinned_test.dart` | Credits held when a new card scrolls in | green |
| terminal-client → Visible result pages pinned | Continuation orphaned by a view change | `test/tui/client/visible_result_pages_pinned_test.dart` | Continuation orphaned by a view change | green |
| terminal-client → Visible result pages pinned | More than 64 units fit | `test/tui/client/visible_result_pages_pinned_test.dart` | More than 64 units fit | green |
| terminal-client → Visible result pages pinned | Warm cache after scrolling up | `test/tui/client/visible_result_pages_pinned_test.dart` | Warm cache after scrolling up | green |
| terminal-client → Visible result pages pinned | Identical output scrolled in | `test/tui/client/visible_result_pages_pinned_test.dart` | Identical output scrolled in | green |
| terminal-client → Visible result pages pinned | Shared unit with a staged reply scrolled to the head | `test/tui/client/visible_result_pages_pinned_test.dart` | Shared unit with a staged reply scrolled to the head | green |
| terminal-client → Visible result pages pinned | Old continuation arriving after the replacement first reply | `test/tui/client/visible_result_pages_pinned_test.dart` | Old continuation arriving after the replacement first reply | green |
| terminal-client → Visible result pages pinned | Later reply first | `test/tui/client/visible_result_pages_pinned_test.dart` | Later reply first | green |
| terminal-client → Visible result pages pinned | Blank lines scrolled | `test/tui/client/visible_result_pages_pinned_test.dart` | Blank lines scrolled | green |
| terminal-client → Pages larger than the cache | Page of DEL lines with a cold cache | `test/tui/client/pages_larger_than_the_cache_test.dart` | Page of DEL lines with a cold cache | green |
| terminal-client → Pages larger than the cache | Scrolling inside the large page | `test/tui/client/pages_larger_than_the_cache_test.dart` | Scrolling inside the large page | green |
| terminal-client → Pages larger than the cache | Scroll while a read from the moved start is in flight | `test/tui/client/pages_larger_than_the_cache_test.dart` | Scroll while a read from the moved start is in flight | green |
| terminal-client → Pages larger than the cache | Large page shown by two cards | `test/tui/client/pages_larger_than_the_cache_test.dart` | Large page shown by two cards | green |
| terminal-client → Pages larger than the cache | Move inside the triggering reply | `test/tui/client/pages_larger_than_the_cache_test.dart` | Move inside the triggering reply | green |
| terminal-client → Pages larger than the cache | First visible line does not fit | `test/tui/client/pages_larger_than_the_cache_test.dart` | First visible line does not fit | green |
| terminal-client → Pages larger than the cache | Start moves inside an obsolete read | `test/tui/client/pages_larger_than_the_cache_test.dart` | Start moves inside an obsolete read | green |
| terminal-client → Pages larger than the cache | Start moves past an obsolete read | `test/tui/client/pages_larger_than_the_cache_test.dart` | Start moves past an obsolete read | green |
| terminal-client → Reads never overlap across units | Unfold while the tail read is held | `test/tui/client/reads_never_overlap_across_units_test.dart` | Unfold while the tail read is held | green |
| terminal-client → Reads never overlap across units | Fold while the page read is held | `test/tui/client/reads_never_overlap_across_units_test.dart` | Fold while the page read is held | green |
| terminal-client → Reads never overlap across units | Fold to a tail that straddles a held page read | `test/tui/client/reads_never_overlap_across_units_test.dart` | Fold to a tail that straddles a held page read | green |
| terminal-client → Reads never overlap across units | Fold while a page read covers the tail's end | `test/tui/client/reads_never_overlap_across_units_test.dart` | Fold while a page read covers the tail's end | green |
| terminal-client → Reads never overlap across units | Fold while every credit is held | `test/tui/client/reads_never_overlap_across_units_test.dart` | Fold while every credit is held | green |
| terminal-client → Admission after a start move | Busy retry, trim, then a start move | `test/tui/client/admission_after_a_start_move_test.dart` | Busy retry, trim, then a start move | green |
| terminal-client → Admission after a start move | Orphan discarded before the start move | `test/tui/client/admission_after_a_start_move_test.dart` | Orphan discarded before the start move | green |
| terminal-client → Admission after a start move | Orphan still in flight across the start move | `test/tui/client/admission_after_a_start_move_test.dart` | Orphan still in flight across the start move | green |
| terminal-client → Admission after a start move | Cancelled busy retry, then a start move | `test/tui/client/admission_after_a_start_move_test.dart` | Cancelled busy retry, then a start move | green |
| terminal-client → Admission after a start move | Recovery reply arrives after the busy deadline | `test/tui/client/admission_after_a_start_move_test.dart` | Recovery reply arrives after the busy deadline | green |
| terminal-client → Busy retry admission | Earlier unit retried after later units fill the cache | `test/tui/client/busy_retry_admission_test.dart` | Earlier unit retried after later units fill the cache | green |
| terminal-client → Busy retry admission | Retry removes a whole later unit | `test/tui/client/busy_retry_admission_test.dart` | Retry removes a whole later unit | green |
| terminal-client → Busy retry admission | Retried tail split across four replies | `test/tui/client/busy_retry_admission_test.dart` | Retried tail split across four replies | green |
| terminal-client → Busy retry admission | Same retried tail in one reply | `test/tui/client/busy_retry_admission_test.dart` | Same retried tail in one reply | green |
| terminal-client → Busy continuation recovery | Busy continuation of an unfolded page | `test/tui/client/busy_continuation_recovery_test.dart` | Busy continuation of an unfolded page | green |
| terminal-client → Busy continuation recovery | Busy continuation of a folded tail | `test/tui/client/busy_continuation_recovery_test.dart` | Busy continuation of a folded tail | green |
| terminal-client → Busy continuation recovery | Busy continuation behind an earlier unit | `test/tui/client/busy_continuation_recovery_test.dart` | Busy continuation behind an earlier unit | green |
| terminal-client → Busy continuation recovery | Retry cancelled after its prefix is trimmed | `test/tui/client/busy_continuation_recovery_test.dart` | Retry cancelled after its prefix is trimmed | green |
| terminal-client → Busy continuation recovery | Busy continuation does not hold back later units | `test/tui/client/busy_continuation_recovery_test.dart` | Busy continuation does not hold back later units | green |
| terminal-client → Busy continuation recovery | Trimmed tail recovered before the busy deadline | `test/tui/client/busy_continuation_recovery_test.dart` | Trimmed tail recovered before the busy deadline | green |
| terminal-client → Busy recovery from the admission start | Admission start moves inside a refused continuation | `test/tui/client/busy_recovery_from_the_admission_start_test.dart` | Admission start moves inside a refused continuation | green |
| terminal-client → Retries end at a view change | Scroll drops a staged predecessor before the retry | `test/tui/client/retries_end_at_a_view_change_test.dart` | Scroll drops a staged predecessor before the retry | green |
| terminal-client → Retries end at a view change | Busy retry dropped after a partly committed tail | `test/tui/client/retries_end_at_a_view_change_test.dart` | Busy retry dropped after a partly committed tail | green |
| terminal-client → Retries end at a view change | Busy retry dropped with no prefix kept | `test/tui/client/retries_end_at_a_view_change_test.dart` | Busy retry dropped with no prefix kept | green |
| terminal-client → Refusal deadlines survive fold changes | Fold during page backoff | `test/tui/client/refusal_deadlines_survive_fold_changes_test.dart` | Fold during page backoff | green |
| terminal-client → Refusal deadlines survive fold changes | Unfold during tail backoff | `test/tui/client/refusal_deadlines_survive_fold_changes_test.dart` | Unfold during tail backoff | green |
| terminal-client → Late refusal of an obsolete read | Page refusal arrives after folding | `test/tui/client/late_refusal_of_an_obsolete_read_test.dart` | Page refusal arrives after folding | green |
| terminal-client → Late refusal of an obsolete read | Tail refusal arrives after unfolding | `test/tui/client/late_refusal_of_an_obsolete_read_test.dart` | Tail refusal arrives after unfolding | green |
| terminal-client → Late refusal of an obsolete read | Orphan refusal arrives after the start move | `test/tui/client/late_refusal_of_an_obsolete_read_test.dart` | Orphan refusal arrives after the start move | green |
| terminal-client → Late refusal of an obsolete read | Late refusal after a staged predecessor is dropped by scrolling | `test/tui/client/late_refusal_of_an_obsolete_read_test.dart` | Late refusal after a staged predecessor is dropped by scrolling | green |
| terminal-client → Read orphaned by same-view trimming | Retry in flight when its prefix is trimmed | `test/tui/client/read_orphaned_by_same_view_trimming_test.dart` | Retry in flight when its prefix is trimmed | green |
| terminal-client → Read orphaned by same-view trimming | Ordinary continuation in flight when its prefix is trimmed | `test/tui/client/read_orphaned_by_same_view_trimming_test.dart` | Ordinary continuation in flight when its prefix is trimmed | green |
| terminal-client → Card output reads | Result read fails | `test/tui/client/card_output_reads_test.dart` | Result read fails | green |
| terminal-client → Card output reads | Result read completes after a resync | `test/tui/client/card_output_reads_test.dart` | Result read completes after a resync | green |
| terminal-client → Card output reads | Result read completes after a resync removed its card | `test/tui/client/card_output_reads_test.dart` | Result read completes after a resync removed its card | green |
| terminal-client → Card output reads | Wrapped lines evicted with their page | `test/tui/client/card_output_reads_test.dart` | Wrapped lines evicted with their page | green |
| terminal-client → Card output reads | Eviction above the view | `test/tui/client/card_output_reads_test.dart` | Eviction above the view | green |
| terminal-client → Card output reads | Overlong line | `test/tui/client/card_output_reads_test.dart` | Overlong line | green |
| terminal-client → Card output reads | Call without a result | `test/tui/client/card_output_reads_test.dart` | Call without a result | green |
| terminal-client → Card output reads | Failed head read releases staged replies | `test/tui/client/card_output_reads_test.dart` | Failed head read releases staged replies | green |
| terminal-client → Failed read settlement | Stalled head read with three staged successes | `test/tui/client/failed_read_settlement_test.dart` | Stalled head read with three staged successes | green |
| terminal-client → Failed read settlement | Busy refusal while reads are stalled | `test/tui/client/failed_read_settlement_test.dart` | Busy refusal while reads are stalled | green |
| terminal-client → Failed read settlement | Repeated view changes before the backoff ends | `test/tui/client/failed_read_settlement_test.dart` | Repeated view changes before the backoff ends | green |
| terminal-client → Failed read settlement | Busy deadline while all credits are held | `test/tui/client/failed_read_settlement_test.dart` | Busy deadline while all credits are held | green |
| terminal-client → Failed continuation settlement | Continuation fails behind an outstanding unit | `test/tui/client/failed_continuation_settlement_test.dart` | Continuation fails behind an outstanding unit | green |
| terminal-client → Failed continuation settlement | Same failure after the earlier unit committed | `test/tui/client/failed_continuation_settlement_test.dart` | Same failure after the earlier unit committed | green |
| terminal-client → Staged replies of a failed unit admitted | Failed unit's staged lines exceed the cache | `test/tui/client/staged_replies_of_a_failed_unit_admitted_test.dart` | Failed unit's staged lines exceed the cache | green |
| terminal-client → Staged replies of a failed unit admitted | Same overflow when the failure arrives after A | `test/tui/client/staged_replies_of_a_failed_unit_admitted_test.dart` | Same overflow when the failure arrives after A | green |
| terminal-client → Card reads around the view | Large resumed session | `test/tui/client/card_reads_around_the_view_test.dart` | Large resumed session | green |
| terminal-client → App-owned scrolling | Output while scrolled up | `test/tui/client/app_owned_scrolling_test.dart` | Output while scrolled up | green |
| terminal-client → App-owned scrolling | Resize while scrolled | `test/tui/client/app_owned_scrolling_test.dart` | Resize while scrolled | green |
| terminal-client → App-owned scrolling | Resize inside a block larger than one slice | `test/tui/client/app_owned_scrolling_test.dart` | Resize inside a block larger than one slice | green |
| terminal-client → App-owned scrolling | Resizes in a row | `test/tui/client/app_owned_scrolling_test.dart` | Resizes in a row | green |
| terminal-client → Bounded work in a visible frame | Combining marks in one cluster | `test/tui/client/bounded_work_in_a_visible_frame_test.dart` | Combining marks in one cluster | green |
| terminal-client → Bounded work in a visible frame | Width change over many tiny blocks | `test/tui/client/bounded_work_in_a_visible_frame_test.dart` | Width change over many tiny blocks | green |
| terminal-client → Transcript search and copy | Search | `test/tui/client/transcript_search_and_copy_test.dart` | Search | green |
| terminal-client → Search work per frame | Query changes during a scan | `test/tui/client/search_work_per_frame_test.dart` | Query changes during a scan | green |
| terminal-client → Search work per frame | Search in one large block | `test/tui/client/search_work_per_frame_test.dart` | Search in one large block | green |
| terminal-client → Search work per frame | Many tiny blocks with no match | `test/tui/client/search_work_per_frame_test.dart` | Many tiny blocks with no match | green |
| terminal-client → Search work per frame | Query changes during a many-block scan | `test/tui/client/search_work_per_frame_test.dart` | Query changes during a many-block scan | green |
| terminal-client → What search covers | Match only in card output | `test/tui/client/what_search_covers_test.dart` | Match only in card output | green |
| terminal-client → Search follows the transcript | Streamed match gone at commit | `test/tui/client/search_follows_the_transcript_test.dart` | Streamed match gone at commit | green |
| terminal-client → Search follows the transcript | Rewind removes the selected match | `test/tui/client/search_follows_the_transcript_test.dart` | Rewind removes the selected match | green |
| terminal-client → Search follows the transcript | Text appended during a search | `test/tui/client/search_follows_the_transcript_test.dart` | Text appended during a search | green |
| terminal-client → Search follows the transcript | Saturated search loses matches | `test/tui/client/search_follows_the_transcript_test.dart` | Saturated search loses matches | green |
| terminal-client → Search follows the transcript | Earlier block changes before the frontier | `test/tui/client/search_follows_the_transcript_test.dart` | Earlier block changes before the frontier | green |
| terminal-client → Search follows the transcript | Earlier replacement exceeds the cap | `test/tui/client/search_follows_the_transcript_test.dart` | Earlier replacement exceeds the cap | green |
| terminal-client → Search frontier block changed | Frontier block replaced by shorter text | `test/tui/client/search_frontier_block_changed_test.dart` | Frontier block replaced by shorter text | green |
| terminal-client → Search frontier block changed | Frontier block removed | `test/tui/client/search_frontier_block_changed_test.dart` | Frontier block removed | green |
| terminal-client → Search frontier block changed | Replacement block saturates the search | `test/tui/client/search_frontier_block_changed_test.dart` | Replacement block saturates the search | green |
| terminal-client → Search query size | Multibyte match across a slice boundary | `test/tui/client/search_query_size_test.dart` | Multibyte match across a slice boundary | green |
| terminal-client → Search query size | Multibyte match at the end of the transcript | `test/tui/client/search_query_size_test.dart` | Multibyte match at the end of the transcript | green |
| terminal-client → Search query size | Longest query with both boundary adjustments | `test/tui/client/search_query_size_test.dart` | Longest query with both boundary adjustments | green |
| terminal-client → Clipboard copies | Copy unavailable | `test/tui/client/clipboard_copies_test.dart` | Copy unavailable | green |
| terminal-client → Clipboard copies | Clipboard helper hangs | `test/tui/client/clipboard_copies_test.dart` | Clipboard helper hangs | green |
| terminal-client → Clipboard copies | Helper starts after the deadline | `test/tui/client/clipboard_copies_test.dart` | Helper starts after the deadline | green |
| terminal-client → Clipboard copies | Helper never reads its input | `test/tui/client/clipboard_copies_test.dart` | Helper never reads its input | green |
| terminal-client → Clipboard copy failures | Helper fails to start | `test/tui/client/clipboard_copy_failures_test.dart` | Helper fails to start | green |
| terminal-client → Clipboard copy failures | Broken input pipe while the helper runs | `test/tui/client/clipboard_copy_failures_test.dart` | Broken input pipe while the helper runs | green |
| terminal-client → Clipboard copy failures | Input close fails after the helper exited | `test/tui/client/clipboard_copy_failures_test.dart` | Input close fails after the helper exited | green |
| terminal-client → Clipboard copy failures | Helper exits with a nonzero status | `test/tui/client/clipboard_copy_failures_test.dart` | Helper exits with a nonzero status | green |
| terminal-client → Clipboard copy failures | Deadline passes while the payload is built | `test/tui/client/clipboard_copy_failures_test.dart` | Deadline passes while the payload is built | green |
| terminal-client → Clipboard copy failures | Input close still pending after a zero exit | `test/tui/client/clipboard_copy_failures_test.dart` | Input close still pending after a zero exit | green |
| terminal-client → Clipboard copy settles once | Input close fails after a nonzero exit settled the copy | `test/tui/client/clipboard_copy_settles_once_test.dart` | Input close fails after a nonzero exit settled the copy | green |
| terminal-client → Clipboard copy settles once | Killed helper outlives the deadline after an input failure | `test/tui/client/clipboard_copy_settles_once_test.dart` | Killed helper outlives the deadline after an input failure | green |
| terminal-client → Clipboard copy settles once | Kill after an input failure exits nonzero | `test/tui/client/clipboard_copy_settles_once_test.dart` | Kill after an input failure exits nonzero | green |
| terminal-client → Clipboard copy settles once | Helper start times out and then fails | `test/tui/client/clipboard_copy_settles_once_test.dart` | Helper start times out and then fails | green |
| terminal-client → Direct clipboard routes | Windows copy succeeds | `test/tui/client/direct_clipboard_routes_test.dart` | Windows copy succeeds | green |
| terminal-client → Direct clipboard routes | Windows clipboard call fails | `test/tui/client/direct_clipboard_routes_test.dart` | Windows clipboard call fails | green |
| terminal-client → Direct clipboard routes | OSC 52 write fails | `test/tui/client/direct_clipboard_routes_test.dart` | OSC 52 write fails | green |
| terminal-client → Direct clipboard routes | OSC 52 copy refused before the write | `test/tui/client/direct_clipboard_routes_test.dart` | OSC 52 copy refused before the write | green |
| terminal-client → Direct clipboard routes | Windows clipboard not released | `test/tui/client/direct_clipboard_routes_test.dart` | Windows clipboard not released | green |
| terminal-client → Direct clipboard routes | Escaped Windows copy with failed release | `test/tui/client/direct_clipboard_routes_test.dart` | Escaped Windows copy with failed release | green |
| terminal-client → Direct clipboard routes | Windows transfer and release both fail | `test/tui/client/direct_clipboard_routes_test.dart` | Windows transfer and release both fail | green |
| terminal-client → Windows clipboard owner window | Owner window passed to OpenClipboard | `test/tui/client/windows_clipboard_owner_window_test.dart` | Owner window passed to OpenClipboard | green |
| terminal-client → Windows clipboard owner window | Owner window unavailable | `test/tui/client/windows_clipboard_owner_window_test.dart` | Owner window unavailable | green |
| terminal-client → Windows clipboard owner window | Owner window destroyed after a failed open | `test/tui/client/windows_clipboard_owner_window_test.dart` | Owner window destroyed after a failed open | green |
| terminal-client → Windows clipboard release unresolved | Fresh copy after a failed release | `test/tui/client/windows_clipboard_release_unresolved_test.dart` | Fresh copy after a failed release | green |
| terminal-client → Windows clipboard release unresolved | Fresh copy after a failed transfer and release | `test/tui/client/windows_clipboard_release_unresolved_test.dart` | Fresh copy after a failed transfer and release | green |
| terminal-client → Windows clipboard release unresolved | Later copy on another thread | `test/tui/client/windows_clipboard_release_unresolved_test.dart` | Later copy on another thread | green |
| terminal-client → Partial OSC 52 write recovery | Partial OSC 52 write recovered | `test/tui/client/partial_osc_52_write_recovery_test.dart` | Partial OSC 52 write recovered | green |
| terminal-client → Partial OSC 52 write recovery | Partial OSC 52 write with failed recovery | `test/tui/client/partial_osc_52_write_recovery_test.dart` | Partial OSC 52 write with failed recovery | green |
| terminal-client → Stalled OSC 52 write | OSC 52 write outstanding at the deadline | `test/tui/client/stalled_osc_52_write_test.dart` | OSC 52 write outstanding at the deadline | green |
| terminal-client → Stalled OSC 52 write | Stalled OSC 52 write fails late | `test/tui/client/stalled_osc_52_write_test.dart` | Stalled OSC 52 write fails late | green |
| terminal-client → Stalled OSC 52 recovery write | Recovery write outstanding at the deadline | `test/tui/client/stalled_osc_52_recovery_write_test.dart` | Recovery write outstanding at the deadline | green |
| terminal-client → Stalled OSC 52 recovery write | Recovery write fails after the deadline | `test/tui/client/stalled_osc_52_recovery_write_test.dart` | Recovery write fails after the deadline | green |
| terminal-client → Copied text bounded | Selection over the limit | `test/tui/client/copied_text_bounded_test.dart` | Selection over the limit | green |
| terminal-client → Copied text bounded | Selection with an unloaded page | `test/tui/client/copied_text_bounded_test.dart` | Selection with an unloaded page | green |
| terminal-client → Copied text bounded | Waiting copy after a resync | `test/tui/client/copied_text_bounded_test.dart` | Waiting copy after a resync | green |
| terminal-client → Copied text bounded | Selection over many short blocks | `test/tui/client/copied_text_bounded_test.dart` | Selection over many short blocks | green |
| terminal-client → Copied text bounded | Resync while the helper starts | `test/tui/client/copied_text_bounded_test.dart` | Resync while the helper starts | green |
| terminal-client → Copied text bounded | Resync after the handoff | `test/tui/client/copied_text_bounded_test.dart` | Resync after the handoff | green |
| terminal-client → Copied text bounded | Over the OSC 52 limit | `test/tui/client/copied_text_bounded_test.dart` | Over the OSC 52 limit | green |
| terminal-client → Copied text bounded | Streamed text committed during a copy | `test/tui/client/copied_text_bounded_test.dart` | Streamed text committed during a copy | green |
| terminal-client → Replies matched by kind | Refused grant answer during reads | `test/tui/client/replies_matched_by_kind_test.dart` | Refused grant answer during reads | green |
| terminal-client → Replies matched by kind | Accepted answer during reads | `test/tui/client/replies_matched_by_kind_test.dart` | Accepted answer during reads | green |
| terminal-client → Replies matched by kind | Refused selection during reads | `test/tui/client/replies_matched_by_kind_test.dart` | Refused selection during reads | green |
| terminal-client → Replies matched by kind | Interrupt failure | `test/tui/client/replies_matched_by_kind_test.dart` | Interrupt failure | green |
| terminal-client → Replies matched by kind | Generated read ids | `test/tui/client/replies_matched_by_kind_test.dart` | Generated read ids | green |
| terminal-client → Replies matched by kind | Dismiss id never a command name | `test/tui/client/replies_matched_by_kind_test.dart` | Dismiss id never a command name | green |
| terminal-client → One answer slot | Prompt model removal keeps the slot | `test/tui/client/one_answer_slot_test.dart` | Prompt model removal keeps the slot | green |
| terminal-client → Answer slot outlives a withdrawn prompt | Withdrawn after answering | `test/tui/client/answer_slot_outlives_a_withdrawn_prompt_test.dart` | Withdrawn after answering | green |
| terminal-client → Answer slot outlives a withdrawn prompt | Entering the editor while waiting | `test/tui/client/answer_slot_outlives_a_withdrawn_prompt_test.dart` | Entering the editor while waiting | green |
| terminal-client → Answer slot outlives a withdrawn prompt | Next prompt withdrawn while waiting | `test/tui/client/answer_slot_outlives_a_withdrawn_prompt_test.dart` | Next prompt withdrawn while waiting | green |
| terminal-client → Answer slot outlives a withdrawn prompt | Resync while the slot is held | `test/tui/client/answer_slot_outlives_a_withdrawn_prompt_test.dart` | Resync while the slot is held | green |
| terminal-client → Answer slot outlives a withdrawn prompt | Exit while the slot is held | `test/tui/client/answer_slot_outlives_a_withdrawn_prompt_test.dart` | Exit while the slot is held | green |
| terminal-client → Clipboard text representation | Embedded NUL on Windows | `test/tui/client/clipboard_text_representation_test.dart` | Embedded NUL on Windows | green |
| terminal-client → Clipboard text representation | Literal marker text beside a real control character | `test/tui/client/clipboard_text_representation_test.dart` | Literal marker text beside a real control character | green |
| terminal-client → Clipboard text representation | Tab in a tool argument | `test/tui/client/clipboard_text_representation_test.dart` | Tab in a tool argument | green |
| terminal-client → Clipboard text representation | Line feed in a tool argument | `test/tui/client/clipboard_text_representation_test.dart` | Line feed in a tool argument | green |
| terminal-client → Clipboard text representation | Selection ending inside an expanded tab | `test/tui/client/clipboard_text_representation_test.dart` | Selection ending inside an expanded tab | green |
| terminal-client → Clipboard helper owned until exit | Kill fails, helper exits later | `test/tui/client/clipboard_helper_owned_until_exit_test.dart` | Kill fails, helper exits later | green |
| terminal-client → Clipboard helper owned until exit | Timed-out helper slow to exit | `test/tui/client/clipboard_helper_owned_until_exit_test.dart` | Timed-out helper slow to exit | green |
| terminal-client → Clipboard provider outlives the helper | Next helper waits for the launched process | `test/tui/client/clipboard_provider_outlives_the_helper_test.dart` | Next helper waits for the launched process | green |
| terminal-client → Clipboard provider outlives the helper | Copy after a helper killed past the handoff | `test/tui/client/clipboard_provider_outlives_the_helper_test.dart` | Copy after a helper killed past the handoff | green |
| terminal-client → Clipboard provider outlives the helper | Helper route not qualified | `test/tui/client/clipboard_provider_outlives_the_helper_test.dart` | Helper route not qualified | green |
| terminal-client → Clipboard start at shutdown | Shutdown during a slow start | `test/tui/client/clipboard_start_at_shutdown_test.dart` | Shutdown during a slow start | green |
| terminal-client → Clipboard start at shutdown | Helper start completes after the guard | `test/tui/client/clipboard_start_at_shutdown_test.dart` | Helper start completes after the guard | green |
| terminal-client → Clipboard start at shutdown | Helper appears during the shutdown guard and does not exit | `test/tui/client/clipboard_start_at_shutdown_test.dart` | Helper appears during the shutdown guard and does not exit | green |
| terminal-client → Layered Esc | Esc while the answer slot is held | `test/tui/client/layered_esc_test.dart` | Esc while the answer slot is held | green |
| terminal-client → Layered Esc | Numbered deny while the answer slot is held | `test/tui/client/layered_esc_test.dart` | Numbered deny while the answer slot is held | green |
| terminal-client → Layered Esc | Overlay over a running turn | `test/tui/client/layered_esc_test.dart` | Overlay over a running turn | green |
| terminal-client → Layered Esc | Permission prompt open | `test/tui/client/layered_esc_test.dart` | Permission prompt open | green |
| terminal-client → One interrupt in flight | Repeated Esc | `test/tui/client/one_interrupt_in_flight_test.dart` | Repeated Esc | green |
| terminal-client → One interrupt in flight | Esc then Ctrl+C | `test/tui/client/one_interrupt_in_flight_test.dart` | Esc then Ctrl+C | green |
| terminal-client → One interrupt in flight | Delayed interrupt failure then a new exchange | `test/tui/client/one_interrupt_in_flight_test.dart` | Delayed interrupt failure then a new exchange | green |
| terminal-client → Ctrl+C by layer | Ctrl+C in the answer editor | `test/tui/client/ctrl_plus_c_by_layer_test.dart` | Ctrl+C in the answer editor | green |
| terminal-client → Ctrl+C by layer | Ctrl+C with a prompt open | `test/tui/client/ctrl_plus_c_by_layer_test.dart` | Ctrl+C with a prompt open | green |
| terminal-client → Ctrl+C by layer | Ctrl+C with a draft during a turn | `test/tui/client/ctrl_plus_c_by_layer_test.dart` | Ctrl+C with a draft during a turn | green |
| terminal-client → Ctrl+C by layer | Ctrl+C idle | `test/tui/client/ctrl_plus_c_by_layer_test.dart` | Ctrl+C idle | green |
| terminal-client → Esc on a question | Question open | `test/tui/client/esc_on_a_question_test.dart` | Question open | green |
| terminal-client → Approval prompt in the dock | Allow for this session with a prefix | `test/tui/client/approval_prompt_in_the_dock_test.dart` | Allow for this session with a prefix | green |
| terminal-client → Approval prompt in the dock | Refused answer | `test/tui/client/approval_prompt_in_the_dock_test.dart` | Refused answer | green |
| terminal-client → Prompt arming | Arming delay | `test/tui/client/prompt_arming_test.dart` | Arming delay | green |
| terminal-client → Prompt arming | Key read before the prompt was drawn | `test/tui/client/prompt_arming_test.dart` | Key read before the prompt was drawn | green |
| terminal-client → Prompt arming | Second prompt | `test/tui/client/prompt_arming_test.dart` | Second prompt | green |
| terminal-client → Prompt arming | Overlay over the prompt | `test/tui/client/prompt_arming_test.dart` | Overlay over the prompt | green |
| terminal-client → Arming evidence from the reader | Overlay opened over a prompt | `test/tui/client/arming_evidence_from_the_reader_test.dart` | Overlay opened over a prompt | green |
| terminal-client → Arming evidence from the reader | Main isolate stalled when Enter arrives | `test/tui/client/arming_evidence_from_the_reader_test.dart` | Main isolate stalled when Enter arrives | green |
| terminal-client → Arming evidence from the reader | Key split across reads at the boundary | `test/tui/client/arming_evidence_from_the_reader_test.dart` | Key split across reads at the boundary | green |
| terminal-client → Arming evidence from the reader | Key acquired before the overlay closed | `test/tui/client/arming_evidence_from_the_reader_test.dart` | Key acquired before the overlay closed | green |
| terminal-client → Arming evidence from the reader | Long idle with frame activity | `test/tui/client/arming_evidence_from_the_reader_test.dart` | Long idle with frame activity | green |
| terminal-client → Arming evidence from the reader | Enter in the last batch before the handoff fills | `test/tui/client/arming_evidence_from_the_reader_test.dart` | Enter in the last batch before the handoff fills | green |
| terminal-client → Arming evidence from the reader | Enter waiting in the terminal during a stall | `test/tui/client/arming_evidence_from_the_reader_test.dart` | Enter waiting in the terminal during a stall | green |
| terminal-client → Arming evidence from the reader | Enter deep in a backlog | `test/tui/client/arming_evidence_from_the_reader_test.dart` | Enter deep in a backlog | green |
| terminal-client → Arming evidence from the reader | Held ESC across the arming boundary | `test/tui/client/arming_evidence_from_the_reader_test.dart` | Held ESC across the arming boundary | green |
| terminal-client → Arming evidence from the reader | Held ESC across an overlay epoch | `test/tui/client/arming_evidence_from_the_reader_test.dart` | Held ESC across an overlay epoch | green |
| terminal-client → Arming evidence from the reader | Esc timeout after the cutoff | `test/tui/client/arming_evidence_from_the_reader_test.dart` | Esc timeout after the cutoff | green |
| terminal-client → Inspection before allowing a long target | Detail view closed before it was drawn | `test/tui/client/inspection_before_allowing_a_long_target_test.dart` | Detail view closed before it was drawn | green |
| terminal-client → Inspection before allowing a long target | Detail view drawn, then allow | `test/tui/client/inspection_before_allowing_a_long_target_test.dart` | Detail view drawn, then allow | green |
| terminal-client → Inspection before allowing a long target | Target longer than the detail view, closed early | `test/tui/client/inspection_before_allowing_a_long_target_test.dart` | Target longer than the detail view, closed early | green |
| terminal-client → Inspection before allowing a long target | Target longer than the detail view, scrolled through | `test/tui/client/inspection_before_allowing_a_long_target_test.dart` | Target longer than the detail view, scrolled through | green |
| terminal-client → Inspection before allowing a long target | Target revised after inspection | `test/tui/client/inspection_before_allowing_a_long_target_test.dart` | Target revised after inspection | green |
| terminal-client → Inspection before allowing a long target | Deny without inspection | `test/tui/client/inspection_before_allowing_a_long_target_test.dart` | Deny without inspection | green |
| terminal-client → Full grant table beside the scope | Command prefix with a full table at the minimum size | `test/tui/client/full_grant_table_beside_the_scope_test.dart` | Command prefix with a full table at the minimum size | green |
| terminal-client → Full grant table beside the scope | File grant with a full table at the minimum size | `test/tui/client/full_grant_table_beside_the_scope_test.dart` | File grant with a full table at the minimum size | green |
| terminal-client → Compact session scope | Huge prefix with a full table at the minimum size | `test/tui/client/compact_session_scope_test.dart` | Huge prefix with a full table at the minimum size | green |
| terminal-client → Compact session scope | Compact form too long at the minimum size | `test/tui/client/compact_session_scope_test.dart` | Compact form too long at the minimum size | green |
| terminal-client → Session scope in the choice row | Directory scope disclosed | `test/tui/client/session_scope_in_the_choice_row_test.dart` | Directory scope disclosed | green |
| terminal-client → Session scope in the choice row | Exact grant at the minimum size | `test/tui/client/session_scope_in_the_choice_row_test.dart` | Exact grant at the minimum size | green |
| terminal-client → Session scope in the choice row | File grant at the minimum size | `test/tui/client/session_scope_in_the_choice_row_test.dart` | File grant at the minimum size | green |
| terminal-client → Session scope in the choice row | Prefix changed after inspection at the minimum size | `test/tui/client/session_scope_in_the_choice_row_test.dart` | Prefix changed after inspection at the minimum size | green |
| terminal-client → Allow confirmed as shown | Prefix shortened and confirmed in one batch | `test/tui/client/allow_confirmed_as_shown_test.dart` | Prefix shortened and confirmed in one batch | green |
| terminal-client → Allow confirmed as shown | Choice changed and confirmed in one batch | `test/tui/client/allow_confirmed_as_shown_test.dart` | Choice changed and confirmed in one batch | green |
| terminal-client → Allow confirmed as shown | Digit for a choice not yet shown | `test/tui/client/allow_confirmed_as_shown_test.dart` | Digit for a choice not yet shown | green |
| terminal-client → Grant program shown | Two installations of one program | `test/tui/client/grant_program_shown_test.dart` | Two installations of one program | green |
| terminal-client → Grant program shown | Call without a working directory | `test/tui/client/grant_program_shown_test.dart` | Call without a working directory | green |
| terminal-client → Prompt detail and free-text answers | Long input | `test/tui/client/prompt_detail_and_free_text_answers_test.dart` | Long input | green |
| terminal-client → Answer allowance | Allowance boundary | `test/tui/client/answer_allowance_test.dart` | Allowance boundary | green |
| terminal-client → Answer allowance | Answering with a full budget | `test/tui/client/answer_allowance_test.dart` | Answering with a full budget | green |
| terminal-client → Withdrawn answer discarded | Question withdrawn while typing | `test/tui/client/withdrawn_answer_discarded_test.dart` | Question withdrawn while typing | green |
| terminal-client → Typed answers | Free-text question over a draft | `test/tui/client/typed_answers_test.dart` | Free-text question over a draft | green |
| terminal-client → Typed answers | Choices and free text | `test/tui/client/typed_answers_test.dart` | Choices and free text | green |
| terminal-client → Typed answers | Question withdrawn while typing | `test/tui/client/typed_answers_test.dart` | Question withdrawn while typing | green |
| terminal-client → Typed answers | Oversized answer | `test/tui/client/typed_answers_test.dart` | Oversized answer | green |
| terminal-client → Answer buffer | Near-full draft set aside | `test/tui/client/answer_buffer_test.dart` | Near-full draft set aside | green |
| terminal-client → Answer buffer | Steer returned while answering | `test/tui/client/answer_buffer_test.dart` | Steer returned while answering | green |
| terminal-client → Interrupt cancels automatic dispatch | Interrupt while the end record flushes | `test/tui/client/interrupt_cancels_automatic_dispatch_test.dart` | Interrupt while the end record flushes | green |
| terminal-client → Interrupt cancels automatic dispatch | Interrupt while the request completion flushes | `test/tui/client/interrupt_cancels_automatic_dispatch_test.dart` | Interrupt while the request completion flushes | green |
| terminal-client → Interrupt cancels automatic dispatch | Done learned from a snapshot after an interrupt | `test/tui/client/interrupt_cancels_automatic_dispatch_test.dart` | Done learned from a snapshot after an interrupt | green |
| terminal-client → Interrupt cancels automatic dispatch | Interrupted completion during shutdown | `test/tui/client/interrupt_cancels_automatic_dispatch_test.dart` | Interrupted completion during shutdown | green |
| terminal-client → Queued input and steering | Queue sent after the turn | `test/tui/client/queued_input_and_steering_test.dart` | Queue sent after the turn | green |
| terminal-client → Queued input and steering | End found in a snapshot | `test/tui/client/queued_input_and_steering_test.dart` | End found in a snapshot | green |
| terminal-client → Queued input and steering | End seen twice | `test/tui/client/queued_input_and_steering_test.dart` | End seen twice | green |
| terminal-client → Queued input and steering | Queue after an interrupt | `test/tui/client/queued_input_and_steering_test.dart` | Queue after an interrupt | green |
| terminal-client → Enter queues until the submit settles | Enter after admission before the exchange update | `test/tui/client/enter_queues_until_the_submit_settles_test.dart` | Enter after admission before the exchange update | green |
| terminal-client → Enter queues until the submit settles | Settled by a snapshot before the exchange shows | `test/tui/client/enter_queues_until_the_submit_settles_test.dart` | Settled by a snapshot before the exchange shows | green |
| terminal-client → Enter queues until the submit settles | Snapshot after admission shows only the exchange end | `test/tui/client/enter_queues_until_the_submit_settles_test.dart` | Snapshot after admission shows only the exchange end | green |
| terminal-client → Watched exchange identity | Exchange key reused after a rewind | `test/tui/client/watched_exchange_identity_test.dart` | Exchange key reused after a rewind | green |
| terminal-client → Sends checked against the line limit | Queue too large to send | `test/tui/client/sends_checked_against_the_line_limit_test.dart` | Queue too large to send | green |
| terminal-client → Sends checked against the line limit | Escaping makes the queue too large | `test/tui/client/sends_checked_against_the_line_limit_test.dart` | Escaping makes the queue too large | green |
| terminal-client → Sends checked against the line limit | Alt+M too large | `test/tui/client/sends_checked_against_the_line_limit_test.dart` | Alt+M too large | green |
| terminal-client → Commands never steer | Queued command cannot steer | `test/tui/client/commands_never_steer_test.dart` | Queued command cannot steer | green |
| terminal-client → Commands never steer | Command cannot steer | `test/tui/client/commands_never_steer_test.dart` | Command cannot steer | green |
| terminal-client → Commands sent alone | Client command with Alt+M | `test/tui/client/commands_sent_alone_test.dart` | Client command with Alt+M | green |
| terminal-client → Commands sent alone | Client command with a queue | `test/tui/client/commands_sent_alone_test.dart` | Client command with a queue | green |
| terminal-client → Commands sent alone | Alt+Up onto a nonempty draft | `test/tui/client/commands_sent_alone_test.dart` | Alt+Up onto a nonempty draft | green |
| terminal-client → Commands sent alone | Alt+Up with a queued command | `test/tui/client/commands_sent_alone_test.dart` | Alt+Up with a queued command | green |
| terminal-client → Commands sent alone | Alt+Up onto a command draft | `test/tui/client/commands_sent_alone_test.dart` | Alt+Up onto a command draft | green |
| terminal-client → Commands sent alone | Alt+Up onto an escaped slash draft | `test/tui/client/commands_sent_alone_test.dart` | Alt+Up onto an escaped slash draft | green |
| terminal-client → Commands sent alone | Text after a queued command | `test/tui/client/commands_sent_alone_test.dart` | Text after a queued command | green |
| terminal-client → Commands sent alone | Command after queued text | `test/tui/client/commands_sent_alone_test.dart` | Command after queued text | green |
| terminal-client → Commands sent alone | Command alone in the queue | `test/tui/client/commands_sent_alone_test.dart` | Command alone in the queue | green |
| terminal-client → Commands sent alone | Escaped literal slash later | `test/tui/client/commands_sent_alone_test.dart` | Escaped literal slash later | green |
| terminal-client → Returned steer text stays literal | Refused steer that reads like a command | `test/tui/client/returned_steer_text_stays_literal_test.dart` | Refused steer that reads like a command | green |
| terminal-client → Returned steer text stays literal | Return at the exact budget limit | `test/tui/client/returned_steer_text_stays_literal_test.dart` | Return at the exact budget limit | green |
| terminal-client → Returned steer text stays literal | Enter on a command that fills the budget | `test/tui/client/returned_steer_text_stays_literal_test.dart` | Enter on a command that fills the budget | green |
| terminal-client → Returned steer text stays literal | Literal steer at the exact limit | `test/tui/client/returned_steer_text_stays_literal_test.dart` | Literal steer at the exact limit | green |
| terminal-client → Returned steer text stays literal | Interrupt at the exact limit with a queued command | `test/tui/client/returned_steer_text_stays_literal_test.dart` | Interrupt at the exact limit with a queued command | green |
| terminal-client → Returned steer text stays literal | Deferred refusal at the exact limit | `test/tui/client/returned_steer_text_stays_literal_test.dart` | Deferred refusal at the exact limit | green |
| terminal-client → Returned steer text stays literal | Deferred refusal into an empty draft at the limit | `test/tui/client/returned_steer_text_stays_literal_test.dart` | Deferred refusal into an empty draft at the limit | green |
| terminal-client → Returned steer text stays literal | Admitted steer dropped at the exact limit | `test/tui/client/returned_steer_text_stays_literal_test.dart` | Admitted steer dropped at the exact limit | green |
| terminal-client → Returned steer text stays literal | Restored ahead of a command draft | `test/tui/client/returned_steer_text_stays_literal_test.dart` | Restored ahead of a command draft | green |
| terminal-client → Returned commands never take arguments | Interrupted queue with a command | `test/tui/client/returned_commands_never_take_arguments_test.dart` | Interrupted queue with a command | green |
| terminal-client → Returned commands never take arguments | Refused command submit with a queue | `test/tui/client/returned_commands_never_take_arguments_test.dart` | Refused command submit with a queue | green |
| terminal-client → Returned commands never take arguments | Refused deferred dispatch of a command | `test/tui/client/returned_commands_never_take_arguments_test.dart` | Refused deferred dispatch of a command | green |
| terminal-client → Returned commands never take arguments | Command returned into an empty draft | `test/tui/client/returned_commands_never_take_arguments_test.dart` | Command returned into an empty draft | green |
| terminal-client → Steering from the composer | Alt+M while a queue waits is not a transfer | `test/tui/client/steering_from_the_composer_test.dart` | Alt+M while a queue waits is not a transfer | green |
| terminal-client → Steering from the composer | Alt+M while awaiting admission | `test/tui/client/steering_from_the_composer_test.dart` | Alt+M while awaiting admission | green |
| terminal-client → Steering from the composer | Steer now | `test/tui/client/steering_from_the_composer_test.dart` | Steer now | green |
| terminal-client → Steering from the composer | Steer refused | `test/tui/client/steering_from_the_composer_test.dart` | Steer refused | green |
| terminal-client → Steering from the composer | Two dropped steers | `test/tui/client/steering_from_the_composer_test.dart` | Two dropped steers | green |
| terminal-client → Steering from the composer | Steer dropped | `test/tui/client/steering_from_the_composer_test.dart` | Steer dropped | green |
| terminal-client → Returned text goes to the draft | Steer refused just before a done end | `test/tui/client/returned_text_goes_to_the_draft_test.dart` | Steer refused just before a done end | green |
| terminal-client → Returned text goes to the draft | Done end before the steer's refusal | `test/tui/client/returned_text_goes_to_the_draft_test.dart` | Done end before the steer's refusal | green |
| terminal-client → Returned text goes to the draft | Refusal and end found in a snapshot | `test/tui/client/returned_text_goes_to_the_draft_test.dart` | Refusal and end found in a snapshot | green |
| terminal-client → Returned text goes to the draft | Refusal after the end | `test/tui/client/returned_text_goes_to_the_draft_test.dart` | Refusal after the end | green |
| terminal-client → Returned text goes to the draft | Drop found in a snapshot | `test/tui/client/returned_text_goes_to_the_draft_test.dart` | Drop found in a snapshot | green |
| terminal-client → Returned text goes to the draft | Steer refused because the queue is full | `test/tui/client/returned_text_goes_to_the_draft_test.dart` | Steer refused because the queue is full | green |
| terminal-client → Returned text goes to the draft | Drops in send order | `test/tui/client/returned_text_goes_to_the_draft_test.dart` | Drops in send order | green |
| terminal-client → Returned text goes to the draft | Return after editing an earlier return | `test/tui/client/returned_text_goes_to_the_draft_test.dart` | Return after editing an earlier return | green |
| terminal-client → Returned text goes to the draft | Escaped steer dropped after an earlier one | `test/tui/client/returned_text_goes_to_the_draft_test.dart` | Escaped steer dropped after an earlier one | green |
| terminal-client → Returned text goes to the draft | Escaped steer dropped before an earlier one | `test/tui/client/returned_text_goes_to_the_draft_test.dart` | Escaped steer dropped before an earlier one | green |
| terminal-client → Returned text goes to the draft | Edited escape behind a later return | `test/tui/client/returned_text_goes_to_the_draft_test.dart` | Edited escape behind a later return | green |
| terminal-client → Undelivered steers from earlier runs | Steer dropped by a restart | `test/tui/client/undelivered_steers_from_earlier_runs_test.dart` | Steer dropped by a restart | green |
| terminal-client → Client commands consume returned steers | Returned steer edited into a client command | `test/tui/client/client_commands_consume_returned_steers_test.dart` | Returned steer edited into a client command | green |
| terminal-client → Client commands consume returned steers | Picker opened with Alt+M on a returned steer | `test/tui/client/client_commands_consume_returned_steers_test.dart` | Picker opened with Alt+M on a returned steer | green |
| terminal-client → Client commands consume returned steers | Refused concealed command keeps the ids | `test/tui/client/client_commands_consume_returned_steers_test.dart` | Refused concealed command keeps the ids | green |
| terminal-client → Dismissal follows user action | Client dies before the user acts | `test/tui/client/dismissal_follows_user_action_test.dart` | Client dies before the user acts | green |
| terminal-client → Dismissal follows user action | Stale snapshot after a restore | `test/tui/client/dismissal_follows_user_action_test.dart` | Stale snapshot after a restore | green |
| terminal-client → Dismissal follows user action | Dismissal never recorded | `test/tui/client/dismissal_follows_user_action_test.dart` | Dismissal never recorded | green |
| terminal-client → Dismissal follows user action | Stale snapshot after a clear | `test/tui/client/dismissal_follows_user_action_test.dart` | Stale snapshot after a clear | green |
| terminal-client → Dismissal follows user action | Stale snapshot after resubmission | `test/tui/client/dismissal_follows_user_action_test.dart` | Stale snapshot after resubmission | green |
| terminal-client → Dismissal follows user action | Resubmitted but dismissal failed | `test/tui/client/dismissal_follows_user_action_test.dart` | Resubmitted but dismissal failed | green |
| terminal-client → Dismissal follows user action | Dismissal refused | `test/tui/client/dismissal_follows_user_action_test.dart` | Dismissal refused | green |
| terminal-client → Dismissal follows user action | Edited returned steer sent | `test/tui/client/dismissal_follows_user_action_test.dart` | Edited returned steer sent | green |
| terminal-client → Dismissal follows user action | Admission read after command input closed | `test/tui/client/dismissal_follows_user_action_test.dart` | Admission read after command input closed | green |
| terminal-client → Dismissal follows user action | Edited returned steer refused | `test/tui/client/dismissal_follows_user_action_test.dart` | Edited returned steer refused | green |
| terminal-client → Dismissal follows user action | Unrelated text after a clear | `test/tui/client/dismissal_follows_user_action_test.dart` | Unrelated text after a clear | green |
| terminal-client → Dismissal follows user action | Restored text sent | `test/tui/client/dismissal_follows_user_action_test.dart` | Restored text sent | green |
| terminal-client → One dismissal in flight | Held dismissal and 100 more from Alt+U | `test/tui/client/one_dismissal_in_flight_test.dart` | Held dismissal and 100 more from Alt+U | green |
| terminal-client → One dismissal in flight | Cleared draft carrying several returned ids | `test/tui/client/one_dismissal_in_flight_test.dart` | Cleared draft carrying several returned ids | green |
| terminal-client → One dismissal in flight | Command input closes before waiting dismissals are sent | `test/tui/client/one_dismissal_in_flight_test.dart` | Command input closes before waiting dismissals are sent | green |
| terminal-client → One dismissal in flight | Dismissal reply while the input reader stops | `test/tui/client/one_dismissal_in_flight_test.dart` | Dismissal reply while the input reader stops | green |
| terminal-client → Acknowledgement recorded before it is sent | Stale snapshot while a cleared steer waits for dismissal | `test/tui/client/acknowledgement_recorded_before_it_is_sent_test.dart` | Stale snapshot while a cleared steer waits for dismissal | green |
| terminal-client → Returned steers not listed twice | Resync after the return | `test/tui/client/returned_steers_not_listed_twice_test.dart` | Resync after the return | green |
| terminal-client → Returned steers not listed twice | Draft cleared | `test/tui/client/returned_steers_not_listed_twice_test.dart` | Draft cleared | green |
| terminal-client → Returned steers not listed twice | Resync after queueing a returned steer | `test/tui/client/returned_steers_not_listed_twice_test.dart` | Resync after queueing a returned steer | green |
| terminal-client → Returned steers not listed twice | Resync while a returned steer's resubmission awaits admission | `test/tui/client/returned_steers_not_listed_twice_test.dart` | Resync while a returned steer's resubmission awaits admission | green |
| terminal-client → Restoring an undelivered steer | Restore a steer | `test/tui/client/restoring_an_undelivered_steer_test.dart` | Restore a steer | green |
| terminal-client → Restoring an undelivered steer | Recovered text larger than the draft budget | `test/tui/client/restoring_an_undelivered_steer_test.dart` | Recovered text larger than the draft budget | green |
| terminal-client → Sent text kept until settled | Steer outcome unknown | `test/tui/client/sent_text_kept_until_settled_test.dart` | Steer outcome unknown | green |
| terminal-client → Pending text budget | Draft full with a steer pending | `test/tui/client/pending_text_budget_test.dart` | Draft full with a steer pending | green |
| terminal-client → Pending sends | Snapshot before the reply | `test/tui/client/pending_sends_test.dart` | Snapshot before the reply | green |
| terminal-client → Pending sends | Snapshot after admission | `test/tui/client/pending_sends_test.dart` | Snapshot after admission | green |
| terminal-client → Settled without the exchange node | Exchange never seen | `test/tui/client/settled_without_the_exchange_node_test.dart` | Exchange never seen | green |
| terminal-client → Alt+M before the turn starts | Alt+M before the reply | `test/tui/client/alt_plus_m_before_the_turn_starts_test.dart` | Alt+M before the reply | green |
| terminal-client → Alt+M before the turn starts | Reply before the exchange update | `test/tui/client/alt_plus_m_before_the_turn_starts_test.dart` | Reply before the exchange update | green |
| terminal-client → Alt+M before the turn starts | Client command on Alt+M while awaiting admission | `test/tui/client/alt_plus_m_before_the_turn_starts_test.dart` | Client command on Alt+M while awaiting admission | green |
| terminal-client → Alt+M before the turn starts | Client command on Alt+M before the exchange shows | `test/tui/client/alt_plus_m_before_the_turn_starts_test.dart` | Client command on Alt+M before the exchange shows | green |
| terminal-client → Awaiting admission | Exchange done before the reply | `test/tui/client/awaiting_admission_test.dart` | Exchange done before the reply | green |
| terminal-client → Awaiting admission | Refused first submit with a queue | `test/tui/client/awaiting_admission_test.dart` | Refused first submit with a queue | green |
| terminal-client → Awaiting admission | Exchange ended before admission reply, request still admitted | `test/tui/client/awaiting_admission_test.dart` | Exchange ended before admission reply, request still admitted | green |
| terminal-client → Concealed command confirmed after the notice | Enters acquired before the notice | `test/tui/client/concealed_command_confirmed_after_the_notice_test.dart` | Enters acquired before the notice | green |
| terminal-client → Commands inside a collapsed paste | Pasted workspace command | `test/tui/client/commands_inside_a_collapsed_paste_test.dart` | Pasted workspace command | green |
| terminal-client → Commands inside a collapsed paste | Pasted client command | `test/tui/client/commands_inside_a_collapsed_paste_test.dart` | Pasted client command | green |
| terminal-client → Commands inside a collapsed paste | Pasted command with a queue | `test/tui/client/commands_inside_a_collapsed_paste_test.dart` | Pasted command with a queue | green |
| terminal-client → Commands inside a collapsed paste | Queue sent between the two presses | `test/tui/client/commands_inside_a_collapsed_paste_test.dart` | Queue sent between the two presses | green |
| terminal-client → Commands inside a collapsed paste | Resize between the presses | `test/tui/client/commands_inside_a_collapsed_paste_test.dart` | Resize between the presses | green |
| terminal-client → Commands inside a collapsed paste | Pasted client command with Alt+M during a turn | `test/tui/client/commands_inside_a_collapsed_paste_test.dart` | Pasted client command with Alt+M during a turn | green |
| terminal-client → Commands inside a collapsed paste | Pasted effort command with Alt+M during a turn | `test/tui/client/commands_inside_a_collapsed_paste_test.dart` | Pasted effort command with Alt+M during a turn | green |
| terminal-client → Commands inside a collapsed paste | Alt+M twice on a concealed command | `test/tui/client/commands_inside_a_collapsed_paste_test.dart` | Alt+M twice on a concealed command | green |
| terminal-client → Commands inside a collapsed paste | Typed slash before a chip | `test/tui/client/commands_inside_a_collapsed_paste_test.dart` | Typed slash before a chip | green |
| terminal-client → Commands inside a collapsed paste | Name split across a chip | `test/tui/client/commands_inside_a_collapsed_paste_test.dart` | Name split across a chip | green |
| terminal-client → Commands inside a collapsed paste | Split literal slashes | `test/tui/client/commands_inside_a_collapsed_paste_test.dart` | Split literal slashes | green |
| terminal-client → Commands inside a collapsed paste | Pasted literal slash text | `test/tui/client/commands_inside_a_collapsed_paste_test.dart` | Pasted literal slash text | green |
| terminal-client → Long command names in a paste | Long command name in a paste | `test/tui/client/long_command_names_in_a_paste_test.dart` | Long command name in a paste | green |
| terminal-client → Long command names in a paste | Double-width command name | `test/tui/client/long_command_names_in_a_paste_test.dart` | Double-width command name | green |
| terminal-client → Long command names in a paste | Command name with control markers | `test/tui/client/long_command_names_in_a_paste_test.dart` | Command name with control markers | green |
| terminal-client → Slash commands | Complete a command | `test/tui/client/slash_commands_test.dart` | Complete a command | green |
| terminal-client → Slash commands | Unknown client command | `test/tui/client/slash_commands_test.dart` | Unknown client command | green |
| terminal-client → Sense view | Latest admitted block | `test/tui/client/sense_view_test.dart` | Latest admitted block | green |
| terminal-client → Sense view | Cap changed before a resume | `test/tui/client/sense_view_test.dart` | Cap changed before a resume | green |
| terminal-client → Sense view | Block from before the cap was recorded | `test/tui/client/sense_view_test.dart` | Block from before the cap was recorded | green |
| terminal-client → Sense view | No block yet | `test/tui/client/sense_view_test.dart` | No block yet | green |
| terminal-client → Model and effort switching | Switch during a turn | `test/tui/client/model_and_effort_switching_test.dart` | Switch during a turn | green |
| terminal-client → Model picker during a turn | Model picker during a turn | `test/tui/client/model_picker_during_a_turn_test.dart` | Model picker during a turn | green |
| terminal-client → Model picker during a turn | Refused model | `test/tui/client/model_picker_during_a_turn_test.dart` | Refused model | green |
| terminal-client → Selection drawn before it is used | Enter right after a model change | `test/tui/client/selection_drawn_before_it_is_used_test.dart` | Enter right after a model change | green |
| terminal-client → Selection drawn before it is used | Idle Alt+M waits on a selection | `test/tui/client/selection_drawn_before_it_is_used_test.dart` | Idle Alt+M waits on a selection | green |
| terminal-client → Selection drawn before it is used | Idle Alt+M on a refused selection | `test/tui/client/selection_drawn_before_it_is_used_test.dart` | Idle Alt+M on a refused selection | green |
| terminal-client → Selection drawn before it is used | Edit after acceptance, before the frame, with Alt+M | `test/tui/client/selection_drawn_before_it_is_used_test.dart` | Edit after acceptance, before the frame, with Alt+M | green |
| terminal-client → Selection drawn before it is used | Paste while Enter waits | `test/tui/client/selection_drawn_before_it_is_used_test.dart` | Paste while Enter waits | green |
| terminal-client → Selection drawn before it is used | Clear while Enter waits on a refusal | `test/tui/client/selection_drawn_before_it_is_used_test.dart` | Clear while Enter waits on a refusal | green |
| terminal-client → Selection drawn before it is used | Change after the reply, before the frame | `test/tui/client/selection_drawn_before_it_is_used_test.dart` | Change after the reply, before the frame | green |
| terminal-client → Selection drawn before it is used | Effort change before the queue is sent | `test/tui/client/selection_drawn_before_it_is_used_test.dart` | Effort change before the queue is sent | green |
| terminal-client → Pending queue owns the next submit | Second pick before the frame | `test/tui/client/pending_queue_owns_the_next_submit_test.dart` | Second pick before the frame | green |
| terminal-client → Pending queue owns the next submit | Second pick before a refusal is drawn | `test/tui/client/pending_queue_owns_the_next_submit_test.dart` | Second pick before a refusal is drawn | green |
| terminal-client → Pending queue owns the next submit | Done with an empty queue during a selection | `test/tui/client/pending_queue_owns_the_next_submit_test.dart` | Done with an empty queue during a selection | green |
| terminal-client → Pending queue owns the next submit | Done with an empty queue, then acceptance | `test/tui/client/pending_queue_owns_the_next_submit_test.dart` | Done with an empty queue, then acceptance | green |
| terminal-client → Pending queue owns the next submit | Done with an empty queue, then refusal | `test/tui/client/pending_queue_owns_the_next_submit_test.dart` | Done with an empty queue, then refusal | green |
| terminal-client → Pending queue owns the next submit | Alt+M while a queue waits on a selection | `test/tui/client/pending_queue_owns_the_next_submit_test.dart` | Alt+M while a queue waits on a selection | green |
| terminal-client → Pending queue owns the next submit | Alt+M while a queue waits, then a refusal | `test/tui/client/pending_queue_owns_the_next_submit_test.dart` | Alt+M while a queue waits, then a refusal | green |
| terminal-client → Pending queue owns the next submit | Alt+M while a queue waits, payload too large | `test/tui/client/pending_queue_owns_the_next_submit_test.dart` | Alt+M while a queue waits, payload too large | green |
| terminal-client → Selection replies during shutdown | Selection refused after shutdown starts | `test/tui/client/selection_replies_during_shutdown_test.dart` | Selection refused after shutdown starts | green |
| terminal-client → Selection refused with a dispatch pending | Refusal after done | `test/tui/client/selection_refused_with_a_dispatch_pending_test.dart` | Refusal after done | green |
| terminal-client → Selection refused with a dispatch pending | Refusal then done in one batch | `test/tui/client/selection_refused_with_a_dispatch_pending_test.dart` | Refusal then done in one batch | green |
| terminal-client → Selection refused with a dispatch pending | Refusal, done and Alt+M before the frame | `test/tui/client/selection_refused_with_a_dispatch_pending_test.dart` | Refusal, done and Alt+M before the frame | green |
| terminal-client → Selection refused with a dispatch pending | Acceptance, done and Alt+M before the frame | `test/tui/client/selection_refused_with_a_dispatch_pending_test.dart` | Acceptance, done and Alt+M before the frame | green |
| terminal-client → Selection refused with a dispatch pending | Last item pulled back while dispatch waits | `test/tui/client/selection_refused_with_a_dispatch_pending_test.dart` | Last item pulled back while dispatch waits | green |
| terminal-client → Selection refused with a dispatch pending | Last item pulled back, then a refusal | `test/tui/client/selection_refused_with_a_dispatch_pending_test.dart` | Last item pulled back, then a refusal | green |
| terminal-client → Selection refused with a dispatch pending | Text after a pending queued command | `test/tui/client/selection_refused_with_a_dispatch_pending_test.dart` | Text after a pending queued command | green |
| terminal-client → Selection refused with a dispatch pending | Command draft after a pending queue | `test/tui/client/selection_refused_with_a_dispatch_pending_test.dart` | Command draft after a pending queue | green |
| terminal-client → Selection refused with a dispatch pending | One of two items pulled back | `test/tui/client/selection_refused_with_a_dispatch_pending_test.dart` | One of two items pulled back | green |
| terminal-client → Selection refused with a dispatch pending | Done then refusal in one batch | `test/tui/client/selection_refused_with_a_dispatch_pending_test.dart` | Done then refusal in one batch | green |
| terminal-client → Selection refused with a dispatch pending | Refusal before done | `test/tui/client/selection_refused_with_a_dispatch_pending_test.dart` | Refusal before done | green |
| terminal-client → Selection refused with a dispatch pending | Enter while a queue waits on a selection | `test/tui/client/selection_refused_with_a_dispatch_pending_test.dart` | Enter while a queue waits on a selection | green |
| terminal-client → Selection refused with a dispatch pending | Enter after acceptance, before the frame | `test/tui/client/selection_refused_with_a_dispatch_pending_test.dart` | Enter after acceptance, before the frame | green |
| terminal-client → Selection refused with a dispatch pending | Refusal with an appended draft | `test/tui/client/selection_refused_with_a_dispatch_pending_test.dart` | Refusal with an appended draft | green |
| terminal-client → Selection refused with a dispatch pending | Late interrupt with a selection outstanding | `test/tui/client/selection_refused_with_a_dispatch_pending_test.dart` | Late interrupt with a selection outstanding | green |
| terminal-client → Selection refused with a dispatch pending | Enter waiting on a refused selection | `test/tui/client/selection_refused_with_a_dispatch_pending_test.dart` | Enter waiting on a refused selection | green |
| terminal-client → Selection refused with a dispatch pending | Second pick while one is outstanding | `test/tui/client/selection_refused_with_a_dispatch_pending_test.dart` | Second pick while one is outstanding | green |
| terminal-client → Selection counter in the client | Old status after a switch | `test/tui/client/selection_counter_in_the_client_test.dart` | Old status after a switch | green |
| terminal-client → Selection counter in the client | Select reply before an old status | `test/tui/client/selection_counter_in_the_client_test.dart` | Select reply before an old status | green |
| terminal-client → Selection counter in the client | Older status of the same selection | `test/tui/client/selection_counter_in_the_client_test.dart` | Older status of the same selection | green |
| terminal-client → Status line | Unknown capacity | `test/tui/client/status_line_test.dart` | Unknown capacity | green |
| terminal-client → Status line | Usage unknown after compaction | `test/tui/client/status_line_test.dart` | Usage unknown after compaction | green |
| terminal-client → Status line | Estimated usage | `test/tui/client/status_line_test.dart` | Estimated usage | green |
| terminal-client → Status line | Narrow terminal | `test/tui/client/status_line_test.dart` | Narrow terminal | green |
| terminal-client → Context view | Unsupported policy | `test/tui/client/context_view_test.dart` | Unsupported policy | green |
| terminal-client → Usage footer | Footer from usage | `test/tui/client/usage_footer_test.dart` | Footer from usage | green |
| terminal-client → Usage footer | Usage missing | `test/tui/client/usage_footer_test.dart` | Usage missing | green |
| terminal-client → Exit restores the terminal | Exit with a prompt open | `test/tui/client/exit_restores_the_terminal_test.dart` | Exit with a prompt open | red |
| terminal-client → Exit restores the terminal | Engine exits soon after the grace-period kill | `test/tui/client/exit_restores_the_terminal_test.dart` | Engine exits soon after the grace-period kill | red |
| terminal-client → Exit restores the terminal | Engine input close remains pending | `test/tui/client/exit_restores_the_terminal_test.dart` | Engine input close remains pending | red |
| terminal-client → Exit restores the terminal | Terminated | `test/tui/client/exit_restores_the_terminal_test.dart` | Terminated | red |
| terminal-client → Exit restores the terminal | Crash in the client | `test/tui/client/exit_restores_the_terminal_test.dart` | Crash in the client | red |
| terminal-client → Exit restores the terminal | Client crash during a stalled frame on a shared terminal | `test/tui/client/exit_restores_the_terminal_test.dart` | Client crash during a stalled frame on a shared terminal | red |
| terminal-client → Windows console termination | Termination cut short after restoration | `test/tui/client/windows_console_termination_test.dart` | Termination cut short after restoration | red |
| terminal-client → Windows console termination | Termination with time to finish | `test/tui/client/windows_console_termination_test.dart` | Termination with time to finish | red |
| terminal-client → Windows console termination | Transcript write fails after the draft on termination | `test/tui/client/windows_console_termination_test.dart` | Transcript write fails after the draft on termination | red |
| terminal-client → Windows console termination | Console closes during an ordinary transcript write | `test/tui/client/windows_console_termination_test.dart` | Console closes during an ordinary transcript write | red |
| terminal-client → Windows console termination | Console closes during ordinary engine grace | `test/tui/client/windows_console_termination_test.dart` | Console closes during ordinary engine grace | red |
| terminal-client → Windows console termination | Windows handoff qualification | `test/tui/client/windows_console_termination_test.dart` | Windows handoff qualification | red |
| terminal-client → Windows console termination | Console closes during the post-kill wait | `test/tui/client/windows_console_termination_test.dart` | Console closes during the post-kill wait | red |
| terminal-client → Recovery after a failed terminal write | Incomplete CSI sequence | `test/tui/client/recovery_after_a_failed_terminal_write_test.dart` | Incomplete CSI sequence | red |
| terminal-client → Recovery after a failed terminal write | Failed batch with an unknown accepted prefix | `test/tui/client/recovery_after_a_failed_terminal_write_test.dart` | Failed batch with an unknown accepted prefix | red |
| terminal-client → Recovery after a failed terminal write | Recovery write fails | `test/tui/client/recovery_after_a_failed_terminal_write_test.dart` | Recovery write fails | red |
| terminal-client → Recovery follows the terminal phase | Partial alternate-screen exit recovered | `test/tui/client/recovery_follows_the_terminal_phase_test.dart` | Partial alternate-screen exit recovered | red |
| terminal-client → Recovery follows the terminal phase | Recovery fails during restoration | `test/tui/client/recovery_follows_the_terminal_phase_test.dart` | Recovery fails during restoration | red |
| terminal-client → Recovery follows the terminal phase | Draft write fails after restoration | `test/tui/client/recovery_follows_the_terminal_phase_test.dart` | Draft write fails after restoration | red |
| terminal-client → Exit printout after a failed write | Printout fails at the draft with an independent standard error | `test/tui/client/exit_printout_after_a_failed_write_test.dart` | Printout fails at the draft with an independent standard error | red |
| terminal-client → Exit printout after a failed write | Printout fails at the draft with a shared standard error | `test/tui/client/exit_printout_after_a_failed_write_test.dart` | Printout fails at the draft with a shared standard error | red |
| terminal-client → Exit printout after a failed write | Printout fails before the request-specific parts | `test/tui/client/exit_printout_after_a_failed_write_test.dart` | Printout fails before the request-specific parts | red |
| terminal-client → Exit printout after a failed write | Printout fails inside the second request-specific part | `test/tui/client/exit_printout_after_a_failed_write_test.dart` | Printout fails inside the second request-specific part | red |
| terminal-client → Bounded shutdown writes | Diagnostics pipe never drains | `test/tui/client/bounded_shutdown_writes_test.dart` | Diagnostics pipe never drains | red |
| terminal-client → Bounded shutdown writes | Fallback pipe stalls after the notice | `test/tui/client/bounded_shutdown_writes_test.dart` | Fallback pipe stalls after the notice | red |
| terminal-client → Bounded shutdown writes | Restoration write stalls | `test/tui/client/bounded_shutdown_writes_test.dart` | Restoration write stalls | red |
| terminal-client → Bounded shutdown writes | Draft write stalls | `test/tui/client/bounded_shutdown_writes_test.dart` | Draft write stalls | red |
| terminal-client → Bounded shutdown writes | Diagnostics stall, then standard output fails | `test/tui/client/bounded_shutdown_writes_test.dart` | Diagnostics stall, then standard output fails | red |
| terminal-client → Process exit skips abandoned outputs | Stalled standard error at process exit | `test/tui/client/process_exit_skips_abandoned_outputs_test.dart` | Stalled standard error at process exit | red |
| terminal-client → Process exit skips abandoned outputs | Stalled standard output at process exit | `test/tui/client/process_exit_skips_abandoned_outputs_test.dart` | Stalled standard output at process exit | red |
| terminal-client → Process exit skips abandoned outputs | Ordinary command keeps its final flush | `test/tui/client/process_exit_skips_abandoned_outputs_test.dart` | Ordinary command keeps its final flush | red |
| terminal-client → Shared terminal descriptors abandoned together | Diagnostics stall on a shared terminal | `test/tui/client/shared_terminal_descriptors_abandoned_together_test.dart` | Diagnostics stall on a shared terminal | red |
| terminal-client → Bounded handoff from rendering | Frame write stalls before SIGTERM | `test/tui/client/bounded_handoff_from_rendering_test.dart` | Frame write stalls before SIGTERM | red |
| terminal-client → Bounded handoff from rendering | Outstanding frame completes within the guard | `test/tui/client/bounded_handoff_from_rendering_test.dart` | Outstanding frame completes within the guard | red |
| terminal-client → Shutdown after terminal output is given up | Output given up with a shared standard error | `test/tui/client/shutdown_after_terminal_output_is_given_up_test.dart` | Output given up with a shared standard error | red |
| terminal-client → Shutdown after terminal output is given up | Output given up with an independent standard error | `test/tui/client/shutdown_after_terminal_output_is_given_up_test.dart` | Output given up with an independent standard error | red |
| terminal-client → Shutdown after terminal output is given up | Standard error opened through the controlling terminal | `test/tui/client/shutdown_after_terminal_output_is_given_up_test.dart` | Standard error opened through the controlling terminal | red |
| terminal-client → Shutdown after terminal output is given up | Write-only standard error to the same Windows console | `test/tui/client/shutdown_after_terminal_output_is_given_up_test.dart` | Write-only standard error to the same Windows console | red |
| terminal-client → Shutdown after terminal output is given up | Windows standard error redirected to a pipe | `test/tui/client/shutdown_after_terminal_output_is_given_up_test.dart` | Windows standard error redirected to a pipe | red |
| terminal-client → Shutdown after terminal output is given up | Terminal identification fails on standard error | `test/tui/client/shutdown_after_terminal_output_is_given_up_test.dart` | Terminal identification fails on standard error | red |
| terminal-client → Shutdown after terminal output is given up | Standard error identified as a pipe | `test/tui/client/shutdown_after_terminal_output_is_given_up_test.dart` | Standard error identified as a pipe | red |
| terminal-client → Shutdown steps and errors | Engine close fails | `test/tui/client/shutdown_steps_and_errors_test.dart` | Engine close fails | red |
| terminal-client → Shutdown steps and errors | Restore fails partway | `test/tui/client/shutdown_steps_and_errors_test.dart` | Restore fails partway | red |
| terminal-client → Shutdown steps and errors | Restore and recovery fail on a shared terminal | `test/tui/client/shutdown_steps_and_errors_test.dart` | Restore and recovery fail on a shared terminal | red |
| terminal-client → Shutdown steps and errors | Standard output closed while unsent text prints | `test/tui/client/shutdown_steps_and_errors_test.dart` | Standard output closed while unsent text prints | red |
| terminal-client → Diagnostics collected through shutdown | Diagnostics written during shutdown | `test/tui/client/diagnostics_collected_through_shutdown_test.dart` | Diagnostics written during shutdown | red |
| terminal-client → Diagnostics collected through shutdown | Diagnostic after standard output ends | `test/tui/client/diagnostics_collected_through_shutdown_test.dart` | Diagnostic after standard output ends | red |
| terminal-client → Diagnostics collected through shutdown | Engine output open after exit | `test/tui/client/diagnostics_collected_through_shutdown_test.dart` | Engine output open after exit | red |
| terminal-client → Diagnostics collected through shutdown | Engine survives the kill | `test/tui/client/diagnostics_collected_through_shutdown_test.dart` | Engine survives the kill | red |
| terminal-client → Diagnostics collected through shutdown | Diagnostics stream that never ends | `test/tui/client/diagnostics_collected_through_shutdown_test.dart` | Diagnostics stream that never ends | red |
| terminal-client → Engine diagnostics in the fullscreen client | Engine writes control sequences to stderr | `test/tui/client/engine_diagnostics_in_the_fullscreen_client_test.dart` | Engine writes control sequences to stderr | red |
| terminal-client → Input reader stops first | Reader blocked on handoff | `test/tui/client/input_reader_stops_first_test.dart` | Reader blocked on handoff | red |
| terminal-client → Exit printout | Normal exit | `test/tui/client/exit_printout_test.dart` | Normal exit | red |
| terminal-client → Exit printout | Long transcript | `test/tui/client/exit_printout_test.dart` | Long transcript | red |
| terminal-client → Shutdown stops new sends | Done while the reader stops | `test/tui/client/shutdown_stops_new_sends_test.dart` | Done while the reader stops | red |
| terminal-client → Shutdown stops new sends | Done while the engine closes | `test/tui/client/shutdown_stops_new_sends_test.dart` | Done while the engine closes | red |
| terminal-client → Shutdown stops new sends | Admission reply during shutdown | `test/tui/client/shutdown_stops_new_sends_test.dart` | Admission reply during shutdown | red |
| terminal-client → Shutdown stops new sends | Submit refused during shutdown | `test/tui/client/shutdown_stops_new_sends_test.dart` | Submit refused during shutdown | red |
| terminal-client → Shutdown stops new sends | Cancelled end during shutdown | `test/tui/client/shutdown_stops_new_sends_test.dart` | Cancelled end during shutdown | red |
| terminal-client → Admitted steers at exit | Quit before the steer is attached | `test/tui/client/admitted_steers_at_exit_test.dart` | Quit before the steer is attached | red |
| terminal-client → Admitted steers at exit | Engine dies before settling | `test/tui/client/admitted_steers_at_exit_test.dart` | Engine dies before settling | red |
| terminal-client → Admitted steers at exit | Engine dies after admission | `test/tui/client/admitted_steers_at_exit_test.dart` | Engine dies after admission | red |
| terminal-client → Exit after an incomplete resync | Engine dies during a backpressure resync | `test/tui/client/exit_after_an_incomplete_resync_test.dart` | Engine dies during a backpressure resync | red |
| terminal-client → Exit after an incomplete resync | Engine dies during a rewind resync | `test/tui/client/exit_after_an_incomplete_resync_test.dart` | Engine dies during a rewind resync | red |
| terminal-client → Model id in the status line | Long ids cut at 60 columns | `test/tui/client/model_id_in_the_status_line_test.dart` | Long ids cut at 60 columns | green |
| terminal-client → Model id in the status line | Ids that no cut separates | `test/tui/client/model_id_in_the_status_line_test.dart` | Ids that no cut separates | green |
| terminal-client → Typed answer kept at shutdown | Full budget and full answer at exit | `test/tui/client/typed_answer_kept_at_shutdown_test.dart` | Full budget and full answer at exit | red |
| terminal-client → Typed answer kept at shutdown | Question withdrawn during shutdown | `test/tui/client/typed_answer_kept_at_shutdown_test.dart` | Question withdrawn during shutdown | red |
| terminal-client → Typed answer kept at shutdown | Withdrawn during shutdown behind an earlier answer | `test/tui/client/typed_answer_kept_at_shutdown_test.dart` | Withdrawn during shutdown behind an earlier answer | red |
| terminal-client → Pending text printed once at exit | Long pending prompt past the cut | `test/tui/client/pending_text_printed_once_at_exit_test.dart` | Long pending prompt past the cut | red |
| terminal-client → Pending text printed once at exit | Long pending prompt during an incomplete resync | `test/tui/client/pending_text_printed_once_at_exit_test.dart` | Long pending prompt during an incomplete resync | red |
| terminal-client → Pending text printed once at exit | Steer delivered before its reply | `test/tui/client/pending_text_printed_once_at_exit_test.dart` | Steer delivered before its reply | red |
| terminal-client → Pending text printed once at exit | Steer delivered before its reply during an incomplete resync | `test/tui/client/pending_text_printed_once_at_exit_test.dart` | Steer delivered before its reply during an incomplete resync | red |
| terminal-client → Expanded commands printed as sent | Expanded command before its reply | `test/tui/client/expanded_commands_printed_as_sent_test.dart` | Expanded command before its reply | red |
| terminal-client → Expanded commands printed as sent | Literal double slash during an incomplete resync | `test/tui/client/expanded_commands_printed_as_sent_test.dart` | Literal double slash during an incomplete resync | red |
| terminal-client → Expanded commands printed as sent | Expansion equal to the sent text | `test/tui/client/expanded_commands_printed_as_sent_test.dart` | Expansion equal to the sent text | red |
| terminal-client → Expanded commands printed as sent | Windows path in a pending command | `test/tui/client/expanded_commands_printed_as_sent_test.dart` | Windows path in a pending command | red |
| terminal-client → Expanded commands printed as sent | Control character in a pending command | `test/tui/client/expanded_commands_printed_as_sent_test.dart` | Control character in a pending command | red |
| terminal-client → Text not delivered at exit | Engine dies while an answer is typed | `test/tui/client/text_not_delivered_at_exit_test.dart` | Engine dies while an answer is typed | red |
| terminal-client → Text not delivered at exit | Engine dies after admitting a submit | `test/tui/client/text_not_delivered_at_exit_test.dart` | Engine dies after admitting a submit | red |
| terminal-client → Text not delivered at exit | Engine dies with text not delivered | `test/tui/client/text_not_delivered_at_exit_test.dart` | Engine dies with text not delivered | red |
| terminal-client → Text not delivered at exit | Exchange shown before the admission reply | `test/tui/client/text_not_delivered_at_exit_test.dart` | Exchange shown before the admission reply | red |
| terminal-client → Text not delivered at exit | Same order during an incomplete resync | `test/tui/client/text_not_delivered_at_exit_test.dart` | Same order during an incomplete resync | red |
| terminal-input → Linux pasted control characters | Pasted interrupt character | `evidence/g1-gnome-terminal.json` (probe `keys` check, task 2.34; run in 3.3) | Pasted interrupt character | red |
| terminal-input → Linux pasted control characters | Ctrl+C outside a paste | `evidence/g1-gnome-terminal.json` (probe `keys` check, task 2.34; run in 3.3) | Ctrl+C outside a paste | red |
| terminal-input → Linux pasted control characters | Pasted flow-control characters | `evidence/g1-gnome-terminal.json` (probe `keys` check, task 2.34; run in 3.3) | Pasted flow-control characters | red |
| terminal-input → Linux pasted control characters | Pasted stop character without a restart character | `evidence/g1-gnome-terminal.json` (probe `keys` check, task 2.34; run in 3.3) | Pasted stop character without a restart character | red |
| terminal-input → Linux pasted control characters | Terminal settings restored | `test/tui/input/linux_pasted_control_characters_test.dart` | Terminal settings restored | green |
| terminal-input → Key events carry modifiers | Shift+Enter in win32-input-mode | `test/tui/input/key_events_carry_modifiers_test.dart` | Shift+Enter in win32-input-mode | green |
| terminal-input → Key events carry modifiers | Shift+Enter in the kitty keyboard protocol | `test/tui/input/key_events_carry_modifiers_test.dart` | Shift+Enter in the kitty keyboard protocol | green |
| terminal-input → Key events carry modifiers | Unknown escape sequence | `test/tui/input/key_events_carry_modifiers_test.dart` | Unknown escape sequence | green |
| terminal-input → Key events carry modifiers | Sequence split across reads | `test/tui/input/key_events_carry_modifiers_test.dart` | Sequence split across reads | green |
| terminal-input → Oversized escape sequence recovery | Oversized unknown CSI | `test/tui/input/oversized_escape_sequence_recovery_test.dart` | Oversized unknown CSI | green |
| terminal-input → Oversized escape sequence recovery | Paste after an unterminated oversized CSI | `test/tui/input/oversized_escape_sequence_recovery_test.dart` | Paste after an unterminated oversized CSI | green |
| terminal-input → Oversized escape sequence recovery | Paste after an incomplete SS3 prefix | `test/tui/input/oversized_escape_sequence_recovery_test.dart` | Paste after an incomplete SS3 prefix | green |
| terminal-input → Oversized escape sequence recovery | Sustained oversized CSI | `test/tui/input/oversized_escape_sequence_recovery_test.dart` | Sustained oversized CSI | green |
| terminal-input → Reader times a trailing Esc | Reader timeout token | `test/tui/input/reader_times_a_trailing_esc_test.dart` | Reader timeout token | green |
| terminal-input → Reader times a trailing Esc | Handoff full while a paste starts | `test/tui/input/reader_times_a_trailing_esc_test.dart` | Handoff full while a paste starts | green |
| terminal-input → Resize ahead of a held Esc | Resize between a held Esc and its paste marker | `test/tui/input/resize_ahead_of_a_held_esc_test.dart` | Resize between a held Esc and its paste marker | green |
| terminal-input → Resize ahead of a held Esc | Resize between a held Esc and its timeout | `test/tui/input/resize_ahead_of_a_held_esc_test.dart` | Resize between a held Esc and its timeout | green |
| terminal-input → Resize ahead of a held Esc | Resizes while an Esc is held and credit is exhausted | `test/tui/input/resize_ahead_of_a_held_esc_test.dart` | Resizes while an Esc is held and credit is exhausted | green |
| terminal-input → Windows resize records keep their order | Consecutive resize records before a held Esc's continuation | `test/tui/input/windows_resize_records_keep_their_order_test.dart` | Consecutive resize records before a held Esc's continuation | green |
| terminal-input → Windows resize records keep their order | Resize records on both sides of a multi-batch paste | `test/tui/input/windows_resize_records_keep_their_order_test.dart` | Resize records on both sides of a multi-batch paste | green |
| terminal-input → Windows resize run closes on an empty queue | Windows resize without keyboard input | `test/tui/input/windows_resize_run_closes_on_an_empty_queue_test.dart` | Windows resize without keyboard input | green |
| terminal-input → Windows resize run closes on an empty queue | Windows trailing resize run across populated reads | `test/tui/input/windows_resize_run_closes_on_an_empty_queue_test.dart` | Windows trailing resize run across populated reads | green |
| terminal-input → Windows resize run closes on an empty queue | Windows resize with a held Esc and no continuation | `test/tui/input/windows_resize_run_closes_on_an_empty_queue_test.dart` | Windows resize with a held Esc and no continuation | green |
| terminal-input → Acquisition time per segment | Held ESC sent with its continuation | `test/tui/input/acquisition_time_per_segment_test.dart` | Held ESC sent with its continuation | green |
| terminal-input → Acquisition time per segment | Timeout carries the ESC's time | `test/tui/input/acquisition_time_per_segment_test.dart` | Timeout carries the ESC's time | green |
| terminal-input → Acquisition time per segment | Read after a credit stall | `test/tui/input/acquisition_time_per_segment_test.dart` | Read after a credit stall | green |
| terminal-input → Acquisition time per segment | Windows backlog over three reads | `test/tui/input/acquisition_time_per_segment_test.dart` | Windows backlog over three reads | green |
| terminal-input → Acquisition time per segment | POSIX backlog over two reads | `test/tui/input/acquisition_time_per_segment_test.dart` | POSIX backlog over two reads | green |
| terminal-input → Acquisition time per segment | Key spanning the end of the backlog | `test/tui/input/acquisition_time_per_segment_test.dart` | Key spanning the end of the backlog | green |
| terminal-input → Opening marker after the Esc timeout | Late marker with a Return in the paste | `test/tui/input/opening_marker_after_the_esc_timeout_test.dart` | Late marker with a Return in the paste | green |
| terminal-input → Lone Esc | Lone Esc | `test/tui/input/lone_esc_test.dart` | Lone Esc | green |
| terminal-input → Lone Esc | Paste split immediately after CSI introducer | `test/tui/input/lone_esc_test.dart` | Paste split immediately after CSI introducer | green |
| terminal-input → Lone Esc | Modified key split immediately after CSI introducer | `test/tui/input/lone_esc_test.dart` | Modified key split immediately after CSI introducer | green |
| terminal-input → Lone Esc | Alt+M across reads | `test/tui/input/lone_esc_test.dart` | Alt+M across reads | green |
| terminal-input → Lone Esc | Client stalled while a paste starts | `test/tui/input/lone_esc_test.dart` | Client stalled while a paste starts | green |
| terminal-input → Lone Esc | Marker delivered late by the terminal | `test/tui/input/lone_esc_test.dart` | Marker delivered late by the terminal | green |
| terminal-input → Esc timeout inside a paste | End marker delayed after its ESC | `test/tui/input/esc_timeout_inside_a_paste_test.dart` | End marker delayed after its ESC | green |
| terminal-input → Esc timeout inside a paste | ESC inside pasted text | `test/tui/input/esc_timeout_inside_a_paste_test.dart` | ESC inside pasted text | green |
| terminal-input → Esc timeout inside a paste | Recovery after an oversized paste | `test/tui/input/esc_timeout_inside_a_paste_test.dart` | Recovery after an oversized paste | green |
| terminal-input → Esc timeout inside a paste | Literal ESC immediately before the closing marker | `test/tui/input/esc_timeout_inside_a_paste_test.dart` | Literal ESC immediately before the closing marker | green |
| terminal-input → Esc timeout inside a paste | Overlapping closing marker during discard | `test/tui/input/esc_timeout_inside_a_paste_test.dart` | Overlapping closing marker during discard | green |
| terminal-input → Paste arrives as one event | Bracketed multi-line paste | `test/tui/input/paste_arrives_as_one_event_test.dart` | Bracketed multi-line paste | green |
| terminal-input → Paste arrives as one event | Paste end marker split across reads | `test/tui/input/paste_arrives_as_one_event_test.dart` | Paste end marker split across reads | green |
| terminal-input → Paste arrives as one event | Paste spread over many reads | `test/tui/input/paste_arrives_as_one_event_test.dart` | Paste spread over many reads | green |
| terminal-input → Paste arrives as one event | Same input, any read boundaries | `test/tui/input/paste_arrives_as_one_event_test.dart` | Same input, any read boundaries | green |
| terminal-input → Paste arrives as one event | No clipboard write on paste | `test/tui/input/paste_arrives_as_one_event_test.dart` | No clipboard write on paste | green |
| terminal-input → Paste without markers | Terminal without paste markers | `test/tui/input/paste_without_markers_test.dart` | Terminal without paste markers | green |
| terminal-input → Resize during a paste | Resizes during an oversized paste | `test/tui/input/resize_during_a_paste_test.dart` | Resizes during an oversized paste | green |
| terminal-input → Resize during a paste | Resize while the decoder is stalled | `test/tui/input/resize_during_a_paste_test.dart` | Resize while the decoder is stalled | green |
| terminal-input → Resize during a paste | Resize while the decoder is stalled during a discard | `test/tui/input/resize_during_a_paste_test.dart` | Resize while the decoder is stalled during a discard | green |
| terminal-input → Resize during a paste | Linux resize without keyboard input | `evidence/g1-gnome-terminal.json` (probe `keys` check, task 2.34; run in 3.3) | Linux resize without keyboard input | red |
| terminal-input → Paste size bound | Oversized paste | `test/tui/input/paste_size_bound_test.dart` | Oversized paste | green |
| terminal-input → Paste size bound | Paste at the bound | `test/tui/input/paste_size_bound_test.dart` | Paste at the bound | green |
| terminal-input → Draft size bound | Paste past the draft bound | `test/tui/input/draft_size_bound_test.dart` | Paste past the draft bound | green |
| terminal-input → Draft size bound | Steer over the line limit | `test/tui/input/draft_size_bound_test.dart` | Steer over the line limit | green |
| terminal-input → Oversized automatic dispatch | Deferred queue too large | `test/tui/input/oversized_automatic_dispatch_test.dart` | Deferred queue too large | green |
| terminal-input → Composer submit and newline keys | Multi-line typed draft | `test/tui/input/composer_submit_and_newline_keys_test.dart` | Multi-line typed draft | green |
| terminal-input → Composer submit and newline keys | Ctrl+J where Shift+Enter is not reported | `test/tui/input/composer_submit_and_newline_keys_test.dart` | Ctrl+J where Shift+Enter is not reported | green |
| terminal-input → Composer submit and newline keys | Newline hint on an unidentified terminal | `test/tui/input/composer_submit_and_newline_keys_test.dart` | Newline hint on an unidentified terminal | green |
| terminal-input → Composer submit and newline keys | Newline hint from the qualification table | `test/tui/input/composer_submit_and_newline_keys_test.dart` | Newline hint from the qualification table | green |
| terminal-input → Composer submit and newline keys | Paste never submits | `test/tui/input/composer_submit_and_newline_keys_test.dart` | Paste never submits | green |
| terminal-input → Composer submit and newline keys | Empty draft | `test/tui/input/composer_submit_and_newline_keys_test.dart` | Empty draft | green |
| terminal-input → Large paste chip | Chip expands at submit | `test/tui/input/large_paste_chip_test.dart` | Chip expands at submit | green |
| terminal-input → Large paste chip | Submit over the line limit | `test/tui/input/large_paste_chip_test.dart` | Submit over the line limit | green |
| terminal-input → Large paste chip | Oversized chip expanded and cut | `test/tui/input/large_paste_chip_test.dart` | Oversized chip expanded and cut | green |
| terminal-input → Large paste chip | Deleting a chip | `test/tui/input/large_paste_chip_test.dart` | Deleting a chip | green |
| terminal-input → Recalled commands shadowed by client commands | Recalled workspace quit | `test/tui/input/recalled_commands_shadowed_by_client_commands_test.dart` | Recalled workspace quit | green |
| terminal-input → Recalled commands shadowed by client commands | Cleared and restored workspace quit | `test/tui/input/recalled_commands_shadowed_by_client_commands_test.dart` | Cleared and restored workspace quit | green |
| terminal-input → Recalled commands shadowed by client commands | Help in a fresh session | `test/tui/input/recalled_commands_shadowed_by_client_commands_test.dart` | Help in a fresh session | green |
| terminal-input → Recalled commands shadowed by client commands | Recalled workspace effort | `test/tui/input/recalled_commands_shadowed_by_client_commands_test.dart` | Recalled workspace effort | green |
| terminal-input → Draft editing and history | Recall history | `test/tui/input/draft_editing_and_history_test.dart` | Recall history | green |
| terminal-input → Draft editing and history | Same text submitted twice | `test/tui/input/draft_editing_and_history_test.dart` | Same text submitted twice | green |
| terminal-input → Draft editing and history | Prompt removed by a rewind | `test/tui/input/draft_editing_and_history_test.dart` | Prompt removed by a rewind | green |
| terminal-input → Draft editing and history | Text returned between clear and restore | `test/tui/input/draft_editing_and_history_test.dart` | Text returned between clear and restore | green |
| terminal-input → Draft editing and history | Restore a cleared draft | `test/tui/input/draft_editing_and_history_test.dart` | Restore a cleared draft | green |
| terminal-input → Draft editing and history | History from a resumed session | `test/tui/input/draft_editing_and_history_test.dart` | History from a resumed session | green |
| terminal-input → History traversal | Edited recall ends traversal | `test/tui/input/history_traversal_test.dart` | Edited recall ends traversal | green |
| terminal-input → Recall from the current projection | Exchange before its admission reply | `test/tui/input/recall_from_the_current_projection_test.dart` | Exchange before its admission reply | green |
| terminal-input → Pending submits recalled as sent | Pending escaped slash | `test/tui/input/pending_submits_recalled_as_sent_test.dart` | Pending escaped slash | green |
| terminal-input → Pending submits recalled as sent | Pending workspace command | `test/tui/input/pending_submits_recalled_as_sent_test.dart` | Pending workspace command | green |
| terminal-input → Recall within the editing budget | Pending submit too large to recall | `test/tui/input/recall_within_the_editing_budget_test.dart` | Pending submit too large to recall | green |
| terminal-input → Recall within the editing budget | Clearing twice | `test/tui/input/recall_within_the_editing_budget_test.dart` | Clearing twice | green |
| terminal-input → Recall within the editing budget | Typing after clearing a full draft | `test/tui/input/recall_within_the_editing_budget_test.dart` | Typing after clearing a full draft | green |
| terminal-input → Recall within the editing budget | Recalling a literal slash prompt | `test/tui/input/recall_within_the_editing_budget_test.dart` | Recalling a literal slash prompt | green |
| terminal-input → Recall within the editing budget | Recalling a workspace command | `test/tui/input/recall_within_the_editing_budget_test.dart` | Recalling a workspace command | green |
| terminal-input → Recall within the editing budget | Recalled arguments with leading indentation | `test/tui/input/recall_within_the_editing_budget_test.dart` | Recalled arguments with leading indentation | green |
| terminal-input → Recall within the editing budget | Recalled arguments with a blank first line | `test/tui/input/recall_within_the_editing_budget_test.dart` | Recalled arguments with a blank first line | green |
| terminal-input → Recall within the editing budget | Recalled arguments ending in a newline | `test/tui/input/recall_within_the_editing_budget_test.dart` | Recalled arguments ending in a newline | green |
| terminal-input → Recall within the editing budget | Recalled arguments with trailing spaces | `test/tui/input/recall_within_the_editing_budget_test.dart` | Recalled arguments with trailing spaces | green |
| terminal-input → Recall within the editing budget | Recall over the budget | `test/tui/input/recall_within_the_editing_budget_test.dart` | Recall over the budget | green |
| tool-permissions → Allow for this session | Target moved while the prompt was open | `test/permissions/allow_for_this_session_test.dart` | Target moved while the prompt was open | green |
| tool-permissions → Allow for this session | PowerShell offers no bash session grant | `test/permissions/allow_for_this_session_test.dart` | PowerShell offers no bash session grant | green |
| tool-permissions → Allow for this session | File grant on Windows | `test/permissions/allow_for_this_session_test.dart` | File grant on Windows | green |
| tool-permissions → Allow for this session | Program inside the workspace | `test/permissions/allow_for_this_session_test.dart` | Program inside the workspace | green |
| tool-permissions → Allow for this session | Program containing a path separator | `test/permissions/allow_for_this_session_test.dart` | Program containing a path separator | green |
| tool-permissions → Grant lifetime | Resume asks again | `test/permissions/grant_lifetime_test.dart` | Resume asks again | green |
| tool-permissions → Grant lifetime | Rewind clears grants | `test/permissions/grant_lifetime_test.dart` | Rewind clears grants | green |
| tool-permissions → Grant records | Grant not yet committed | `test/permissions/grant_records_test.dart` | Grant not yet committed | green |
| tool-permissions → Covered call records | Grant reused | `test/permissions/covered_call_records_test.dart` | Grant reused | green |
| tool-permissions → Covered call records | Covered bash record | `test/permissions/covered_call_records_test.dart` | Covered bash record | green |
| tool-permissions → Session grant scope | Prefix covers arguments | `test/permissions/session_grant_scope_test.dart` | Prefix covers arguments | green |
| tool-permissions → Session grant scope | Another directory in the workspace | `test/permissions/session_grant_scope_test.dart` | Another directory in the workspace | green |
| tool-permissions → Session grant scope | Chained command not covered | `test/permissions/session_grant_scope_test.dart` | Chained command not covered | green |
| tool-permissions → Session grant scope | Pipe not covered | `test/permissions/session_grant_scope_test.dart` | Pipe not covered | green |
| tool-permissions → Session grant scope | Redirection not covered | `test/permissions/session_grant_scope_test.dart` | Redirection not covered | green |
| tool-permissions → Session grant scope | Substitution not covered | `test/permissions/session_grant_scope_test.dart` | Substitution not covered | green |
| tool-permissions → Session grant scope | Program resolves elsewhere | `test/permissions/session_grant_scope_test.dart` | Program resolves elsewhere | green |
| tool-permissions → Session grant scope | Other file not covered | `test/permissions/session_grant_scope_test.dart` | Other file not covered | green |
| tool-permissions → Granting call bound to what was shown | Program changes while the prompt is open | `test/permissions/granting_call_bound_to_what_was_shown_test.dart` | Program changes while the prompt is open | green |
| tool-permissions → Granting call bound to what was shown | Directory changes while the prompt is open | `test/permissions/granting_call_bound_to_what_was_shown_test.dart` | Directory changes while the prompt is open | green |
| tool-permissions → Granting call bound to what was shown | Malformed grant answer | `test/permissions/granting_call_bound_to_what_was_shown_test.dart` | Malformed grant answer | green |
| tool-permissions → Granting edit keeps the file binding | Undisplayed line changed after a granting edit's approval | `test/permissions/granting_edit_keeps_the_file_binding_test.dart` | Undisplayed line changed after a granting edit's approval | green |
| tool-permissions → Granting call runs directly | Granting call runs directly | `test/permissions/granting_call_runs_directly_test.dart` | Granting call runs directly | green |
| tool-permissions → Granting call runs directly | Table full | `test/permissions/granting_call_runs_directly_test.dart` | Table full | green |
| tool-permissions → Covered bash runs directly | Granted and covered rg calls | `test/permissions/covered_bash_runs_directly_test.dart` | Granted and covered rg calls | green |
| tool-permissions → Covered bash runs directly | Prefix covers arguments, run directly | `test/permissions/covered_bash_runs_directly_test.dart` | Prefix covers arguments, run directly | green |
| tool-permissions → Program checked at launch | Program changes after approval | `test/permissions/program_checked_at_launch_test.dart` | Program changes after approval | green |
| tool-permissions → Program checked at launch | Earlier candidate with the same canonical program | `test/permissions/program_checked_at_launch_test.dart` | Earlier candidate with the same canonical program | green |
| tool-permissions → Program checked at launch | Link retargeted after approval | `test/permissions/program_checked_at_launch_test.dart` | Link retargeted after approval | green |
| tool-permissions → Program checked at launch | Directory replaced after approval | `test/permissions/program_checked_at_launch_test.dart` | Directory replaced after approval | green |
| tool-permissions → Proposed grant prefix | Subcommand proposal | `test/permissions/proposed_grant_prefix_test.dart` | Subcommand proposal | green |
| tool-permissions → Proposed grant prefix | Two subcommand words | `test/permissions/proposed_grant_prefix_test.dart` | Two subcommand words | green |
| tool-permissions → Proposed grant prefix | Quoted subcommand | `test/permissions/proposed_grant_prefix_test.dart` | Quoted subcommand | green |
| tool-permissions → Proposed grant prefix | Partly quoted word | `test/permissions/proposed_grant_prefix_test.dart` | Partly quoted word | green |
| tool-permissions → Grant proposals keep the shell proof | Unquoted backslash | `test/permissions/grant_proposals_keep_the_shell_proof_test.dart` | Unquoted backslash | green |
| tool-permissions → Grant proposals keep the shell proof | Options only | `test/permissions/grant_proposals_keep_the_shell_proof_test.dart` | Options only | green |
| tool-permissions → Prefix length and exact grants | Bare operand | `test/permissions/prefix_length_and_exact_grants_test.dart` | Bare operand | green |
| tool-permissions → Prefix length and exact grants | Exact grant | `test/permissions/prefix_length_and_exact_grants_test.dart` | Exact grant | green |
| tool-permissions → Prefix length and exact grants | Exact and prefix grants of the same words | `test/permissions/prefix_length_and_exact_grants_test.dart` | Exact and prefix grants of the same words | green |
| tool-permissions → Grant table bound | Table fills while prompts are open | `test/permissions/grant_table_bound_test.dart` | Table fills while prompts are open | green |
| tool-permissions → Grant reservation owner | Cancelled while the gate decides | `test/permissions/grant_reservation_owner_test.dart` | Cancelled while the gate decides | green |
| tool-permissions → Grant reservation owner | Cancelled before the running record | `test/permissions/grant_reservation_owner_test.dart` | Cancelled before the running record | green |
| tool-permissions → Grant generation | Reservation older than a rewind | `test/permissions/grant_generation_test.dart` | Reservation older than a rewind | green |
| tool-permissions → Grant generation | Covered call older than a rewind | `test/permissions/grant_generation_test.dart` | Covered call older than a rewind | green |
| tool-permissions → Grant generation | Rewind after the grant was recorded | `test/permissions/grant_generation_test.dart` | Rewind after the grant was recorded | green |
| tool-permissions → Full grant table | Full table and an ineligible prompt | `test/permissions/full_grant_table_test.dart` | Full table and an ineligible prompt | green |
| tool-permissions → Full grant table | Table filled while the prompt was open | `test/permissions/full_grant_table_test.dart` | Table filled while the prompt was open | green |
| tool-permissions → Grant reservations | Append fails | `test/permissions/grant_reservations_test.dart` | Append fails | green |
| tool-permissions → Grant reservations | Cancel before the queue head | `test/permissions/grant_reservations_test.dart` | Cancel before the queue head | green |
| tool-permissions → Grant reservations | Cancel during a held flush | `test/permissions/grant_reservations_test.dart` | Cancel during a held flush | green |
| tool-permissions → Grant reservations | Granting record survives a failed flush | `test/permissions/grant_reservations_test.dart` | Granting record survives a failed flush | green |
| tool-permissions → Grants never bypass refusals | Yolo and a grant | `test/permissions/grants_never_bypass_refusals_test.dart` | Yolo and a grant | green |
| tool-permissions → Grants never bypass refusals | Yolo with a matching user rule | `test/permissions/grants_never_bypass_refusals_test.dart` | Yolo with a matching user rule | green |
| tool-permissions → Grants never bypass refusals | Credential file | `test/permissions/grants_never_bypass_refusals_test.dart` | Credential file | green |
| tool-permissions → Grants never bypass refusals | Hook denies a covered call | `test/permissions/grants_never_bypass_refusals_test.dart` | Hook denies a covered call | green |
| tool-permissions → Relayed child prompts stay two-way | Relayed prompt | `test/permissions/relayed_child_prompts_stay_two_way_test.dart` | Relayed prompt | green |
| turn-steering → Steer admission | Same id, other submit | `test/loop/steering/steer_admission_test.dart` | Same id, other submit | green |
| turn-steering → Steer admission | Delayed steer after the key was reused | `test/loop/steering/steer_admission_test.dart` | Delayed steer after the key was reused | green |
| turn-steering → Steer admission | Idle engine | `test/loop/steering/steer_admission_test.dart` | Idle engine | green |
| turn-steering → Steer admission | Stale exchange | `test/loop/steering/steer_admission_test.dart` | Stale exchange | green |
| turn-steering → Steer admission | Too many queued steers | `test/loop/steering/steer_admission_test.dart` | Too many queued steers | green |
| turn-steering → Known steer ids answered first | Duplicate steer | `test/loop/steering/known_steer_ids_answered_first_test.dart` | Duplicate steer | green |
| turn-steering → Known steer ids answered first | Duplicate after the exchange ended | `test/loop/steering/known_steer_ids_answered_first_test.dart` | Duplicate after the exchange ended | green |
| turn-steering → Known steer ids answered first | Duplicate while the queue is full | `test/loop/steering/known_steer_ids_answered_first_test.dart` | Duplicate while the queue is full | green |
| turn-steering → Known steer ids answered first | Collision while idle | `test/loop/steering/known_steer_ids_answered_first_test.dart` | Collision while idle | green |
| turn-steering → Steer request record | Admitted steer | `test/loop/steering/steer_request_record_test.dart` | Admitted steer | green |
| turn-steering → Steer request record | Order continues after attachment | `test/loop/steering/steer_request_record_test.dart` | Order continues after attachment | green |
| turn-steering → Steer reservation outcomes | Collision on a reserved steer | `test/loop/steering/steer_reservation_outcomes_test.dart` | Collision on a reserved steer | green |
| turn-steering → Steer reservation outcomes | Duplicate of a delivered steer | `test/loop/steering/steer_reservation_outcomes_test.dart` | Duplicate of a delivered steer | green |
| turn-steering → Steer reservation outcomes | Identical duplicate on a reserved steer | `test/loop/steering/steer_reservation_outcomes_test.dart` | Identical duplicate on a reserved steer | green |
| turn-steering → Steer admission write failure | Admission write fails while the next step is created | `test/loop/steering/steer_admission_write_failure_test.dart` | Admission write fails while the next step is created | green |
| turn-steering → Steer admission write failure | Admission flush fails after the line reached the disk | `test/loop/steering/steer_admission_write_failure_test.dart` | Admission flush fails after the line reached the disk | green |
| turn-steering → Steer admission write failure | Admission write fails before the line reached the disk | `test/loop/steering/steer_admission_write_failure_test.dart` | Admission write fails before the line reached the disk | green |
| turn-steering → Steer attachment to a step | Delivery after tool calls | `test/loop/steering/steer_attachment_to_a_step_test.dart` | Delivery after tool calls | green |
| turn-steering → Steer attachment to a step | Two steers | `test/loop/steering/steer_attachment_to_a_step_test.dart` | Two steers | green |
| turn-steering → Steer attachment to a step | Steer arriving during the step | `test/loop/steering/steer_attachment_to_a_step_test.dart` | Steer arriving during the step | green |
| turn-steering → Steers never cancel running work | Steer during a tool call | `test/loop/steering/steers_never_cancel_running_work_test.dart` | Steer during a tool call | green |
| turn-steering → Steers in requests | Request for the steered step | `test/loop/steering/steers_in_requests_test.dart` | Request for the steered step | green |
| turn-steering → Steers in requests | Rebuilt after completion | `test/loop/steering/steers_in_requests_test.dart` | Rebuilt after completion | green |
| turn-steering → Steers in rebuilt history | Steered step failed | `test/loop/steering/steers_in_rebuilt_history_test.dart` | Steered step failed | green |
| turn-steering → Steers in rebuilt history | Compaction boundary after the steer | `test/loop/steering/steers_in_rebuilt_history_test.dart` | Compaction boundary after the steer | green |
| turn-steering → Steers in rebuilt history | Steer on the boundary step | `test/loop/steering/steers_in_rebuilt_history_test.dart` | Steer on the boundary step | green |
| turn-steering → Steers of an exchange that lost ownership | Exchange removed before the steered step | `test/loop/steering/steers_of_an_exchange_that_lost_ownership_test.dart` | Exchange removed before the steered step | green |
| turn-steering → Steer settlement behind the step record | Interrupt while the attachment waits | `test/loop/steering/steer_settlement_behind_the_step_record_test.dart` | Interrupt while the attachment waits | green |
| turn-steering → Steer settlement behind the step record | Interrupt during the held flush | `test/loop/steering/steer_settlement_behind_the_step_record_test.dart` | Interrupt during the held flush | green |
| turn-steering → Steer settlement behind the step record | Interrupt during a calibration attachment | `test/loop/steering/steer_settlement_behind_the_step_record_test.dart` | Interrupt during a calibration attachment | green |
| turn-steering → Steer settlement behind the step record | Write gate saturated | `test/loop/steering/steer_settlement_behind_the_step_record_test.dart` | Write gate saturated | green |
| turn-steering → Steer settlement behind the step record | Failure after the step record | `test/loop/steering/steer_settlement_behind_the_step_record_test.dart` | Failure after the step record | green |
| turn-steering → Steer settlement behind the step record | Reopen after each record | `test/loop/steering/steer_settlement_behind_the_step_record_test.dart` | Reopen after each record | green |
| turn-steering → Calibration attachment is durable in its step record | Reopen after a calibration attachment before steer completion | `test/loop/steering/calibration_attachment_is_durable_in_its_step_record_test.dart` | Reopen after a calibration attachment before steer completion | green |
| turn-steering → Submit outcome after a stale attachment | Stale attachment, then a resync | `test/loop/steering/submit_outcome_after_a_stale_attachment_test.dart` | Stale attachment, then a resync | green |
| turn-steering → Rewind only while idle | Rewind queued ahead of a submit's admission | `test/loop/steering/rewind_only_while_idle_test.dart` | Rewind queued ahead of a submit's admission | green |
| turn-steering → Rewind only while idle | Rewind queued behind a submit's admission | `test/loop/steering/rewind_only_while_idle_test.dart` | Rewind queued behind a submit's admission | green |
| turn-steering → Rewind only while idle | Rewind through a generic append | `test/loop/steering/rewind_only_while_idle_test.dart` | Rewind through a generic append | green |
| turn-steering → Rewind only while idle | Rewind during a turn | `test/loop/steering/rewind_only_while_idle_test.dart` | Rewind during a turn | green |
| turn-steering → Rewind only while idle | Rewind queued behind a steered step | `test/loop/steering/rewind_only_while_idle_test.dart` | Rewind queued behind a steered step | green |
| turn-steering → A rewind leaves nothing running | Rewind between two steps of an exchange | `test/loop/steering/a_rewind_leaves_nothing_running_test.dart` | Rewind between two steps of an exchange | green |
| turn-steering → A rewind leaves nothing running | Rewind restores a step cut by compaction | `test/loop/steering/a_rewind_leaves_nothing_running_test.dart` | Rewind restores a step cut by compaction | green |
| turn-steering → A rewind leaves nothing running | Restored running step | `test/loop/steering/a_rewind_leaves_nothing_running_test.dart` | Restored running step | green |
| turn-steering → A rewind leaves nothing running | Second rewind and a submit afterwards | `test/loop/steering/a_rewind_leaves_nothing_running_test.dart` | Second rewind and a submit afterwards | green |
| turn-steering → A rewind leaves nothing running | Failure after the rewind record | `test/loop/steering/a_rewind_leaves_nothing_running_test.dart` | Failure after the rewind record | green |
| turn-steering → Admission checks the exchange | Same key, other request at the queue head | `test/loop/steering/admission_checks_the_exchange_test.dart` | Same key, other request at the queue head | green |
| turn-steering → Admission checks the exchange | Admission queued behind a refused attachment | `test/loop/steering/admission_checks_the_exchange_test.dart` | Admission queued behind a refused attachment | green |
| turn-steering → Admission checks the exchange | Admission waiting for write-gate credit | `test/loop/steering/admission_checks_the_exchange_test.dart` | Admission waiting for write-gate credit | green |
| turn-steering → Steers attached only when the request fits | Body limit | `test/loop/steering/steers_attached_only_when_the_request_fits_test.dart` | Body limit | green |
| turn-steering → Steers attached only when the request fits | Steer admitted during a passing build | `test/loop/steering/steers_attached_only_when_the_request_fits_test.dart` | Steer admitted during a passing build | green |
| turn-steering → Steers attached only when the request fits | Steer admitted during a failing build | `test/loop/steering/steers_attached_only_when_the_request_fits_test.dart` | Steer admitted during a failing build | green |
| turn-steering → Steers attached only when the request fits | Steer admitted during a failing build before a follow-up | `test/loop/steering/steers_attached_only_when_the_request_fits_test.dart` | Steer admitted during a failing build before a follow-up | green |
| turn-steering → Steers attached only when the request fits | Build throws | `test/loop/steering/steers_attached_only_when_the_request_fits_test.dart` | Build throws | green |
| turn-steering → Steers attached only when the request fits | Interrupt while the build throws | `test/loop/steering/steers_attached_only_when_the_request_fits_test.dart` | Interrupt while the build throws | green |
| turn-steering → Steers attached only when the request fits | Build throws before a follow-up | `test/loop/steering/steers_attached_only_when_the_request_fits_test.dart` | Build throws before a follow-up | green |
| turn-steering → Steers attached only when the request fits | Native safety ceiling | `test/loop/steering/steers_attached_only_when_the_request_fits_test.dart` | Native safety ceiling | green |
| turn-steering → Steers attached only when the request fits | Calibration cap | `test/loop/steering/steers_attached_only_when_the_request_fits_test.dart` | Calibration cap | green |
| turn-steering → Steers attached only when the request fits | Configured window | `test/loop/steering/steers_attached_only_when_the_request_fits_test.dart` | Configured window | green |
| turn-steering → Steers attached only when the request fits | Next submit after a drop | `test/loop/steering/steers_attached_only_when_the_request_fits_test.dart` | Next submit after a drop | green |
| turn-steering → Steers attached only when the request fits | Oversized head and a small steer | `test/loop/steering/steers_attached_only_when_the_request_fits_test.dart` | Oversized head and a small steer | green |
| turn-steering → Steers attached only when the request fits | Calls still need a follow-up | `test/loop/steering/steers_attached_only_when_the_request_fits_test.dart` | Calls still need a follow-up | green |
| turn-steering → Steers attached only when the request fits | Job changes between build and record | `test/loop/steering/steers_attached_only_when_the_request_fits_test.dart` | Job changes between build and record | green |
| turn-steering → Cancellation wins over a steering decision | Interrupt during a failing build | `test/loop/steering/cancellation_wins_over_a_steering_decision_test.dart` | Interrupt during a failing build | green |
| turn-steering → Cancellation wins over a steering decision | Interrupt during a build before a follow-up | `test/loop/steering/cancellation_wins_over_a_steering_decision_test.dart` | Interrupt during a build before a follow-up | green |
| turn-steering → Cancellation wins over a steering decision | Interrupt during a failing build before a follow-up | `test/loop/steering/cancellation_wins_over_a_steering_decision_test.dart` | Interrupt during a failing build before a follow-up | green |
| turn-steering → Cancellation wins over a steering decision | Interrupt while rejection drops are written | `test/loop/steering/cancellation_wins_over_a_steering_decision_test.dart` | Interrupt while rejection drops are written | green |
| turn-steering → Steer keeps the exchange going | Compaction expected but missing | `test/loop/steering/steer_keeps_the_exchange_going_test.dart` | Compaction expected but missing | green |
| turn-steering → Steer keeps the exchange going | Calibration usage missing | `test/loop/steering/steer_keeps_the_exchange_going_test.dart` | Calibration usage missing | green |
| turn-steering → Steer keeps the exchange going | Collision at the end decision | `test/loop/steering/steer_keeps_the_exchange_going_test.dart` | Collision at the end decision | green |
| turn-steering → Steer keeps the exchange going | Final answer with a queued steer | `test/loop/steering/steer_keeps_the_exchange_going_test.dart` | Final answer with a queued steer | green |
| turn-steering → Steer keeps the exchange going | Steer just before the end decision | `test/loop/steering/steer_keeps_the_exchange_going_test.dart` | Steer just before the end decision | green |
| turn-steering → Steer keeps the exchange going | Step limit reached | `test/loop/steering/steer_keeps_the_exchange_going_test.dart` | Step limit reached | green |
| turn-steering → Exchange closed to steers | Reservation open when a candidate is rejected | `test/loop/steering/exchange_closed_to_steers_test.dart` | Reservation open when a candidate is rejected | green |
| turn-steering → Exchange closed to steers | Steer just after the end decision | `test/loop/steering/exchange_closed_to_steers_test.dart` | Steer just after the end decision | green |
| turn-steering → Undelivered steers are dropped visibly | Interrupt before delivery | `test/loop/steering/undelivered_steers_are_dropped_visibly_test.dart` | Interrupt before delivery | green |
| turn-steering → Undelivered steers are dropped visibly | Interrupt while step-limit drops are written | `test/loop/steering/undelivered_steers_are_dropped_visibly_test.dart` | Interrupt while step-limit drops are written | green |
| turn-steering → Steer recovery on reopen | Torn step after a committed steer admission | `test/loop/steering/steer_recovery_on_reopen_test.dart` | Torn step after a committed steer admission | green |
| turn-steering → Steer recovery on reopen | Engine dies with a queued steer | `test/loop/steering/steer_recovery_on_reopen_test.dart` | Engine dies with a queued steer | green |
| turn-steering → Steer recovery on reopen | Engine dies after attachment | `test/loop/steering/steer_recovery_on_reopen_test.dart` | Engine dies after attachment | green |
| turn-steering → Steer recovery on reopen | Engine dies before the admission line is complete | `test/loop/steering/steer_recovery_on_reopen_test.dart` | Engine dies before the admission line is complete | green |
| turn-steering → Steer recovery on reopen | Engine dies after the admission line but before its flush returned | `test/loop/steering/steer_recovery_on_reopen_test.dart` | Engine dies after the admission line but before its flush returned | green |
| turn-steering → Steer recovery on reopen | Copied step in a fork | `test/loop/steering/steer_recovery_on_reopen_test.dart` | Copied step in a fork | green |
| turn-steering → Dropped steers stay visible until dismissed | Start fails before hello | `test/loop/steering/dropped_steers_stay_visible_until_dismissed_test.dart` | Start fails before hello | green |
| turn-steering → Dropped steers stay visible until dismissed | Dismissed steer | `test/loop/steering/dropped_steers_stay_visible_until_dismissed_test.dart` | Dismissed steer | green |
| turn-steering → Dropped steers stay visible until dismissed | Dismiss of another request | `test/loop/steering/dropped_steers_stay_visible_until_dismissed_test.dart` | Dismiss of another request | green |
| turn-steering → Steers and rewind | Rewind past delivery | `test/loop/steering/steers_and_rewind_test.dart` | Rewind past delivery | green |

Notes for apply:

- Design review closed by the owner at round 260 without an `APPROVE` verdict (review.md records `USER_OVERRIDE`). design.md lists the open findings under "Open review findings at close"; the round 260 job-state fixture is in task 6 (row "Job changes between build and record").
- Local work follows the gaming rule: run `pwsh -NoProfile -File <gaming-check>` before heavy work; while it exits 1, run only one targeted test file, `dart format` and git locally, and let CI run the suite. Timing in tests uses injected clocks; real time is only an outer hang guard.
- Each implementation task flips its rows to `green` in the test map when its tests pass.

## 1. ADRs, dependency and test binding

- [x] 1.1 Write `docs/adr/0020-rpc-v1-additions-selection-grants-steering.md` as design.md "ADRs" describes, naming each narrowed clause of ADRs 0001, 0002, 0005, 0008, 0011, 0013, 0015 and the `tool-permissions` main requirement; it carries C3, C4, C5, C11, C28, C32, C42, C50, C73, C125, C132. Verify: each listed id's fact is in the ADR, and `openspec/architecture.md` lists ADR 0020.
- [x] 1.2 Write `docs/adr/0021-terminal-client-on-nocterm.md` (alternate screen, Kehai-owned input over an unmodified nocterm, binding without `runApp`, paste boundaries from markers only, safe text at every write, renderer fallback rule, supported terminals, no client history file; supplements ADR 0004); it carries C1, C30. Verify: each listed id's fact is in the ADR, and `openspec/architecture.md` lists ADR 0021.
- [x] 1.3 Verify A5: add `nocterm: 0.9.0` (exact pin) to `pubspec.yaml`, check pub advisories for nocterm and its new transitive dependencies (record the result in the commit message), run `dart pub get`, and write `test/tui/binding_smoke_test.dart`, which renders one component through nocterm's exported test binding to a text buffer and asserts its cells. Verify: that test passes; if the binding cannot render without a terminal, stop: A5 is disproved and D18 goes back through the drift rule.
- [x] 1.4 [evidence] Record the AOT binary size of `bin/kehai.dart` before any client code lands (release build, same command as G5), with the revision and `pubspec.lock` versions → evidence/g5-size-before.json
- [x] 1.5 Publish the branch for CI: push `feat/nocterm-client` and open a draft pull request (fenced as KintsugiBot), because `.github/workflows/ci.yml` runs only on pull requests and pushes to `main`. Every later CI-dependent task (2.31, the Windows and Linux rows, 19.3) reads the draft PR's CI runs. The PR stays a draft, with no review requested, until the pre-ship review passes. Verify: the draft PR exists and its first CI run started.

## 2. Week one: backend, decoder, binding start-up and probe

Order: decoder rows first, then the readers, the backend and the probe. The gates G1 to G4 read this group's production code.

- [x] 2.1 Write failing tests in `test/tui/input/linux_pasted_control_characters_test.dart` for terminal-input → "Linux pasted control characters" → Terminal settings restored, headless: a fake terminal-settings seam records that the Linux backend clears `ISIG`, `IXON` and input translation at start and restores the original settings on normal and error exits; run that file alone and confirm each fails for the missing behaviour, not a setup error. The other four scenarios of this requirement need a real PTY, which CI does not run (D18): they are mechanical probe checks (2.34) verified by the G1 run on GNOME Terminal (3.3, 3.8).
- [x] 2.2 Implement the settings part of "Linux pasted control characters" in the Linux backend (2.32); verify `dart test test/tui/input/linux_pasted_control_characters_test.dart` passes and flip the Terminal settings restored row to green. The four PTY rows flip to green only when evidence/g1-gnome-terminal.json records their probe checks as pass (3.11).
- [x] 2.3 Write failing tests in `test/tui/input/key_events_carry_modifiers_test.dart` for terminal-input → "Key events carry modifiers" (4 rows: Shift+Enter in win32-input-mode; Shift+Enter in the kitty keyboard protocol; Unknown escape sequence; Sequence split across reads); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 2.4 Implement "Key events carry modifiers"; verify `dart test test/tui/input/key_events_carry_modifiers_test.dart` passes and flip its 4 rows to green.
- [x] 2.5 Write failing tests in `test/tui/input/oversized_escape_sequence_recovery_test.dart` for terminal-input → "Oversized escape sequence recovery" (4 rows: Oversized unknown CSI; Paste after an unterminated oversized CSI; Paste after an incomplete SS3 prefix; Sustained oversized CSI); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 2.6 Implement "Oversized escape sequence recovery"; verify `dart test test/tui/input/oversized_escape_sequence_recovery_test.dart` passes and flip its 4 rows to green.
- [x] 2.7 Write failing tests in `test/tui/input/reader_times_a_trailing_esc_test.dart` for terminal-input → "Reader times a trailing Esc" (2 rows: Reader timeout token; Handoff full while a paste starts); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 2.8 Implement "Reader times a trailing Esc"; verify `dart test test/tui/input/reader_times_a_trailing_esc_test.dart` passes and flip its 2 rows to green.
- [x] 2.9 Write failing tests in `test/tui/input/resize_ahead_of_a_held_esc_test.dart` for terminal-input → "Resize ahead of a held Esc" (3 rows: Resize between a held Esc and its paste marker; Resize between a held Esc and its timeout; Resizes while an Esc is held and credit is exhausted); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 2.10 Implement "Resize ahead of a held Esc"; verify `dart test test/tui/input/resize_ahead_of_a_held_esc_test.dart` passes and flip its 3 rows to green.
- [x] 2.11 Write failing tests in `test/tui/input/windows_resize_records_keep_their_order_test.dart` for terminal-input → "Windows resize records keep their order" (2 rows: Consecutive resize records before a held Esc's continuation; Resize records on both sides of a multi-batch paste); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 2.12 Implement "Windows resize records keep their order"; verify `dart test test/tui/input/windows_resize_records_keep_their_order_test.dart` passes and flip its 2 rows to green.
- [x] 2.13 Write failing tests in `test/tui/input/windows_resize_run_closes_on_an_empty_queue_test.dart` for terminal-input → "Windows resize run closes on an empty queue" (3 rows: Windows resize without keyboard input; Windows trailing resize run across populated reads; Windows resize with a held Esc and no continuation); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 2.14 Implement "Windows resize run closes on an empty queue"; verify `dart test test/tui/input/windows_resize_run_closes_on_an_empty_queue_test.dart` passes and flip its 3 rows to green.
- [x] 2.15 Write failing tests in `test/tui/input/acquisition_time_per_segment_test.dart` for terminal-input → "Acquisition time per segment" (6 rows: Held ESC sent with its continuation; Timeout carries the ESC's time; Read after a credit stall; Windows backlog over three reads; POSIX backlog over two reads; Key spanning the end of the backlog); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 2.16 Implement "Acquisition time per segment"; verify `dart test test/tui/input/acquisition_time_per_segment_test.dart` passes and flip its 6 rows to green.
- [x] 2.17 Write failing tests in `test/tui/input/opening_marker_after_the_esc_timeout_test.dart` for terminal-input → "Opening marker after the Esc timeout" (1 row: Late marker with a Return in the paste); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 2.18 Implement "Opening marker after the Esc timeout"; verify `dart test test/tui/input/opening_marker_after_the_esc_timeout_test.dart` passes and flip its row to green.
- [x] 2.19 Write failing tests in `test/tui/input/lone_esc_test.dart` for terminal-input → "Lone Esc" (6 rows: Lone Esc; Paste split immediately after CSI introducer; Modified key split immediately after CSI introducer; Alt+M across reads; Client stalled while a paste starts; Marker delivered late by the terminal); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 2.20 Implement "Lone Esc"; verify `dart test test/tui/input/lone_esc_test.dart` passes and flip its 6 rows to green.
- [x] 2.21 Write failing tests in `test/tui/input/esc_timeout_inside_a_paste_test.dart` for terminal-input → "Esc timeout inside a paste" (5 rows: End marker delayed after its ESC; ESC inside pasted text; Recovery after an oversized paste; Literal ESC immediately before the closing marker; Overlapping closing marker during discard); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 2.22 Implement "Esc timeout inside a paste"; verify `dart test test/tui/input/esc_timeout_inside_a_paste_test.dart` passes and flip its 5 rows to green.
- [x] 2.23 Write failing tests in `test/tui/input/paste_arrives_as_one_event_test.dart` for terminal-input → "Paste arrives as one event" (5 rows: Bracketed multi-line paste; Paste end marker split across reads; Paste spread over many reads; Same input, any read boundaries; No clipboard write on paste); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 2.24 Implement "Paste arrives as one event"; verify `dart test test/tui/input/paste_arrives_as_one_event_test.dart` passes and flip its 5 rows to green.
- [x] 2.25 Write failing tests in `test/tui/input/paste_without_markers_test.dart` for terminal-input → "Paste without markers" (1 row: Terminal without paste markers); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 2.26 Implement "Paste without markers"; verify `dart test test/tui/input/paste_without_markers_test.dart` passes and flip its row to green.
- [x] 2.27 Write failing tests in `test/tui/input/resize_during_a_paste_test.dart` for terminal-input → "Resize during a paste" (3 rows: Resizes during an oversized paste; Resize while the decoder is stalled; Resize while the decoder is stalled during a discard); run that file alone and confirm each fails for the missing behaviour, not a setup error. The fourth scenario, Linux resize without keyboard input, needs the production reader on a real PTY: it is a probe check (2.34) run in 3.3.
- [x] 2.28 Implement "Resize during a paste"; verify `dart test test/tui/input/resize_during_a_paste_test.dart` passes and flip its 3 rows to green. The Linux resize row flips to green only when evidence/g1-gnome-terminal.json records its probe check as pass (3.11).
- [x] 2.29 Write failing tests in `test/tui/input/paste_size_bound_test.dart` for terminal-input → "Paste size bound" (2 rows: Oversized paste; Paste at the bound); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 2.30 Implement "Paste size bound"; verify `dart test test/tui/input/paste_size_bound_test.dart` passes and flip its 2 rows to green.
- [x] 2.31 Windows reader isolate: batched `ReadConsoleInputW` reads, VT input mode, resize records kept in order, shutdown handshake; verify the Windows rows of this group's test files pass on Windows CI.
- [x] 2.32 Linux backend (A2 replaced by D4/C84): raw standard input with `ISIG`, `IXON` and CR/LF translation cleared by the backend itself and restored on normal and error exits; verify with the PTY-free settings test of 2.1; the four PTY scenarios are probe checks (2.34) run in 3.3.
- [x] 2.33 Binding start-up without `runApp` (D1): start nocterm's binding directly, a stub transcript view and the minimum-window warning; verify the G3 checks the probe can assert headless (no file under `~/.nocterm`, no listening socket, Ctrl+G inert, terminal restored after normal exit and after a forced uncaught error) in `test/tui/binding_start_test.dart`.
- [x] 2.34 `tool/tui_probe.dart` with `keys`, `paste`, `binding` and `render` subcommands (D17): production decoder, router and key map; every evidence file carries the build revision, `pubspec.lock` versions, executable SHA-256, renderer, workload identity, hardware, OS, terminal and version, and window size; each check writes pass or fail. On Linux, `keys` also runs the four PTY scenarios of "Linux pasted control characters" as named mechanical checks (paste with 0x03, 0x03 outside a paste, paste with 0x13/0x11, 0x13 alone followed by a frame) and "Linux resize without keyboard input" (an idle PTY at 100×30 resized to 50×10 with no input: the decoder receives the resize, the minimum-window warning is drawn, and stopping the reader completes within the shutdown bound). Verify: `test/tool/tui_probe_test.dart` runs `keys` and `paste` against recorded byte fixtures (`test/fixtures/tui/paste_200.txt`) and checks the evidence schema.
- [x] 2.35 [evidence] G4 first run: release AOT, warmed, null sink, sizes S-A and S-B, workloads (a) to (j); layout+paint, diff and emission measured separately; p95 redraw ≤16 ms and p95 append ≤1.5 ms (raised from 1 ms by the owner after this run). Run only when the gaming check exits 0. A miss builds the one-pass render object (D6) and measures again; a second miss goes to the owner → evidence/g4-render.json
- [ ] 2.36 [user] Verify A1: on Windows Terminal and conhost in VT input mode, `dart run tool/tui_probe.dart keys` shows a paste wrapped in bracketed paste markers and Shift+Enter reported through win32-input-mode. If A1 fails, stop: the paste gate design goes back to the owner.

## 3. Week one: terminal runs (owner)

Each run uses the probe from group 2 on the named terminal at S-A (100×30) and S-B (200×60). The owner supplies the keys and the paste and confirms what the screen shows; the probe writes pass or fail per check. A failed go/no-go gate stops the change and goes to the owner with its evidence.

- [x] 3.1 [user] G1 multi-line paste on Windows Terminal at both sizes (one paste event between markers, text equal to the fixture after CR LF and CR become LF, no submit, no OSC 52 in the output bytes).
- [x] 3.2 [user] G1 on conhost at both sizes, same checks.
- [x] 3.3 [user] G1 on GNOME Terminal under WSLg at both sizes, same checks, plus the Linux PTY cases of D17 G1 (0x13/0x11 in a paste, 0x13 alone, 0x03 in and outside a paste, settings restored on normal and error exits, idle resize to 50×10 draws the minimum-window warning). The owner installs GNOME Terminal (`apt`) first.
- [x] 3.4 [user] G2 chords on all three terminals, and verify A3, A4, A6, A7 and A8: Enter and Ctrl+J bytes; the newline keys that arrive distinct from Enter (S8); Ctrl+C per layer; recovery after a partial `ESC [ 2` and a partial OSC 52 string (A7); clipboard route and arrival, two successive helper copies and a killed helper followed by a new copy (A6), Win32 copy read back with `Get-Clipboard` after the owner window is destroyed (A8); DEC 2026 and OSC 52 behaviour on conhost and GNOME Terminal (A3, A4); every other chord in the key map. A missing newline key, a GNOME Ctrl+J that is not a distinct newline, or a missing Alt+M stops for an owner choice. The A3, A4, A6, A7 and A8 checks moved to 19.6 (owner, 2026-12-20).
- [x] 3.5 [user] G3 binding start-up on each terminal (terminal restored after normal exit and after a forced uncaught error) and G5 record: DEC 2026 support and visible tearing (D7, relies on A3), cold start to first frame. The DEC 2026 and tearing record moved to 19.6; cold start is recorded by 19.2 (owner, 2026-12-20).
- [x] 3.6 [evidence] Commit the Windows Terminal G1 evidence → evidence/g1-windows-terminal.json
- [x] 3.7 [evidence] Commit the conhost G1 evidence → evidence/g1-conhost.json
- [x] 3.8 [evidence] Commit the GNOME Terminal G1 evidence → evidence/g1-gnome-terminal.json
- [x] 3.9 [evidence] Commit the G2 chord evidence for all three terminals → evidence/g2-chords.json
- [x] 3.10 [evidence] Commit the G3 and G5 terminal evidence → evidence/g3-g5-terminals.json
- [x] 3.11 Gate decision: read every pass/fail in evidence/g1-*.json, g2-chords.json, g3-g5-terminals.json and g4-render.json; continue to group 4 only when G1, G2 and G3 pass on every terminal and G4 picked a renderer; otherwise stop and report to the owner with the evidence files. Verify: the decision and the renderer chosen are written in the group's commit message.

## 4. Engine: session grants and prompt choices

- [x] 4.1 Write failing tests in `test/permissions/allow_for_this_session_test.dart` for tool-permissions → "Allow for this session" (5 rows: Target moved while the prompt was open; PowerShell offers no bash session grant; File grant on Windows; Program inside the workspace; Program containing a path separator); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 4.2 Implement "Allow for this session"; verify `dart test test/permissions/allow_for_this_session_test.dart` passes and flip its 5 rows to green.
- [x] 4.3 Write failing tests in `test/permissions/grant_lifetime_test.dart` for tool-permissions → "Grant lifetime" (2 rows: Resume asks again; Rewind clears grants); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 4.4 Implement "Grant lifetime"; verify `dart test test/permissions/grant_lifetime_test.dart` passes and flip its 2 rows to green.
- [x] 4.5 Write failing tests in `test/permissions/grant_records_test.dart` for tool-permissions → "Grant records" (1 row: Grant not yet committed); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 4.6 Implement "Grant records"; verify `dart test test/permissions/grant_records_test.dart` passes and flip its row to green.
- [x] 4.7 Write failing tests in `test/permissions/covered_call_records_test.dart` for tool-permissions → "Covered call records" (2 rows: Grant reused; Covered bash record); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 4.8 Implement "Covered call records"; verify `dart test test/permissions/covered_call_records_test.dart` passes and flip its 2 rows to green.
- [x] 4.9 Write failing tests in `test/permissions/session_grant_scope_test.dart` for tool-permissions → "Session grant scope" (8 rows: Prefix covers arguments; Another directory in the workspace; Chained command not covered; Pipe not covered; Redirection not covered; Substitution not covered; Program resolves elsewhere; Other file not covered); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 4.10 Implement "Session grant scope"; verify `dart test test/permissions/session_grant_scope_test.dart` passes and flip its 8 rows to green.
- [x] 4.11 Write failing tests in `test/permissions/granting_call_bound_to_what_was_shown_test.dart` for tool-permissions → "Granting call bound to what was shown" (3 rows: Program changes while the prompt is open; Directory changes while the prompt is open; Malformed grant answer); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 4.12 Implement "Granting call bound to what was shown"; verify `dart test test/permissions/granting_call_bound_to_what_was_shown_test.dart` passes and flip its 3 rows to green.
- [x] 4.13 Write failing tests in `test/permissions/granting_edit_keeps_the_file_binding_test.dart` for tool-permissions → "Granting edit keeps the file binding" (1 row: Undisplayed line changed after a granting edit's approval); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 4.14 Implement "Granting edit keeps the file binding"; verify `dart test test/permissions/granting_edit_keeps_the_file_binding_test.dart` passes and flip its row to green.
- [x] 4.15 Write failing tests in `test/permissions/granting_call_runs_directly_test.dart` for tool-permissions → "Granting call runs directly" (2 rows: Granting call runs directly; Table full); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 4.16 Implement "Granting call runs directly"; verify `dart test test/permissions/granting_call_runs_directly_test.dart` passes and flip its 2 rows to green.
- [x] 4.17 Write failing tests in `test/permissions/covered_bash_runs_directly_test.dart` for tool-permissions → "Covered bash runs directly" (2 rows: Granted and covered rg calls; Prefix covers arguments, run directly); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 4.18 Implement "Covered bash runs directly"; verify `dart test test/permissions/covered_bash_runs_directly_test.dart` passes and flip its 2 rows to green.
- [x] 4.19 Write failing tests in `test/permissions/program_checked_at_launch_test.dart` for tool-permissions → "Program checked at launch" (4 rows: Program changes after approval; Earlier candidate with the same canonical program; Link retargeted after approval; Directory replaced after approval); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 4.20 Implement "Program checked at launch"; verify `dart test test/permissions/program_checked_at_launch_test.dart` passes and flip its 4 rows to green.
- [x] 4.21 Write failing tests in `test/permissions/proposed_grant_prefix_test.dart` for tool-permissions → "Proposed grant prefix" (4 rows: Subcommand proposal; Two subcommand words; Quoted subcommand; Partly quoted word); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 4.22 Implement "Proposed grant prefix"; verify `dart test test/permissions/proposed_grant_prefix_test.dart` passes and flip its 4 rows to green.
- [x] 4.23 Write failing tests in `test/permissions/grant_proposals_keep_the_shell_proof_test.dart` for tool-permissions → "Grant proposals keep the shell proof" (2 rows: Unquoted backslash; Options only); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 4.24 Implement "Grant proposals keep the shell proof"; verify `dart test test/permissions/grant_proposals_keep_the_shell_proof_test.dart` passes and flip its 2 rows to green.
- [x] 4.25 Write failing tests in `test/permissions/prefix_length_and_exact_grants_test.dart` for tool-permissions → "Prefix length and exact grants" (3 rows: Bare operand; Exact grant; Exact and prefix grants of the same words); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 4.26 Implement "Prefix length and exact grants"; verify `dart test test/permissions/prefix_length_and_exact_grants_test.dart` passes and flip its 3 rows to green.
- [x] 4.27 Write failing tests in `test/permissions/grant_table_bound_test.dart` for tool-permissions → "Grant table bound" (1 row: Table fills while prompts are open); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 4.28 Implement "Grant table bound"; verify `dart test test/permissions/grant_table_bound_test.dart` passes and flip its row to green.
- [x] 4.29 Write failing tests in `test/permissions/grant_reservation_owner_test.dart` for tool-permissions → "Grant reservation owner" (2 rows: Cancelled while the gate decides; Cancelled before the running record); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 4.30 Implement "Grant reservation owner"; verify `dart test test/permissions/grant_reservation_owner_test.dart` passes and flip its 2 rows to green.
- [x] 4.31 Write failing tests in `test/permissions/grant_generation_test.dart` for tool-permissions → "Grant generation" (3 rows: Reservation older than a rewind; Covered call older than a rewind; Rewind after the grant was recorded); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 4.32 Implement "Grant generation"; verify `dart test test/permissions/grant_generation_test.dart` passes and flip its 3 rows to green.
- [x] 4.33 Write failing tests in `test/permissions/full_grant_table_test.dart` for tool-permissions → "Full grant table" (2 rows: Full table and an ineligible prompt; Table filled while the prompt was open); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 4.34 Implement "Full grant table"; verify `dart test test/permissions/full_grant_table_test.dart` passes and flip its 2 rows to green.
- [x] 4.35 Write failing tests in `test/permissions/grant_reservations_test.dart` for tool-permissions → "Grant reservations" (4 rows: Append fails; Cancel before the queue head; Cancel during a held flush; Granting record survives a failed flush); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 4.36 Implement "Grant reservations"; verify `dart test test/permissions/grant_reservations_test.dart` passes and flip its 4 rows to green.
- [x] 4.37 Write failing tests in `test/permissions/grants_never_bypass_refusals_test.dart` for tool-permissions → "Grants never bypass refusals" (4 rows: Yolo and a grant; Yolo with a matching user rule; Credential file; Hook denies a covered call); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 4.38 Implement "Grants never bypass refusals"; verify `dart test test/permissions/grants_never_bypass_refusals_test.dart` passes and flip its 4 rows to green.
- [x] 4.39 Write failing tests in `test/permissions/relayed_child_prompts_stay_two_way_test.dart` for tool-permissions → "Relayed child prompts stay two-way" (1 row: Relayed prompt); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 4.40 Implement "Relayed child prompts stay two-way"; verify `dart test test/permissions/relayed_child_prompts_stay_two_way_test.dart` passes and flip its row to green.
- [x] 4.41 Write failing tests in `test/rpc/permission_prompts_carry_their_choices_test.dart` for engine-rpc → "Permission prompts carry their choices" (2 rows: Prefix grant offered; No grant for a chained command); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 4.42 Implement "Permission prompts carry their choices"; verify `dart test test/rpc/permission_prompts_carry_their_choices_test.dart` passes and flip its 2 rows to green.
- [x] 4.43 Write failing tests in `test/rpc/grant_directory_always_present_test.dart` for engine-rpc → "Grant directory always present" (1 row: Directory reached through a link); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 4.44 Implement "Grant directory always present"; verify `dart test test/rpc/grant_directory_always_present_test.dart` passes and flip its row to green.
- [x] 4.45 Write failing tests in `test/rpc/questions_carry_choices_and_free_text_test.dart` for engine-rpc → "Questions carry choices and free text" (1 row: Question with choices and free text); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 4.46 Implement "Questions carry choices and free text"; verify `dart test test/rpc/questions_carry_choices_and_free_text_test.dart` passes and flip its row to green.
- [x] 4.47 Write failing tests in `test/rpc/grant_answers_only_for_permission_prompts_test.dart` for engine-rpc → "Grant answers only for permission prompts" (3 rows: Free-text answer that reads like a grant; Relayed question choice named like a grant; Path grant without a word count); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 4.48 Implement "Grant answers only for permission prompts"; verify `dart test test/rpc/grant_answers_only_for_permission_prompts_test.dart` passes and flip its 3 rows to green.
- [x] 4.49 Write failing tests in `test/rpc/answer_with_a_grant_scope_test.dart` for engine-rpc → "Answer with a grant scope" (3 rows: Prefix answer; Whole-command answer is exact; Prefix too long); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 4.50 Implement "Answer with a grant scope"; verify `dart test test/rpc/answer_with_a_grant_scope_test.dart` passes and flip its 3 rows to green.
- [x] 4.51 Write failing tests in `test/rpc/full_grant_table_marked_on_the_prompt_test.dart` for engine-rpc → "Full grant table marked on the prompt" (1 row: Prompt with a full table); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 4.52 Implement "Full grant table marked on the prompt"; verify `dart test test/rpc/full_grant_table_marked_on_the_prompt_test.dart` passes and flip its row to green.

## 5. Engine: live model and effort selection

- [x] 5.1 Write failing tests in `test/loop/compaction/native_boundary_and_lineage_test.dart` for context-compaction → "Native boundary and lineage" (1 row: Suffix reasoning from another model); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 5.2 Implement "Native boundary and lineage"; verify `dart test test/loop/compaction/native_boundary_and_lineage_test.dart` passes and flip its row to green.
- [x] 5.3 Write failing tests in `test/loop/compaction/preserved_state_and_safe_absence_test.dart` for context-compaction → "Preserved state and safe absence" (2 rows: Replay and fork after compaction; Mixed lineage history); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 5.4 Implement "Preserved state and safe absence"; verify `dart test test/loop/compaction/preserved_state_and_safe_absence_test.dart` passes and flip its 2 rows to green.
- [x] 5.5 Write failing tests in `test/loop/effort/effort_precedence_and_default_test.dart` for reasoning-effort → "Effort precedence and default" (2 rows: Select between exchanges; Select is not carried across a restart); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 5.6 Implement "Effort precedence and default"; verify `dart test test/loop/effort/effort_precedence_and_default_test.dart` passes and flip its 2 rows to green.
- [x] 5.7 Write failing tests in `test/loop/effort/consistent_effort_on_requests_test.dart` for reasoning-effort → "Consistent effort on requests" (1 row: Select during an exchange); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 5.8 Implement "Consistent effort on requests"; verify `dart test test/loop/effort/consistent_effort_on_requests_test.dart` passes and flip its row to green.
- [x] 5.9 Write failing tests in `test/loop/effort/internal_agents_inherit_effort_test.dart` for reasoning-effort → "Internal agents inherit effort" (1 row: Select before a launch in the same exchange); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 5.10 Implement "Internal agents inherit effort"; verify `dart test test/loop/effort/internal_agents_inherit_effort_test.dart` passes and flip its row to green.
- [x] 5.11 Write failing tests in `test/rpc/child_models_after_a_switch_test.dart` for engine-rpc → "Child models after a switch" (1 row: Three roles after a switch); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 5.12 Implement "Child models after a switch"; verify `dart test test/rpc/child_models_after_a_switch_test.dart` passes and flip its row to green.
- [x] 5.13 Write failing tests in `test/rpc/select_model_and_effort_test.dart` for engine-rpc → "Select model and effort" (2 rows: Select while idle; Unknown model); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 5.14 Implement "Select model and effort"; verify `dart test test/rpc/select_model_and_effort_test.dart` passes and flip its 2 rows to green.
- [x] 5.15 Write failing tests in `test/rpc/selection_while_a_turn_runs_test.dart` for engine-rpc → "Selection while a turn runs" (2 rows: Model switch while a turn runs; Effort while a turn runs); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 5.16 Implement "Selection while a turn runs"; verify `dart test test/rpc/selection_while_a_turn_runs_test.dart` passes and flip its 2 rows to green.
- [x] 5.17 Write failing tests in `test/rpc/model_switch_checks_test.dart` for engine-rpc → "Model switch checks" (2 rows: Select a model; Compacted under another model); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 5.18 Implement "Model switch checks"; verify `dart test test/rpc/model_switch_checks_test.dart` passes and flip its 2 rows to green.
- [x] 5.19 Write failing tests in `test/rpc/selection_checked_at_submit_test.dart` for engine-rpc → "Selection checked at submit" (3 rows: Submit after a rewind invalidates a switch; Rewind committing while a submit checks; Rewind leaves a compatible boundary); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 5.20 Implement "Selection checked at submit"; verify `dart test test/rpc/selection_checked_at_submit_test.dart` passes and flip its 3 rows to green.
- [x] 5.21 Write failing tests in `test/rpc/status_names_its_selection_test.dart` for engine-rpc → "Status names its selection" (6 rows: Switch accepted before the exchange ends; Switch accepted while a status is being written; Two statuses for one selection; Commit between a status and a replacement snapshot; Selection changes while an exchange-end status waits in the pump; Exchange-end status discarded before materialization); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 5.22 Implement "Status names its selection"; verify `dart test test/rpc/status_names_its_selection_test.dart` passes and flip its 6 rows to green.
- [x] 5.23 Write failing tests in `test/rpc/reasoning_items_across_a_model_switch_test.dart` for engine-rpc → "Reasoning items across a model switch" (2 rows: Earlier reasoning under another model; Model switch after an instruction change); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 5.24 Implement "Reasoning items across a model switch"; verify `dart test test/rpc/reasoning_items_across_a_model_switch_test.dart` passes and flip its 2 rows to green.
- [x] 5.25 Re-run the existing tests of the 12 unchanged scenarios this group carries (Two compaction items, Rewind across boundary, Changed model or instructions, Unsupported policy stays explicit, Flag overrides config, Config alone, Resume without selection, Explicit none, Tool round and safe retry, Backend rejects selected effort, Parent override reaches reviewer, Config changes before launch): `dart test test/cli/effort_test.dart test/jobs/agent_effort_test.dart test/loop/compaction_test.dart test/loop/driver_test.dart` stays green.

## 6. Engine: turn steering

- [x] 6.1 Write failing tests in `test/session/journal_only_rewind_test.dart` for session-tree → "Journal-only rewind" (1 row: Rewind that restores a running exchange); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.2 Implement "Journal-only rewind"; verify `dart test test/session/journal_only_rewind_test.dart` passes and flip its row to green.
- [x] 6.3 Write failing tests in `test/session/request_admission_and_outcome_correlation_test.dart` for session-tree → "Request admission and outcome correlation" (1 row: Dismiss is not admitted); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.4 Implement "Request admission and outcome correlation"; verify `dart test test/session/request_admission_and_outcome_correlation_test.dart` passes and flip its row to green.
- [x] 6.5 Write failing tests in `test/session/resume_finalizes_interrupted_requests_test.dart` for session-tree → "Resume finalizes interrupted requests" (5 rows: Admitted request becomes interrupted; Delivered steer settled; Undelivered steer dropped; Fork reuses a steer id; Recovery cut partway); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.6 Implement "Resume finalizes interrupted requests"; verify `dart test test/session/resume_finalizes_interrupted_requests_test.dart` passes and flip its 5 rows to green.
- [x] 6.7 Write failing tests in `test/session/stale_steer_recorded_as_failed_test.dart` for session-tree → "Stale steer recorded as failed" (1 row: Duplicate of a stale drop after reopen); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.8 Implement "Stale steer recorded as failed"; verify `dart test test/session/stale_steer_recorded_as_failed_test.dart` passes and flip its row to green.
- [x] 6.9 Write failing tests in `test/loop/steering/steer_admission_test.dart` for turn-steering → "Steer admission" (5 rows: Same id, other submit; Delayed steer after the key was reused; Idle engine; Stale exchange; Too many queued steers); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.10 Implement "Steer admission"; verify `dart test test/loop/steering/steer_admission_test.dart` passes and flip its 5 rows to green.
- [x] 6.11 Write failing tests in `test/loop/steering/known_steer_ids_answered_first_test.dart` for turn-steering → "Known steer ids answered first" (4 rows: Duplicate steer; Duplicate after the exchange ended; Duplicate while the queue is full; Collision while idle); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.12 Implement "Known steer ids answered first"; verify `dart test test/loop/steering/known_steer_ids_answered_first_test.dart` passes and flip its 4 rows to green.
- [x] 6.13 Write failing tests in `test/loop/steering/steer_request_record_test.dart` for turn-steering → "Steer request record" (2 rows: Admitted steer; Order continues after attachment); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.14 Implement "Steer request record"; verify `dart test test/loop/steering/steer_request_record_test.dart` passes and flip its 2 rows to green.
- [x] 6.15 Write failing tests in `test/loop/steering/steer_reservation_outcomes_test.dart` for turn-steering → "Steer reservation outcomes" (3 rows: Collision on a reserved steer; Duplicate of a delivered steer; Identical duplicate on a reserved steer); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.16 Implement "Steer reservation outcomes"; verify `dart test test/loop/steering/steer_reservation_outcomes_test.dart` passes and flip its 3 rows to green.
- [x] 6.17 Write failing tests in `test/loop/steering/steer_admission_write_failure_test.dart` for turn-steering → "Steer admission write failure" (3 rows: Admission write fails while the next step is created; Admission flush fails after the line reached the disk; Admission write fails before the line reached the disk); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.18 Implement "Steer admission write failure"; verify `dart test test/loop/steering/steer_admission_write_failure_test.dart` passes and flip its 3 rows to green.
- [x] 6.19 Write failing tests in `test/loop/steering/steer_attachment_to_a_step_test.dart` for turn-steering → "Steer attachment to a step" (3 rows: Delivery after tool calls; Two steers; Steer arriving during the step); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.20 Implement "Steer attachment to a step"; verify `dart test test/loop/steering/steer_attachment_to_a_step_test.dart` passes and flip its 3 rows to green.
- [x] 6.21 Write failing tests in `test/loop/steering/steers_never_cancel_running_work_test.dart` for turn-steering → "Steers never cancel running work" (1 row: Steer during a tool call); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.22 Implement "Steers never cancel running work"; verify `dart test test/loop/steering/steers_never_cancel_running_work_test.dart` passes and flip its row to green.
- [x] 6.23 Write failing tests in `test/loop/steering/steers_in_requests_test.dart` for turn-steering → "Steers in requests" (2 rows: Request for the steered step; Rebuilt after completion); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.24 Implement "Steers in requests"; verify `dart test test/loop/steering/steers_in_requests_test.dart` passes and flip its 2 rows to green.
- [x] 6.25 Write failing tests in `test/loop/steering/steers_in_rebuilt_history_test.dart` for turn-steering → "Steers in rebuilt history" (3 rows: Steered step failed; Compaction boundary after the steer; Steer on the boundary step); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.26 Implement "Steers in rebuilt history"; verify `dart test test/loop/steering/steers_in_rebuilt_history_test.dart` passes and flip its 3 rows to green.
- [x] 6.27 Write failing tests in `test/loop/steering/steers_of_an_exchange_that_lost_ownership_test.dart` for turn-steering → "Steers of an exchange that lost ownership" (1 row: Exchange removed before the steered step); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.28 Implement "Steers of an exchange that lost ownership"; verify `dart test test/loop/steering/steers_of_an_exchange_that_lost_ownership_test.dart` passes and flip its row to green.
- [x] 6.29 Write failing tests in `test/loop/steering/steer_settlement_behind_the_step_record_test.dart` for turn-steering → "Steer settlement behind the step record" (6 rows: Interrupt while the attachment waits; Interrupt during the held flush; Interrupt during a calibration attachment; Write gate saturated; Failure after the step record; Reopen after each record); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.30 Implement "Steer settlement behind the step record"; verify `dart test test/loop/steering/steer_settlement_behind_the_step_record_test.dart` passes and flip its 6 rows to green.
- [x] 6.31 Write failing tests in `test/loop/steering/calibration_attachment_is_durable_in_its_step_record_test.dart` for turn-steering → "Calibration attachment is durable in its step record" (1 row: Reopen after a calibration attachment before steer completion); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.32 Implement "Calibration attachment is durable in its step record"; verify `dart test test/loop/steering/calibration_attachment_is_durable_in_its_step_record_test.dart` passes and flip its row to green.
- [x] 6.33 Write failing tests in `test/loop/steering/submit_outcome_after_a_stale_attachment_test.dart` for turn-steering → "Submit outcome after a stale attachment" (1 row: Stale attachment, then a resync); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.34 Implement "Submit outcome after a stale attachment"; verify `dart test test/loop/steering/submit_outcome_after_a_stale_attachment_test.dart` passes and flip its row to green.
- [x] 6.35 Write failing tests in `test/loop/steering/rewind_only_while_idle_test.dart` for turn-steering → "Rewind only while idle" (5 rows: Rewind queued ahead of a submit's admission; Rewind queued behind a submit's admission; Rewind through a generic append; Rewind during a turn; Rewind queued behind a steered step); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.36 Implement "Rewind only while idle"; verify `dart test test/loop/steering/rewind_only_while_idle_test.dart` passes and flip its 5 rows to green.
- [x] 6.37 Write failing tests in `test/loop/steering/a_rewind_leaves_nothing_running_test.dart` for turn-steering → "A rewind leaves nothing running" (5 rows: Rewind between two steps of an exchange; Rewind restores a step cut by compaction; Restored running step; Second rewind and a submit afterwards; Failure after the rewind record); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.38 Implement "A rewind leaves nothing running"; verify `dart test test/loop/steering/a_rewind_leaves_nothing_running_test.dart` passes and flip its 5 rows to green.
- [x] 6.39 Write failing tests in `test/loop/steering/admission_checks_the_exchange_test.dart` for turn-steering → "Admission checks the exchange" (3 rows: Same key, other request at the queue head; Admission queued behind a refused attachment; Admission waiting for write-gate credit); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.40 Implement "Admission checks the exchange"; verify `dart test test/loop/steering/admission_checks_the_exchange_test.dart` passes and flip its 3 rows to green.
- [x] 6.41 Write failing tests in `test/loop/steering/steers_attached_only_when_the_request_fits_test.dart` for turn-steering → "Steers attached only when the request fits" (14 rows: Body limit; Steer admitted during a passing build; Steer admitted during a failing build; Steer admitted during a failing build before a follow-up; Build throws; Interrupt while the build throws; Build throws before a follow-up; Native safety ceiling; Calibration cap; Configured window; Next submit after a drop; Oversized head and a small steer; Calls still need a follow-up; Job changes between build and record); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.42 Implement "Steers attached only when the request fits"; verify `dart test test/loop/steering/steers_attached_only_when_the_request_fits_test.dart` passes and flip its 14 rows to green.
- [x] 6.43 Write failing tests in `test/loop/steering/cancellation_wins_over_a_steering_decision_test.dart` for turn-steering → "Cancellation wins over a steering decision" (4 rows: Interrupt during a failing build; Interrupt during a build before a follow-up; Interrupt during a failing build before a follow-up; Interrupt while rejection drops are written); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.44 Implement "Cancellation wins over a steering decision"; verify `dart test test/loop/steering/cancellation_wins_over_a_steering_decision_test.dart` passes and flip its 4 rows to green.
- [x] 6.45 Write failing tests in `test/loop/steering/steer_keeps_the_exchange_going_test.dart` for turn-steering → "Steer keeps the exchange going" (6 rows: Compaction expected but missing; Calibration usage missing; Collision at the end decision; Final answer with a queued steer; Steer just before the end decision; Step limit reached); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.46 Implement "Steer keeps the exchange going"; verify `dart test test/loop/steering/steer_keeps_the_exchange_going_test.dart` passes and flip its 6 rows to green.
- [x] 6.47 Write failing tests in `test/loop/steering/exchange_closed_to_steers_test.dart` for turn-steering → "Exchange closed to steers" (2 rows: Reservation open when a candidate is rejected; Steer just after the end decision); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.48 Implement "Exchange closed to steers"; verify `dart test test/loop/steering/exchange_closed_to_steers_test.dart` passes and flip its 2 rows to green.
- [x] 6.49 Write failing tests in `test/loop/steering/undelivered_steers_are_dropped_visibly_test.dart` for turn-steering → "Undelivered steers are dropped visibly" (2 rows: Interrupt before delivery; Interrupt while step-limit drops are written); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.50 Implement "Undelivered steers are dropped visibly"; verify `dart test test/loop/steering/undelivered_steers_are_dropped_visibly_test.dart` passes and flip its 2 rows to green.
- [x] 6.51 Write failing tests in `test/loop/steering/steer_recovery_on_reopen_test.dart` for turn-steering → "Steer recovery on reopen" (6 rows: Torn step after a committed steer admission; Engine dies with a queued steer; Engine dies after attachment; Engine dies before the admission line is complete; Engine dies after the admission line but before its flush returned; Copied step in a fork); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.52 Implement "Steer recovery on reopen"; verify `dart test test/loop/steering/steer_recovery_on_reopen_test.dart` passes and flip its 6 rows to green.
- [x] 6.53 Write failing tests in `test/loop/steering/dropped_steers_stay_visible_until_dismissed_test.dart` for turn-steering → "Dropped steers stay visible until dismissed" (3 rows: Start fails before hello; Dismissed steer; Dismiss of another request); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.54 Implement "Dropped steers stay visible until dismissed"; verify `dart test test/loop/steering/dropped_steers_stay_visible_until_dismissed_test.dart` passes and flip its 3 rows to green.
- [x] 6.55 Write failing tests in `test/loop/steering/steers_and_rewind_test.dart` for turn-steering → "Steers and rewind" (1 row: Rewind past delivery); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.56 Implement "Steers and rewind"; verify `dart test test/loop/steering/steers_and_rewind_test.dart` passes and flip its row to green.
- [x] 6.57 Write failing tests in `test/loop/exchanges_and_steps_test.dart` for agent-loop → "Exchanges and steps" (9 rows: Interrupt after the end record is queued; Prompt while an exchange runs; Duplicate submit while its exchange runs; Steer queued when the model answers; Steer queued at a native-compaction stop; Tool round at the step limit; Tool round at a native-compaction stop; Native-compaction stop on the last allowed step; Calibration step with a new boundary and a tool call); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.58 Implement "Exchanges and steps"; verify `dart test test/loop/exchanges_and_steps_test.dart` passes and flip its 9 rows to green.
- [x] 6.59 Write failing tests in `test/loop/requests_rebuilt_from_the_tree_test.dart` for agent-loop → "Requests rebuilt from the tree" (5 rows: Session from before this change; Legacy session resumed under another model; Reasoning from another model, no boundary; Reasoning from another model after an instruction change; Steer on a cancelled step); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.60 Implement "Requests rebuilt from the tree"; verify `dart test test/loop/requests_rebuilt_from_the_tree_test.dart` passes and flip its 5 rows to green.
- [x] 6.61 Write failing tests in `test/loop/interrupt_test.dart` for agent-loop → "Interrupt" (1 row: Interrupt while the end record flushes); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.62 Implement "Interrupt"; verify `dart test test/loop/interrupt_test.dart` passes and flip its row to green.
- [x] 6.63 Write failing tests in `test/loop/step_limit_test.dart` for agent-loop → "Step limit" (3 rows: Runaway loop; Native-compaction stop on the 200th step; Retry on the last allowed step); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.64 Implement "Step limit"; verify `dart test test/loop/step_limit_test.dart` passes and flip its 3 rows to green.
- [x] 6.65 Write failing tests in `test/rpc/steer_command_test.dart` for engine-rpc → "Steer command" (4 rows: Steer reply; Steer for an exchange that stopped; Admission refused by a closed writer; Over-long steer line); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.66 Implement "Steer command"; verify `dart test test/rpc/steer_command_test.dart` passes and flip its 4 rows to green.
- [x] 6.67 Write failing tests in `test/rpc/steer_replies_test.dart` for engine-rpc → "Steer replies" (1 row: Known id after its exchange ended); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.68 Implement "Steer replies"; verify `dart test test/rpc/steer_replies_test.dart` passes and flip its row to green.
- [x] 6.69 Write failing tests in `test/rpc/ready_for_the_next_submit_test.dart` for engine-rpc → "Ready for the next submit" (1 row: Submit right after completion); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.70 Implement "Ready for the next submit"; verify `dart test test/rpc/ready_for_the_next_submit_test.dart` passes and flip its row to green.
- [x] 6.71 Write failing tests in `test/rpc/steer_text_per_step_bounded_test.dart` for engine-rpc → "Steer text per step bounded" (2 rows: Two large steers; Attachment releases the steer byte allowance); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.72 Implement "Steer text per step bounded"; verify `dart test test/rpc/steer_text_per_step_bounded_test.dart` passes and flip its 2 rows to green.
- [x] 6.73 Write failing tests in `test/rpc/dismiss_command_test.dart` for engine-rpc → "Dismiss command" (4 rows: One id for two targets; Retry after a lost reply; Dismiss while a turn runs; Dismiss refused while an interrupt is outstanding); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 6.74 Implement "Dismiss command"; verify `dart test test/rpc/dismiss_command_test.dart` passes and flip its 4 rows to green.
- [x] 6.75 Re-run the existing tests of the 18 unchanged scenarios this group carries (Rewind removes later turn-anchored state, Invalid rewind target is rejected, Rewind survives replay, Duplicate after rewind is not re-executed, Simultaneous duplicate admissions, Request id collision, Recovery append fails, Prompt answered after one tool round, Tool output is the composed envelope, Resumed session, Instructions from the exchange's context, Boundary in a tool step, Incompatible boundary, Interrupt during a model stream, Interrupt while tools run, Interrupt while the step commits, Interrupt when idle, Normal exchange): `dart test test/loop/compaction_test.dart test/loop/context_test.dart test/loop/driver_test.dart test/loop/interrupt_test.dart test/loop/request_builder_test.dart test/session/requests_test.dart test/session/rewind_test.dart` stays green.

## 7. Engine: result reads, output and resync

- [x] 7.1 Write failing tests in `test/results/immutable_full_result_bytes_test.dart` for result-store → "Immutable full-result bytes" (1 row: Overlong line cut for an RPC read); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 7.2 Implement "Immutable full-result bytes"; verify `dart test test/results/immutable_full_result_bytes_test.dart` passes and flip its row to green.
- [x] 7.3 Write failing tests in `test/rpc/additive_v1_fields_in_hello_test.dart` for engine-rpc → "Additive v1 fields in hello" (2 rows: Hello fields; Line client ignores new fields); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 7.4 Implement "Additive v1 fields in hello"; verify `dart test test/rpc/additive_v1_fields_in_hello_test.dart` passes and flip its 2 rows to green.
- [x] 7.5 Write failing tests in `test/rpc/bounded_result_reads_test.dart` for engine-rpc → "Bounded result reads" (6 rows: Tail of a result; Interrupt during a long read; Client stops reading output; Too many reads; Handle not in the tree; Completed reads remain charged while output stalls); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 7.6 Implement "Bounded result reads"; verify `dart test test/rpc/bounded_result_reads_test.dart` passes and flip its 6 rows to green.
- [x] 7.7 Write failing tests in `test/rpc/asynchronous_output_pauses_command_reading_test.dart` for engine-rpc → "Asynchronous output pauses command reading" (3 rows: Asynchronous result crosses the reliable-output threshold; Output exactly at the threshold; Initial snapshot reservation at the threshold); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 7.8 Implement "Asynchronous output pauses command reading"; verify `dart test test/rpc/asynchronous_output_pauses_command_reading_test.dart` passes and flip its 3 rows to green.
- [x] 7.9 Write failing tests in `test/rpc/output_failure_stops_the_engine_test.dart` for engine-rpc → "Output failure stops the engine" (2 rows: Output failure while command reading is paused; Output failure while command reading is enabled); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 7.10 Implement "Output failure stops the engine"; verify `dart test test/rpc/output_failure_stops_the_engine_test.dart` passes and flip its 2 rows to green.
- [x] 7.11 Write failing tests in `test/rpc/engine_exit_skips_its_failed_output_test.dart` for engine-rpc → "Engine exit skips its failed output" (3 rows: Final RPC flush fails after input EOF; Startup failure output fails; Clean RPC exit keeps its final flush); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 7.12 Implement "Engine exit skips its failed output"; verify `dart test test/rpc/engine_exit_skips_its_failed_output_test.dart` passes and flip its 3 rows to green.
- [x] 7.13 Write failing tests in `test/rpc/failed_result_read_is_addressed_test.dart` for engine-rpc → "Failed result read is addressed" (2 rows: File read fails after dispatch; File failure after the timeout); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 7.14 Implement "Failed result read is addressed"; verify `dart test test/rpc/failed_result_read_is_addressed_test.dart` passes and flip its 2 rows to green.
- [x] 7.15 Write failing tests in `test/rpc/result_read_deadline_test.dart` for engine-rpc → "Result read deadline" (3 rows: Read stalls past the deadline; Late completion after the timeout; Four stalled reads and another request); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 7.16 Implement "Result read deadline"; verify `dart test test/rpc/result_read_deadline_test.dart` passes and flip its 3 rows to green.
- [x] 7.17 Write failing tests in `test/rpc/empty_result_pages_test.dart` for engine-rpc → "Empty result pages" (2 rows: Start past the end; Empty result); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 7.18 Implement "Empty result pages"; verify `dart test test/rpc/empty_result_pages_test.dart` passes and flip its 2 rows to green.
- [x] 7.19 Write failing tests in `test/rpc/result_replies_correlated_by_id_test.dart` for engine-rpc → "Result replies correlated by id" (4 rows: Same range on different handles; Longest accepted id; Overlong id; Two reads ending at the same line); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 7.20 Implement "Result replies correlated by id"; verify `dart test test/rpc/result_replies_correlated_by_id_test.dart` passes and flip its 4 rows to green.
- [x] 7.21 Write failing tests in `test/rpc/fixed_reply_destinations_test.dart` for engine-rpc → "Fixed reply destinations" (2 rows: Selection refused by destination; Interrupt failure addressed); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 7.22 Implement "Fixed reply destinations"; verify `dart test test/rpc/fixed_reply_destinations_test.dart` passes and flip its 2 rows to green.
- [x] 7.23 Write failing tests in `test/rpc/result_ids_in_use_test.dart` for engine-rpc → "Result ids in use" (3 rows: Fixed destination as a result id; Result id equal to a running submit; Id reused while a read runs); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 7.24 Implement "Result ids in use"; verify `dart test test/rpc/result_ids_in_use_test.dart` passes and flip its 3 rows to green.
- [x] 7.25 Write failing tests in `test/rpc/result_id_checked_before_capacity_test.dart` for engine-rpc → "Result id checked before capacity" (3 rows: Reused id while every slot is held; Reused id of a timed-out read; Fresh id after a timeout); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 7.26 Implement "Result id checked before capacity"; verify `dart test test/rpc/result_id_checked_before_capacity_test.dart` passes and flip its 3 rows to green.
- [x] 7.27 Write failing tests in `test/rpc/result_read_limits_test.dart` for engine-rpc → "Result read limits" (5 rows: Tail longer than the result; Byte cap; Escaping counts; Empty result; Clamped tail exceeds one reply); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 7.28 Implement "Result read limits"; verify `dart test test/rpc/result_read_limits_test.dart` passes and flip its 5 rows to green.
- [x] 7.29 Write failing tests in `test/rpc/result_reader_memory_test.dart` for engine-rpc → "Result reader memory" (1 row: Line far over the cap); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 7.30 Implement "Result reader memory"; verify `dart test test/rpc/result_reader_memory_test.dart` passes and flip its row to green.
- [x] 7.31 Write failing tests in `test/rpc/result_line_decoding_test.dart` for engine-rpc → "Result line decoding" (5 rows: Malformed bytes between valid lines; Character across the cut; CRLF split across chunks; Standalone CR kept; Character across a chunk boundary); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 7.32 Implement "Result line decoding"; verify `dart test test/rpc/result_line_decoding_test.dart` passes and flip its 5 rows to green.
- [x] 7.33 Write failing tests in `test/rpc/result_read_ranges_and_long_lines_test.dart` for engine-rpc → "Result read ranges and long lines" (5 rows: Overlong line; Line much larger than the cap; Invalid range; Start past the end; Invalid range on an empty result); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 7.34 Implement "Result read ranges and long lines"; verify `dart test test/rpc/result_read_ranges_and_long_lines_test.dart` passes and flip its 5 rows to green.
- [x] 7.35 Write failing tests in `test/rpc/result_reads_at_shutdown_test.dart` for engine-rpc → "Result reads at shutdown" (3 rows: Shutdown during a read; End of input with a file gate that never opens; Fatal shutdown after a read timed out); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 7.36 Implement "Result reads at shutdown"; verify `dart test test/rpc/result_reads_at_shutdown_test.dart` passes and flip its 3 rows to green.
- [x] 7.37 Write failing tests in `test/rpc/reply_destinations_never_shared_test.dart` for engine-rpc → "Reply destinations never shared" (2 rows: Steer named after an outstanding interrupt; Status of a recorded request named interrupt); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 7.38 Implement "Reply destinations never shared"; verify `dart test test/rpc/reply_destinations_never_shared_test.dart` passes and flip its 2 rows to green.
- [x] 7.39 Write failing tests in `test/rpc/signals_and_client_loss_test.dart` for engine-rpc → "Signals and client loss" (2 rows: Client exits mid-exchange; Output failure after input EOF); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 7.40 Implement "Signals and client loss"; verify `dart test test/rpc/signals_and_client_loss_test.dart` passes and flip its 2 rows to green.
- [x] 7.41 Write failing tests in `test/rpc/materialization_then_ordered_updates_test.dart` for engine-rpc → "Materialization then ordered updates" (9 rows: Client tree matches the engine; Shutdown commits after update publication stops; Shutdown after the attachment decision; Commit before initial snapshot materialization; Rewind committed; Rewind crosses the droppable limit; Rewind while a resync is pending; Offsets after resume; Torn tail followed by request recovery); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 7.42 Implement "Materialization then ordered updates"; verify `dart test test/rpc/materialization_then_ordered_updates_test.dart` passes and flip its 9 rows to green.
- [x] 7.43 Write failing tests in `test/rpc/resync_of_a_slow_client_test.dart` for engine-rpc → "Resync of a slow client" (9 rows: Client stops reading; Stalled reader below the droppable threshold; Mixed droppable backlog crosses the limit; Repeated overflow while stalled; Commands while output is stalled; Client keeps up; Droppable overflow despite a prompt reader; Prompt reader during rewind; Second rewind before the first resync is consumed); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 7.44 Implement "Resync of a slow client"; verify `dart test test/rpc/resync_of_a_slow_client_test.dart` passes and flip its 9 rows to green.
- [x] 7.45 Write failing tests in `test/rpc/interrupt_answer_and_status_test.dart` for engine-rpc → "Interrupt, answer and status" (3 rows: Interrupt during the end record's flush; Interrupt during the request completion's flush; Status after an interrupt before the end record); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 7.46 Implement "Interrupt, answer and status"; verify `dart test test/rpc/interrupt_answer_and_status_test.dart` passes and flip its 3 rows to green.
- [x] 7.47 Re-run the existing tests of the 7 unchanged scenarios this group carries (Large result stored whole, Producer fails after emitting output, Storage fails during write, Ctrl-C reaches the engine, Status after a crash, Unknown request, Wrong answer): `dart test test/results/result_store_test.dart test/rpc/process_test.dart test/rpc/server_test.dart` stays green.

## 8. Line client and CLI default

- [x] 8.1 Write failing tests in `test/client/client_over_the_engine_process_test.dart` for line-client → "Client over the engine process" (2 rows that need the new `--line` flag: Start; Engine cannot start); run that file alone and confirm each fails for the missing behaviour, not a setup error. In the same step, write the failing test in `test/client/native_windows_and_linux_test.dart` for line-client → "Native Windows and Linux" → Windows console, whose only change is `--line` (the rest is covered by `test/client/process_test.dart`). Add the third row of the first file, Piped input selects the line client, as a characterization test: piped input already runs the line client (`test/client/process_test.dart`), so it must pass before 8.2 and keep passing after it.
- [x] 8.2 Implement the `--line` flag of "Client over the engine process"; the line client stays the only client until 10.2, which adds terminal detection and makes the fullscreen client the default. Verify `dart test test/client/client_over_the_engine_process_test.dart test/client/native_windows_and_linux_test.dart` passes and flip their 4 rows to green.
- [x] 8.3 Write a characterization test in `test/client/answering_prompts_test.dart` for line-client → "Answering prompts" → Late refusal after a withdrawal. The behaviour is an existing, deliberately unrepaired gap (C73) and the line client does not change: the test must pass against the current code with no change to `lib/src/client/`. Verify: the file passes alone; flip its row to green.
- [x] 8.4 Write a characterization test in `test/client/ctrl_c_test.dart` for line-client → "Ctrl-C" → Interrupt across exchanges. The behaviour is an existing, deliberately unrepaired gap (C125) and the line client does not change: the test must pass against the current code with no change to `lib/src/client/`. Verify: the file passes alone; flip its row to green.
- [x] 8.5 Re-run the existing tests of the 9 unchanged scenarios this group carries (Non-terminal input, Allow a command, Two permission prompts, Refused answer keeps the active prompt, Withdrawal advances the queue, Invalid choice, Interrupt a running exchange, Engine stuck on exit, Engine ending its agents on exit): `dart test test/client/client_test.dart test/client/process_test.dart` stays green.

## 9. Client: composer, draft and history

- [x] 9.1 Write failing tests in `test/tui/input/draft_size_bound_test.dart` for terminal-input → "Draft size bound" (2 rows: Paste past the draft bound; Steer over the line limit); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 9.2 Implement "Draft size bound"; verify `dart test test/tui/input/draft_size_bound_test.dart` passes and flip its 2 rows to green.
- [x] 9.3 Write failing tests in `test/tui/input/oversized_automatic_dispatch_test.dart` for terminal-input → "Oversized automatic dispatch" (1 row: Deferred queue too large); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 9.4 Implement "Oversized automatic dispatch"; verify `dart test test/tui/input/oversized_automatic_dispatch_test.dart` passes and flip its row to green.
- [x] 9.5 Write failing tests in `test/tui/input/composer_submit_and_newline_keys_test.dart` for terminal-input → "Composer submit and newline keys" (6 rows: Multi-line typed draft; Ctrl+J where Shift+Enter is not reported; Newline hint on an unidentified terminal; Newline hint from the qualification table; Paste never submits; Empty draft); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 9.6 Implement "Composer submit and newline keys"; verify `dart test test/tui/input/composer_submit_and_newline_keys_test.dart` passes and flip its 6 rows to green.
- [x] 9.7 Write failing tests in `test/tui/input/large_paste_chip_test.dart` for terminal-input → "Large paste chip" (4 rows: Chip expands at submit; Submit over the line limit; Oversized chip expanded and cut; Deleting a chip); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 9.8 Implement "Large paste chip"; verify `dart test test/tui/input/large_paste_chip_test.dart` passes and flip its 4 rows to green.
- [x] 9.9 Write failing tests in `test/tui/input/recalled_commands_shadowed_by_client_commands_test.dart` for terminal-input → "Recalled commands shadowed by client commands" (4 rows: Recalled workspace quit; Cleared and restored workspace quit; Help in a fresh session; Recalled workspace effort); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 9.10 Implement "Recalled commands shadowed by client commands"; verify `dart test test/tui/input/recalled_commands_shadowed_by_client_commands_test.dart` passes and flip its 4 rows to green.
- [x] 9.11 Write failing tests in `test/tui/input/draft_editing_and_history_test.dart` for terminal-input → "Draft editing and history" (6 rows: Recall history; Same text submitted twice; Prompt removed by a rewind; Text returned between clear and restore; Restore a cleared draft; History from a resumed session); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 9.12 Implement "Draft editing and history"; verify `dart test test/tui/input/draft_editing_and_history_test.dart` passes and flip its 6 rows to green.
- [x] 9.13 Write failing tests in `test/tui/input/history_traversal_test.dart` for terminal-input → "History traversal" (1 row: Edited recall ends traversal); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 9.14 Implement "History traversal"; verify `dart test test/tui/input/history_traversal_test.dart` passes and flip its row to green.
- [x] 9.15 Write failing tests in `test/tui/input/recall_from_the_current_projection_test.dart` for terminal-input → "Recall from the current projection" (1 row: Exchange before its admission reply); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 9.16 Implement "Recall from the current projection"; verify `dart test test/tui/input/recall_from_the_current_projection_test.dart` passes and flip its row to green.
- [x] 9.17 Write failing tests in `test/tui/input/pending_submits_recalled_as_sent_test.dart` for terminal-input → "Pending submits recalled as sent" (2 rows: Pending escaped slash; Pending workspace command); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 9.18 Implement "Pending submits recalled as sent"; verify `dart test test/tui/input/pending_submits_recalled_as_sent_test.dart` passes and flip its 2 rows to green.
- [x] 9.19 Write failing tests in `test/tui/input/recall_within_the_editing_budget_test.dart` for terminal-input → "Recall within the editing budget" (10 rows: Pending submit too large to recall; Clearing twice; Typing after clearing a full draft; Recalling a literal slash prompt; Recalling a workspace command; Recalled arguments with leading indentation; Recalled arguments with a blank first line; Recalled arguments ending in a newline; Recalled arguments with trailing spaces; Recall over the budget); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 9.20 Implement "Recall within the editing budget"; verify `dart test test/tui/input/recall_within_the_editing_budget_test.dart` passes and flip its 10 rows to green.

## 10. Client: start, safe text and layout

- [x] 10.1 Write failing tests in `test/tui/client/fullscreen_client_start_test.dart` for terminal-client → "Fullscreen client start" (2 rows: Terminal start; Engine fails at start); run that file alone and confirm each fails for the missing behaviour, not a setup error. Add the third row, Output redirected, as a characterization test: until 10.2 every run is the line client, so it passes before 10.2 and must keep passing after it.
- [x] 10.2 Implement "Fullscreen client start", including the terminal detection that makes the fullscreen client the default when standard input and output are terminals and `--line` is absent; verify `dart test test/tui/client/fullscreen_client_start_test.dart` passes and flip its 3 rows to green.
- [x] 10.3 Write failing tests in `test/tui/client/terminal_safe_text_test.dart` for terminal-client → "Terminal-safe text" (3 rows: Escape sequence in tool output; Literal escape notation; Invalid surrogate); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 10.4 Implement "Terminal-safe text"; verify `dart test test/tui/client/terminal_safe_text_test.dart` passes and flip its 3 rows to green.
- [x] 10.5 Write failing tests in `test/tui/client/tabs_in_safe_text_test.dart` for terminal-client → "Tabs in safe text" (1 row: Tab in an approval target); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 10.6 Implement "Tabs in safe text"; verify `dart test test/tui/client/tabs_in_safe_text_test.dart` passes and flip its row to green.
- [x] 10.7 Write failing tests in `test/tui/client/line_feeds_in_safe_text_test.dart` for terminal-client → "Line feeds in safe text" (1 row: Line feed in a target); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 10.8 Implement "Line feeds in safe text"; verify `dart test test/tui/client/line_feeds_in_safe_text_test.dart` passes and flip its row to green.
- [x] 10.9 Write failing tests in `test/tui/client/safe_text_in_the_exit_printout_test.dart` for terminal-client → "Safe text in the exit printout" (1 row: Literal escape in the printout); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 10.10 Implement "Safe text in the exit printout"; verify `dart test test/tui/client/safe_text_in_the_exit_printout_test.dart` passes and flip its row to green.
- [x] 10.11 Write failing tests in `test/tui/client/screen_layout_test.dart` for terminal-client → "Screen layout" (2 rows: Running turn; Small window); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 10.12 Implement "Screen layout"; verify `dart test test/tui/client/screen_layout_test.dart` passes and flip its 2 rows to green.
- [x] 10.13 Write failing tests in `test/tui/client/dock_limits_test.dart` for terminal-client → "Dock limits" (2 rows: Long target at the minimum size; Everything at once at the minimum size); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 10.14 Implement "Dock limits"; verify `dart test test/tui/client/dock_limits_test.dart` passes and flip its 2 rows to green.
- [x] 10.15 Write failing tests in `test/tui/client/dock_growth_order_test.dart` for terminal-client → "Dock growth order" (3 rows: Target gets the spare rows; Ten choices with a turn running and a queue; Ten choices at the minimum size); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 10.16 Implement "Dock growth order"; verify `dart test test/tui/client/dock_growth_order_test.dart` passes and flip its 3 rows to green.
- [x] 10.17 Write failing tests in `test/tui/client/minimum_window_test.dart` for terminal-client → "Minimum window" (1 row: Window too small); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 10.18 Implement "Minimum window"; verify `dart test test/tui/client/minimum_window_test.dart` passes and flip its row to green.
- [x] 10.19 Write failing tests in `test/tui/client/queue_and_composer_rows_test.dart` for terminal-client → "Queue and composer rows" (1 row: Many queued messages); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 10.20 Implement "Queue and composer rows"; verify `dart test test/tui/client/queue_and_composer_rows_test.dart` passes and flip its row to green.

## 11. Client: transcript, tool cards and result pages

- [x] 11.1 Read the renderer decision of task 3.11: build the transcript with the lazy list, or with the one-pass render object if G4 missed (D6).
- [x] 11.2 Write failing tests in `test/tui/client/transcript_from_the_tree_test.dart` for terminal-client → "Transcript from the tree" (4 rows: Step commits after streaming; Steer block; Resync mid-stream; Rewind); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 11.3 Implement "Transcript from the tree"; verify `dart test test/tui/client/transcript_from_the_tree_test.dart` passes and flip its 4 rows to green.
- [x] 11.4 Write failing tests in `test/tui/client/tool_cards_test.dart` for terminal-client → "Tool cards" (3 rows: Folded bash card; Running card; Card from a snapshot); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 11.5 Implement "Tool cards"; verify `dart test test/tui/client/tool_cards_test.dart` passes and flip its 3 rows to green.
- [x] 11.6 Write failing tests in `test/tui/client/folded_tail_across_replies_test.dart` for terminal-client → "Folded tail across replies" (3 rows: Four large lines; Oversized first tail line; Recovery after a partly committed tail); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 11.7 Implement "Folded tail across replies"; verify `dart test test/tui/client/folded_tail_across_replies_test.dart` passes and flip its 3 rows to green.
- [x] 11.8 Write failing tests in `test/tui/client/visible_result_pages_pinned_test.dart` for terminal-client → "Visible result pages pinned" (12 rows: Cache saturated by the viewport; Replies out of order before a frame; Slow head unit; Credits held when a new card scrolls in; Continuation orphaned by a view change; More than 64 units fit; Warm cache after scrolling up; Identical output scrolled in; Shared unit with a staged reply scrolled to the head; Old continuation arriving after the replacement first reply; Later reply first; Blank lines scrolled); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 11.9 Implement "Visible result pages pinned"; verify `dart test test/tui/client/visible_result_pages_pinned_test.dart` passes and flip its 12 rows to green.
- [x] 11.10 Write failing tests in `test/tui/client/pages_larger_than_the_cache_test.dart` for terminal-client → "Pages larger than the cache" (8 rows: Page of DEL lines with a cold cache; Scrolling inside the large page; Scroll while a read from the moved start is in flight; Large page shown by two cards; Move inside the triggering reply; First visible line does not fit; Start moves inside an obsolete read; Start moves past an obsolete read); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 11.11 Implement "Pages larger than the cache"; verify `dart test test/tui/client/pages_larger_than_the_cache_test.dart` passes and flip its 8 rows to green.
- [x] 11.12 Write failing tests in `test/tui/client/reads_never_overlap_across_units_test.dart` for terminal-client → "Reads never overlap across units" (5 rows: Unfold while the tail read is held; Fold while the page read is held; Fold to a tail that straddles a held page read; Fold while a page read covers the tail's end; Fold while every credit is held); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 11.13 Implement "Reads never overlap across units"; verify `dart test test/tui/client/reads_never_overlap_across_units_test.dart` passes and flip its 5 rows to green.
- [x] 11.14 Write failing tests in `test/tui/client/admission_after_a_start_move_test.dart` for terminal-client → "Admission after a start move" (5 rows: Busy retry, trim, then a start move; Orphan discarded before the start move; Orphan still in flight across the start move; Cancelled busy retry, then a start move; Recovery reply arrives after the busy deadline); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 11.15 Implement "Admission after a start move"; verify `dart test test/tui/client/admission_after_a_start_move_test.dart` passes and flip its 5 rows to green.
- [x] 11.16 Write failing tests in `test/tui/client/busy_retry_admission_test.dart` for terminal-client → "Busy retry admission" (4 rows: Earlier unit retried after later units fill the cache; Retry removes a whole later unit; Retried tail split across four replies; Same retried tail in one reply); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 11.17 Implement "Busy retry admission"; verify `dart test test/tui/client/busy_retry_admission_test.dart` passes and flip its 4 rows to green.
- [x] 11.18 Write failing tests in `test/tui/client/busy_continuation_recovery_test.dart` for terminal-client → "Busy continuation recovery" (6 rows: Busy continuation of an unfolded page; Busy continuation of a folded tail; Busy continuation behind an earlier unit; Retry cancelled after its prefix is trimmed; Busy continuation does not hold back later units; Trimmed tail recovered before the busy deadline); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 11.19 Implement "Busy continuation recovery"; verify `dart test test/tui/client/busy_continuation_recovery_test.dart` passes and flip its 6 rows to green.
- [x] 11.20 Write failing tests in `test/tui/client/busy_recovery_from_the_admission_start_test.dart` for terminal-client → "Busy recovery from the admission start" (1 row: Admission start moves inside a refused continuation); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 11.21 Implement "Busy recovery from the admission start"; verify `dart test test/tui/client/busy_recovery_from_the_admission_start_test.dart` passes and flip its row to green.
- [x] 11.22 Write failing tests in `test/tui/client/retries_end_at_a_view_change_test.dart` for terminal-client → "Retries end at a view change" (3 rows: Scroll drops a staged predecessor before the retry; Busy retry dropped after a partly committed tail; Busy retry dropped with no prefix kept); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 11.23 Implement "Retries end at a view change"; verify `dart test test/tui/client/retries_end_at_a_view_change_test.dart` passes and flip its 3 rows to green.
- [x] 11.24 Write failing tests in `test/tui/client/refusal_deadlines_survive_fold_changes_test.dart` for terminal-client → "Refusal deadlines survive fold changes" (2 rows: Fold during page backoff; Unfold during tail backoff); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 11.25 Implement "Refusal deadlines survive fold changes"; verify `dart test test/tui/client/refusal_deadlines_survive_fold_changes_test.dart` passes and flip its 2 rows to green.
- [x] 11.26 Write failing tests in `test/tui/client/late_refusal_of_an_obsolete_read_test.dart` for terminal-client → "Late refusal of an obsolete read" (4 rows: Page refusal arrives after folding; Tail refusal arrives after unfolding; Orphan refusal arrives after the start move; Late refusal after a staged predecessor is dropped by scrolling); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 11.27 Implement "Late refusal of an obsolete read"; verify `dart test test/tui/client/late_refusal_of_an_obsolete_read_test.dart` passes and flip its 4 rows to green.
- [x] 11.28 Write failing tests in `test/tui/client/read_orphaned_by_same_view_trimming_test.dart` for terminal-client → "Read orphaned by same-view trimming" (2 rows: Retry in flight when its prefix is trimmed; Ordinary continuation in flight when its prefix is trimmed); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 11.29 Implement "Read orphaned by same-view trimming"; verify `dart test test/tui/client/read_orphaned_by_same_view_trimming_test.dart` passes and flip its 2 rows to green.
- [x] 11.30 Write failing tests in `test/tui/client/card_output_reads_test.dart` for terminal-client → "Card output reads" (8 rows: Result read fails; Result read completes after a resync; Result read completes after a resync removed its card; Wrapped lines evicted with their page; Eviction above the view; Overlong line; Call without a result; Failed head read releases staged replies); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 11.31 Implement "Card output reads"; verify `dart test test/tui/client/card_output_reads_test.dart` passes and flip its 8 rows to green.
- [x] 11.32 Write failing tests in `test/tui/client/failed_read_settlement_test.dart` for terminal-client → "Failed read settlement" (4 rows: Stalled head read with three staged successes; Busy refusal while reads are stalled; Repeated view changes before the backoff ends; Busy deadline while all credits are held); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 11.33 Implement "Failed read settlement"; verify `dart test test/tui/client/failed_read_settlement_test.dart` passes and flip its 4 rows to green.
- [x] 11.34 Write failing tests in `test/tui/client/failed_continuation_settlement_test.dart` for terminal-client → "Failed continuation settlement" (2 rows: Continuation fails behind an outstanding unit; Same failure after the earlier unit committed); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 11.35 Implement "Failed continuation settlement"; verify `dart test test/tui/client/failed_continuation_settlement_test.dart` passes and flip its 2 rows to green.
- [x] 11.36 Write failing tests in `test/tui/client/staged_replies_of_a_failed_unit_admitted_test.dart` for terminal-client → "Staged replies of a failed unit admitted" (2 rows: Failed unit's staged lines exceed the cache; Same overflow when the failure arrives after A); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 11.37 Implement "Staged replies of a failed unit admitted"; verify `dart test test/tui/client/staged_replies_of_a_failed_unit_admitted_test.dart` passes and flip its 2 rows to green.
- [x] 11.38 Write failing tests in `test/tui/client/card_reads_around_the_view_test.dart` for terminal-client → "Card reads around the view" (1 row: Large resumed session); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 11.39 Implement "Card reads around the view"; verify `dart test test/tui/client/card_reads_around_the_view_test.dart` passes and flip its row to green.

## 12. Client: scrolling and search

- [x] 12.1 Write failing tests in `test/tui/client/app_owned_scrolling_test.dart` for terminal-client → "App-owned scrolling" (4 rows: Output while scrolled up; Resize while scrolled; Resize inside a block larger than one slice; Resizes in a row); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 12.2 Implement "App-owned scrolling"; verify `dart test test/tui/client/app_owned_scrolling_test.dart` passes and flip its 4 rows to green.
- [x] 12.3 Write failing tests in `test/tui/client/bounded_work_in_a_visible_frame_test.dart` for terminal-client → "Bounded work in a visible frame" (2 rows: Combining marks in one cluster; Width change over many tiny blocks); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 12.4 Implement "Bounded work in a visible frame"; verify `dart test test/tui/client/bounded_work_in_a_visible_frame_test.dart` passes and flip its 2 rows to green.
- [x] 12.5 Write failing tests in `test/tui/client/transcript_search_and_copy_test.dart` for terminal-client → "Transcript search and copy" (1 row: Search); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 12.6 Implement "Transcript search and copy"; verify `dart test test/tui/client/transcript_search_and_copy_test.dart` passes and flip its row to green.
- [x] 12.7 Write failing tests in `test/tui/client/search_work_per_frame_test.dart` for terminal-client → "Search work per frame" (4 rows: Query changes during a scan; Search in one large block; Many tiny blocks with no match; Query changes during a many-block scan); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 12.8 Implement "Search work per frame"; verify `dart test test/tui/client/search_work_per_frame_test.dart` passes and flip its 4 rows to green.
- [x] 12.9 Write failing tests in `test/tui/client/what_search_covers_test.dart` for terminal-client → "What search covers" (1 row: Match only in card output); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 12.10 Implement "What search covers"; verify `dart test test/tui/client/what_search_covers_test.dart` passes and flip its row to green.
- [x] 12.11 Write failing tests in `test/tui/client/search_follows_the_transcript_test.dart` for terminal-client → "Search follows the transcript" (6 rows: Streamed match gone at commit; Rewind removes the selected match; Text appended during a search; Saturated search loses matches; Earlier block changes before the frontier; Earlier replacement exceeds the cap); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 12.12 Implement "Search follows the transcript"; verify `dart test test/tui/client/search_follows_the_transcript_test.dart` passes and flip its 6 rows to green.
- [x] 12.13 Write failing tests in `test/tui/client/search_frontier_block_changed_test.dart` for terminal-client → "Search frontier block changed" (3 rows: Frontier block replaced by shorter text; Frontier block removed; Replacement block saturates the search); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 12.14 Implement "Search frontier block changed"; verify `dart test test/tui/client/search_frontier_block_changed_test.dart` passes and flip its 3 rows to green.
- [x] 12.15 Write failing tests in `test/tui/client/search_query_size_test.dart` for terminal-client → "Search query size" (3 rows: Multibyte match across a slice boundary; Multibyte match at the end of the transcript; Longest query with both boundary adjustments); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 12.16 Implement "Search query size"; verify `dart test test/tui/client/search_query_size_test.dart` passes and flip its 3 rows to green.

## 13. Client: copy and clipboard routes

- [x] 13.1 Before the first clipboard task: confirm that evidence/g2-chords.json lists A6, A7 and A8 as not measured and that 19.5 and 19.6 hold their checks (moved from 3.4 by the owner, 2026-12-20), so the clipboard routes are built on them unverified until 19.6. A check disproved at 19.6 is design drift: stop and amend D15 under the drift rule.
- [x] 13.2 Write failing tests in `test/tui/client/clipboard_copies_test.dart` for terminal-client → "Clipboard copies" (4 rows: Copy unavailable; Clipboard helper hangs; Helper starts after the deadline; Helper never reads its input); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 13.3 Implement "Clipboard copies"; verify `dart test test/tui/client/clipboard_copies_test.dart` passes and flip its 4 rows to green.
- [x] 13.4 Write failing tests in `test/tui/client/clipboard_copy_failures_test.dart` for terminal-client → "Clipboard copy failures" (6 rows: Helper fails to start; Broken input pipe while the helper runs; Input close fails after the helper exited; Helper exits with a nonzero status; Deadline passes while the payload is built; Input close still pending after a zero exit); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 13.5 Implement "Clipboard copy failures"; verify `dart test test/tui/client/clipboard_copy_failures_test.dart` passes and flip its 6 rows to green.
- [x] 13.6 Write failing tests in `test/tui/client/clipboard_copy_settles_once_test.dart` for terminal-client → "Clipboard copy settles once" (4 rows: Input close fails after a nonzero exit settled the copy; Killed helper outlives the deadline after an input failure; Kill after an input failure exits nonzero; Helper start times out and then fails); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 13.7 Implement "Clipboard copy settles once"; verify `dart test test/tui/client/clipboard_copy_settles_once_test.dart` passes and flip its 4 rows to green.
- [x] 13.8 Write failing tests in `test/tui/client/direct_clipboard_routes_test.dart` for terminal-client → "Direct clipboard routes" (7 rows: Windows copy succeeds; Windows clipboard call fails; OSC 52 write fails; OSC 52 copy refused before the write; Windows clipboard not released; Escaped Windows copy with failed release; Windows transfer and release both fail); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 13.9 Implement "Direct clipboard routes"; verify `dart test test/tui/client/direct_clipboard_routes_test.dart` passes and flip its 7 rows to green.
- [x] 13.10 Write failing tests in `test/tui/client/windows_clipboard_owner_window_test.dart` for terminal-client → "Windows clipboard owner window" (3 rows: Owner window passed to OpenClipboard; Owner window unavailable; Owner window destroyed after a failed open); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 13.11 Implement "Windows clipboard owner window"; verify `dart test test/tui/client/windows_clipboard_owner_window_test.dart` passes and flip its 3 rows to green.
- [x] 13.12 Write failing tests in `test/tui/client/windows_clipboard_release_unresolved_test.dart` for terminal-client → "Windows clipboard release unresolved" (3 rows: Fresh copy after a failed release; Fresh copy after a failed transfer and release; Later copy on another thread); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 13.13 Implement "Windows clipboard release unresolved"; verify `dart test test/tui/client/windows_clipboard_release_unresolved_test.dart` passes and flip its 3 rows to green.
- [x] 13.14 Write failing tests in `test/tui/client/partial_osc_52_write_recovery_test.dart` for terminal-client → "Partial OSC 52 write recovery" (2 rows: Partial OSC 52 write recovered; Partial OSC 52 write with failed recovery); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 13.15 Implement "Partial OSC 52 write recovery"; verify `dart test test/tui/client/partial_osc_52_write_recovery_test.dart` passes and flip its 2 rows to green.
- [x] 13.16 Write failing tests in `test/tui/client/stalled_osc_52_write_test.dart` for terminal-client → "Stalled OSC 52 write" (2 rows: OSC 52 write outstanding at the deadline; Stalled OSC 52 write fails late); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 13.17 Implement "Stalled OSC 52 write"; verify `dart test test/tui/client/stalled_osc_52_write_test.dart` passes and flip its 2 rows to green.
- [x] 13.18 Write failing tests in `test/tui/client/stalled_osc_52_recovery_write_test.dart` for terminal-client → "Stalled OSC 52 recovery write" (2 rows: Recovery write outstanding at the deadline; Recovery write fails after the deadline); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 13.19 Implement "Stalled OSC 52 recovery write"; verify `dart test test/tui/client/stalled_osc_52_recovery_write_test.dart` passes and flip its 2 rows to green.
- [x] 13.20 Write failing tests in `test/tui/client/copied_text_bounded_test.dart` for terminal-client → "Copied text bounded" (8 rows: Selection over the limit; Selection with an unloaded page; Waiting copy after a resync; Selection over many short blocks; Resync while the helper starts; Resync after the handoff; Over the OSC 52 limit; Streamed text committed during a copy); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 13.21 Implement "Copied text bounded"; verify `dart test test/tui/client/copied_text_bounded_test.dart` passes and flip its 8 rows to green.
- [x] 13.22 Write failing tests in `test/tui/client/clipboard_text_representation_test.dart` for terminal-client → "Clipboard text representation" (5 rows: Embedded NUL on Windows; Literal marker text beside a real control character; Tab in a tool argument; Line feed in a tool argument; Selection ending inside an expanded tab); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 13.23 Implement "Clipboard text representation"; verify `dart test test/tui/client/clipboard_text_representation_test.dart` passes and flip its 5 rows to green.
- [x] 13.24 Write failing tests in `test/tui/client/clipboard_helper_owned_until_exit_test.dart` for terminal-client → "Clipboard helper owned until exit" (2 rows: Kill fails, helper exits later; Timed-out helper slow to exit); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 13.25 Implement "Clipboard helper owned until exit"; verify `dart test test/tui/client/clipboard_helper_owned_until_exit_test.dart` passes and flip its 2 rows to green.
- [x] 13.26 Write failing tests in `test/tui/client/clipboard_provider_outlives_the_helper_test.dart` for terminal-client → "Clipboard provider outlives the helper" (3 rows: Next helper waits for the launched process; Copy after a helper killed past the handoff; Helper route not qualified); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 13.27 Implement "Clipboard provider outlives the helper"; verify `dart test test/tui/client/clipboard_provider_outlives_the_helper_test.dart` passes and flip its 3 rows to green.
- [x] 13.28 Write failing tests in `test/tui/client/clipboard_start_at_shutdown_test.dart` for terminal-client → "Clipboard start at shutdown" (3 rows: Shutdown during a slow start; Helper start completes after the guard; Helper appears during the shutdown guard and does not exit); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 13.29 Implement "Clipboard start at shutdown"; verify `dart test test/tui/client/clipboard_start_at_shutdown_test.dart` passes and flip its 3 rows to green.

## 14. Client: Esc, Ctrl+C, approval dock and answers

- [x] 14.1 Write failing tests in `test/tui/client/replies_matched_by_kind_test.dart` for terminal-client → "Replies matched by kind" (6 rows: Refused grant answer during reads; Accepted answer during reads; Refused selection during reads; Interrupt failure; Generated read ids; Dismiss id never a command name); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 14.2 Implement "Replies matched by kind"; verify `dart test test/tui/client/replies_matched_by_kind_test.dart` passes and flip its 6 rows to green.
- [x] 14.3 Write failing tests in `test/tui/client/one_answer_slot_test.dart` for terminal-client → "One answer slot" (1 row: Prompt model removal keeps the slot); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 14.4 Implement "One answer slot"; verify `dart test test/tui/client/one_answer_slot_test.dart` passes and flip its row to green.
- [x] 14.5 Write failing tests in `test/tui/client/answer_slot_outlives_a_withdrawn_prompt_test.dart` for terminal-client → "Answer slot outlives a withdrawn prompt" (5 rows: Withdrawn after answering; Entering the editor while waiting; Next prompt withdrawn while waiting; Resync while the slot is held; Exit while the slot is held); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 14.6 Implement "Answer slot outlives a withdrawn prompt"; verify `dart test test/tui/client/answer_slot_outlives_a_withdrawn_prompt_test.dart` passes and flip its 5 rows to green.
- [x] 14.7 Write failing tests in `test/tui/client/layered_esc_test.dart` for terminal-client → "Layered Esc" (4 rows: Esc while the answer slot is held; Numbered deny while the answer slot is held; Overlay over a running turn; Permission prompt open); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 14.8 Implement "Layered Esc"; verify `dart test test/tui/client/layered_esc_test.dart` passes and flip its 4 rows to green.
- [x] 14.9 Write failing tests in `test/tui/client/one_interrupt_in_flight_test.dart` for terminal-client → "One interrupt in flight" (3 rows: Repeated Esc; Esc then Ctrl+C; Delayed interrupt failure then a new exchange); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 14.10 Implement "One interrupt in flight"; verify `dart test test/tui/client/one_interrupt_in_flight_test.dart` passes and flip its 3 rows to green.
- [x] 14.11 Write failing tests in `test/tui/client/ctrl_plus_c_by_layer_test.dart` for terminal-client → "Ctrl+C by layer" (4 rows: Ctrl+C in the answer editor; Ctrl+C with a prompt open; Ctrl+C with a draft during a turn; Ctrl+C idle); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 14.12 Implement "Ctrl+C by layer"; verify `dart test test/tui/client/ctrl_plus_c_by_layer_test.dart` passes and flip its 4 rows to green.
- [x] 14.13 Write failing tests in `test/tui/client/esc_on_a_question_test.dart` for terminal-client → "Esc on a question" (1 row: Question open); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 14.14 Implement "Esc on a question"; verify `dart test test/tui/client/esc_on_a_question_test.dart` passes and flip its row to green.
- [x] 14.15 Write failing tests in `test/tui/client/approval_prompt_in_the_dock_test.dart` for terminal-client → "Approval prompt in the dock" (2 rows: Allow for this session with a prefix; Refused answer); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 14.16 Implement "Approval prompt in the dock"; verify `dart test test/tui/client/approval_prompt_in_the_dock_test.dart` passes and flip its 2 rows to green.
- [x] 14.17 Write failing tests in `test/tui/client/prompt_arming_test.dart` for terminal-client → "Prompt arming" (4 rows: Arming delay; Key read before the prompt was drawn; Second prompt; Overlay over the prompt); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 14.18 Implement "Prompt arming"; verify `dart test test/tui/client/prompt_arming_test.dart` passes and flip its 4 rows to green.
- [x] 14.19 Write failing tests in `test/tui/client/arming_evidence_from_the_reader_test.dart` for terminal-client → "Arming evidence from the reader" (11 rows: Overlay opened over a prompt; Main isolate stalled when Enter arrives; Key split across reads at the boundary; Key acquired before the overlay closed; Long idle with frame activity; Enter in the last batch before the handoff fills; Enter waiting in the terminal during a stall; Enter deep in a backlog; Held ESC across the arming boundary; Held ESC across an overlay epoch; Esc timeout after the cutoff); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 14.20 Implement "Arming evidence from the reader"; verify `dart test test/tui/client/arming_evidence_from_the_reader_test.dart` passes and flip its 11 rows to green.
- [x] 14.21 Write failing tests in `test/tui/client/inspection_before_allowing_a_long_target_test.dart` for terminal-client → "Inspection before allowing a long target" (6 rows: Detail view closed before it was drawn; Detail view drawn, then allow; Target longer than the detail view, closed early; Target longer than the detail view, scrolled through; Target revised after inspection; Deny without inspection); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 14.22 Implement "Inspection before allowing a long target"; verify `dart test test/tui/client/inspection_before_allowing_a_long_target_test.dart` passes and flip its 6 rows to green.
- [x] 14.23 Write failing tests in `test/tui/client/full_grant_table_beside_the_scope_test.dart` for terminal-client → "Full grant table beside the scope" (2 rows: Command prefix with a full table at the minimum size; File grant with a full table at the minimum size); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 14.24 Implement "Full grant table beside the scope"; verify `dart test test/tui/client/full_grant_table_beside_the_scope_test.dart` passes and flip its 2 rows to green.
- [x] 14.25 Write failing tests in `test/tui/client/compact_session_scope_test.dart` for terminal-client → "Compact session scope" (2 rows: Huge prefix with a full table at the minimum size; Compact form too long at the minimum size); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 14.26 Implement "Compact session scope"; verify `dart test test/tui/client/compact_session_scope_test.dart` passes and flip its 2 rows to green.
- [x] 14.27 Write failing tests in `test/tui/client/session_scope_in_the_choice_row_test.dart` for terminal-client → "Session scope in the choice row" (4 rows: Directory scope disclosed; Exact grant at the minimum size; File grant at the minimum size; Prefix changed after inspection at the minimum size); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 14.28 Implement "Session scope in the choice row"; verify `dart test test/tui/client/session_scope_in_the_choice_row_test.dart` passes and flip its 4 rows to green.
- [x] 14.29 Write failing tests in `test/tui/client/allow_confirmed_as_shown_test.dart` for terminal-client → "Allow confirmed as shown" (3 rows: Prefix shortened and confirmed in one batch; Choice changed and confirmed in one batch; Digit for a choice not yet shown); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 14.30 Implement "Allow confirmed as shown"; verify `dart test test/tui/client/allow_confirmed_as_shown_test.dart` passes and flip its 3 rows to green.
- [x] 14.31 Write failing tests in `test/tui/client/grant_program_shown_test.dart` for terminal-client → "Grant program shown" (2 rows: Two installations of one program; Call without a working directory); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 14.32 Implement "Grant program shown"; verify `dart test test/tui/client/grant_program_shown_test.dart` passes and flip its 2 rows to green.
- [x] 14.33 Write failing tests in `test/tui/client/prompt_detail_and_free_text_answers_test.dart` for terminal-client → "Prompt detail and free-text answers" (1 row: Long input); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 14.34 Implement "Prompt detail and free-text answers"; verify `dart test test/tui/client/prompt_detail_and_free_text_answers_test.dart` passes and flip its row to green.
- [x] 14.35 Write failing tests in `test/tui/client/answer_allowance_test.dart` for terminal-client → "Answer allowance" (2 rows: Allowance boundary; Answering with a full budget); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 14.36 Implement "Answer allowance"; verify `dart test test/tui/client/answer_allowance_test.dart` passes and flip its 2 rows to green.
- [x] 14.37 Write failing tests in `test/tui/client/withdrawn_answer_discarded_test.dart` for terminal-client → "Withdrawn answer discarded" (1 row: Question withdrawn while typing); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 14.38 Implement "Withdrawn answer discarded"; verify `dart test test/tui/client/withdrawn_answer_discarded_test.dart` passes and flip its row to green.
- [x] 14.39 Write failing tests in `test/tui/client/typed_answers_test.dart` for terminal-client → "Typed answers" (4 rows: Free-text question over a draft; Choices and free text; Question withdrawn while typing; Oversized answer); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 14.40 Implement "Typed answers"; verify `dart test test/tui/client/typed_answers_test.dart` passes and flip its 4 rows to green.
- [x] 14.41 Write failing tests in `test/tui/client/answer_buffer_test.dart` for terminal-client → "Answer buffer" (2 rows: Near-full draft set aside; Steer returned while answering); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 14.42 Implement "Answer buffer"; verify `dart test test/tui/client/answer_buffer_test.dart` passes and flip its 2 rows to green.
- [x] 14.43 Write failing tests in `test/tui/client/interrupt_cancels_automatic_dispatch_test.dart` for terminal-client → "Interrupt cancels automatic dispatch" (4 rows: Interrupt while the end record flushes; Interrupt while the request completion flushes; Done learned from a snapshot after an interrupt; Interrupted completion during shutdown); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 14.44 Implement "Interrupt cancels automatic dispatch"; verify `dart test test/tui/client/interrupt_cancels_automatic_dispatch_test.dart` passes and flip its 4 rows to green.

## 15. Client: queue, steering and pending sends

- [x] 15.1 Write failing tests in `test/tui/client/queued_input_and_steering_test.dart` for terminal-client → "Queued input and steering" (4 rows: Queue sent after the turn; End found in a snapshot; End seen twice; Queue after an interrupt); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 15.2 Implement "Queued input and steering"; verify `dart test test/tui/client/queued_input_and_steering_test.dart` passes and flip its 4 rows to green.
- [x] 15.3 Write failing tests in `test/tui/client/enter_queues_until_the_submit_settles_test.dart` for terminal-client → "Enter queues until the submit settles" (3 rows: Enter after admission before the exchange update; Settled by a snapshot before the exchange shows; Snapshot after admission shows only the exchange end); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 15.4 Implement "Enter queues until the submit settles"; verify `dart test test/tui/client/enter_queues_until_the_submit_settles_test.dart` passes and flip its 3 rows to green.
- [x] 15.5 Write failing tests in `test/tui/client/watched_exchange_identity_test.dart` for terminal-client → "Watched exchange identity" (1 row: Exchange key reused after a rewind); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 15.6 Implement "Watched exchange identity"; verify `dart test test/tui/client/watched_exchange_identity_test.dart` passes and flip its row to green.
- [x] 15.7 Write failing tests in `test/tui/client/sends_checked_against_the_line_limit_test.dart` for terminal-client → "Sends checked against the line limit" (3 rows: Queue too large to send; Escaping makes the queue too large; Alt+M too large); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 15.8 Implement "Sends checked against the line limit"; verify `dart test test/tui/client/sends_checked_against_the_line_limit_test.dart` passes and flip its 3 rows to green.
- [x] 15.9 Write failing tests in `test/tui/client/commands_never_steer_test.dart` for terminal-client → "Commands never steer" (2 rows: Queued command cannot steer; Command cannot steer); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 15.10 Implement "Commands never steer"; verify `dart test test/tui/client/commands_never_steer_test.dart` passes and flip its 2 rows to green.
- [x] 15.11 Write failing tests in `test/tui/client/commands_sent_alone_test.dart` for terminal-client → "Commands sent alone" (10 rows: Client command with Alt+M; Client command with a queue; Alt+Up onto a nonempty draft; Alt+Up with a queued command; Alt+Up onto a command draft; Alt+Up onto an escaped slash draft; Text after a queued command; Command after queued text; Command alone in the queue; Escaped literal slash later); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 15.12 Implement "Commands sent alone"; verify `dart test test/tui/client/commands_sent_alone_test.dart` passes and flip its 10 rows to green.
- [x] 15.13 Write failing tests in `test/tui/client/returned_steer_text_stays_literal_test.dart` for terminal-client → "Returned steer text stays literal" (9 rows: Refused steer that reads like a command; Return at the exact budget limit; Enter on a command that fills the budget; Literal steer at the exact limit; Interrupt at the exact limit with a queued command; Deferred refusal at the exact limit; Deferred refusal into an empty draft at the limit; Admitted steer dropped at the exact limit; Restored ahead of a command draft); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 15.14 Implement "Returned steer text stays literal"; verify `dart test test/tui/client/returned_steer_text_stays_literal_test.dart` passes and flip its 9 rows to green.
- [x] 15.15 Write failing tests in `test/tui/client/returned_commands_never_take_arguments_test.dart` for terminal-client → "Returned commands never take arguments" (4 rows: Interrupted queue with a command; Refused command submit with a queue; Refused deferred dispatch of a command; Command returned into an empty draft); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 15.16 Implement "Returned commands never take arguments"; verify `dart test test/tui/client/returned_commands_never_take_arguments_test.dart` passes and flip its 4 rows to green.
- [x] 15.17 Write failing tests in `test/tui/client/steering_from_the_composer_test.dart` for terminal-client → "Steering from the composer" (6 rows: Alt+M while a queue waits is not a transfer; Alt+M while awaiting admission; Steer now; Steer refused; Two dropped steers; Steer dropped); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 15.18 Implement "Steering from the composer"; verify `dart test test/tui/client/steering_from_the_composer_test.dart` passes and flip its 6 rows to green.
- [x] 15.19 Write failing tests in `test/tui/client/returned_text_goes_to_the_draft_test.dart` for terminal-client → "Returned text goes to the draft" (11 rows: Steer refused just before a done end; Done end before the steer's refusal; Refusal and end found in a snapshot; Refusal after the end; Drop found in a snapshot; Steer refused because the queue is full; Drops in send order; Return after editing an earlier return; Escaped steer dropped after an earlier one; Escaped steer dropped before an earlier one; Edited escape behind a later return); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 15.20 Implement "Returned text goes to the draft"; verify `dart test test/tui/client/returned_text_goes_to_the_draft_test.dart` passes and flip its 11 rows to green.
- [x] 15.21 Write failing tests in `test/tui/client/undelivered_steers_from_earlier_runs_test.dart` for terminal-client → "Undelivered steers from earlier runs" (1 row: Steer dropped by a restart); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 15.22 Implement "Undelivered steers from earlier runs"; verify `dart test test/tui/client/undelivered_steers_from_earlier_runs_test.dart` passes and flip its row to green.
- [x] 15.23 Write failing tests in `test/tui/client/client_commands_consume_returned_steers_test.dart` for terminal-client → "Client commands consume returned steers" (3 rows: Returned steer edited into a client command; Picker opened with Alt+M on a returned steer; Refused concealed command keeps the ids); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 15.24 Implement "Client commands consume returned steers"; verify `dart test test/tui/client/client_commands_consume_returned_steers_test.dart` passes and flip its 3 rows to green.
- [x] 15.25 Write failing tests in `test/tui/client/dismissal_follows_user_action_test.dart` for terminal-client → "Dismissal follows user action" (12 rows: Client dies before the user acts; Stale snapshot after a restore; Dismissal never recorded; Stale snapshot after a clear; Stale snapshot after resubmission; Resubmitted but dismissal failed; Dismissal refused; Edited returned steer sent; Admission read after command input closed; Edited returned steer refused; Unrelated text after a clear; Restored text sent); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 15.26 Implement "Dismissal follows user action"; verify `dart test test/tui/client/dismissal_follows_user_action_test.dart` passes and flip its 12 rows to green.
- [x] 15.27 Write failing tests in `test/tui/client/one_dismissal_in_flight_test.dart` for terminal-client → "One dismissal in flight" (4 rows: Held dismissal and 100 more from Alt+U; Cleared draft carrying several returned ids; Command input closes before waiting dismissals are sent; Dismissal reply while the input reader stops); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 15.28 Implement "One dismissal in flight"; verify `dart test test/tui/client/one_dismissal_in_flight_test.dart` passes and flip its 4 rows to green.
- [x] 15.29 Write failing tests in `test/tui/client/acknowledgement_recorded_before_it_is_sent_test.dart` for terminal-client → "Acknowledgement recorded before it is sent" (1 row: Stale snapshot while a cleared steer waits for dismissal); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 15.30 Implement "Acknowledgement recorded before it is sent"; verify `dart test test/tui/client/acknowledgement_recorded_before_it_is_sent_test.dart` passes and flip its row to green.
- [x] 15.31 Write failing tests in `test/tui/client/returned_steers_not_listed_twice_test.dart` for terminal-client → "Returned steers not listed twice" (4 rows: Resync after the return; Draft cleared; Resync after queueing a returned steer; Resync while a returned steer's resubmission awaits admission); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 15.32 Implement "Returned steers not listed twice"; verify `dart test test/tui/client/returned_steers_not_listed_twice_test.dart` passes and flip its 4 rows to green.
- [x] 15.33 Write failing tests in `test/tui/client/restoring_an_undelivered_steer_test.dart` for terminal-client → "Restoring an undelivered steer" (2 rows: Restore a steer; Recovered text larger than the draft budget); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 15.34 Implement "Restoring an undelivered steer"; verify `dart test test/tui/client/restoring_an_undelivered_steer_test.dart` passes and flip its 2 rows to green.
- [x] 15.35 Write failing tests in `test/tui/client/sent_text_kept_until_settled_test.dart` for terminal-client → "Sent text kept until settled" (1 row: Steer outcome unknown); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 15.36 Implement "Sent text kept until settled"; verify `dart test test/tui/client/sent_text_kept_until_settled_test.dart` passes and flip its row to green.
- [x] 15.37 Write failing tests in `test/tui/client/pending_text_budget_test.dart` for terminal-client → "Pending text budget" (1 row: Draft full with a steer pending); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 15.38 Implement "Pending text budget"; verify `dart test test/tui/client/pending_text_budget_test.dart` passes and flip its row to green.
- [x] 15.39 Write failing tests in `test/tui/client/pending_sends_test.dart` for terminal-client → "Pending sends" (2 rows: Snapshot before the reply; Snapshot after admission); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 15.40 Implement "Pending sends"; verify `dart test test/tui/client/pending_sends_test.dart` passes and flip its 2 rows to green.
- [x] 15.41 Write failing tests in `test/tui/client/settled_without_the_exchange_node_test.dart` for terminal-client → "Settled without the exchange node" (1 row: Exchange never seen); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 15.42 Implement "Settled without the exchange node"; verify `dart test test/tui/client/settled_without_the_exchange_node_test.dart` passes and flip its row to green.
- [x] 15.43 Write failing tests in `test/tui/client/alt_plus_m_before_the_turn_starts_test.dart` for terminal-client → "Alt+M before the turn starts" (4 rows: Alt+M before the reply; Reply before the exchange update; Client command on Alt+M while awaiting admission; Client command on Alt+M before the exchange shows); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 15.44 Implement "Alt+M before the turn starts"; verify `dart test test/tui/client/alt_plus_m_before_the_turn_starts_test.dart` passes and flip its 4 rows to green.
- [x] 15.45 Write failing tests in `test/tui/client/awaiting_admission_test.dart` for terminal-client → "Awaiting admission" (3 rows: Exchange done before the reply; Refused first submit with a queue; Exchange ended before admission reply, request still admitted); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 15.46 Implement "Awaiting admission"; verify `dart test test/tui/client/awaiting_admission_test.dart` passes and flip its 3 rows to green.
- [x] 15.47 Write failing tests in `test/tui/client/concealed_command_confirmed_after_the_notice_test.dart` for terminal-client → "Concealed command confirmed after the notice" (1 row: Enters acquired before the notice); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 15.48 Implement "Concealed command confirmed after the notice"; verify `dart test test/tui/client/concealed_command_confirmed_after_the_notice_test.dart` passes and flip its row to green.
- [x] 15.49 Write failing tests in `test/tui/client/commands_inside_a_collapsed_paste_test.dart` for terminal-client → "Commands inside a collapsed paste" (12 rows: Pasted workspace command; Pasted client command; Pasted command with a queue; Queue sent between the two presses; Resize between the presses; Pasted client command with Alt+M during a turn; Pasted effort command with Alt+M during a turn; Alt+M twice on a concealed command; Typed slash before a chip; Name split across a chip; Split literal slashes; Pasted literal slash text); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 15.50 Implement "Commands inside a collapsed paste"; verify `dart test test/tui/client/commands_inside_a_collapsed_paste_test.dart` passes and flip its 12 rows to green.
- [x] 15.51 Write failing tests in `test/tui/client/long_command_names_in_a_paste_test.dart` for terminal-client → "Long command names in a paste" (3 rows: Long command name in a paste; Double-width command name; Command name with control markers); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 15.52 Implement "Long command names in a paste"; verify `dart test test/tui/client/long_command_names_in_a_paste_test.dart` passes and flip its 3 rows to green.

## 16. Client: slash commands, selection and status

- [x] 16.1 Write failing tests in `test/tui/client/slash_commands_test.dart` for terminal-client → "Slash commands" (2 rows: Complete a command; Unknown client command); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 16.2 Implement "Slash commands"; verify `dart test test/tui/client/slash_commands_test.dart` passes and flip its 2 rows to green.
- [x] 16.3 Write failing tests in `test/tui/client/sense_view_test.dart` for terminal-client → "Sense view" (4 rows: Latest admitted block; Cap changed before a resume; Block from before the cap was recorded; No block yet); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 16.4 Implement "Sense view"; verify `dart test test/tui/client/sense_view_test.dart` passes and flip its 4 rows to green.
- [x] 16.5 Write failing tests in `test/tui/client/model_and_effort_switching_test.dart` for terminal-client → "Model and effort switching" (1 row: Switch during a turn); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 16.6 Implement "Model and effort switching"; verify `dart test test/tui/client/model_and_effort_switching_test.dart` passes and flip its row to green.
- [x] 16.7 Write failing tests in `test/tui/client/model_picker_during_a_turn_test.dart` for terminal-client → "Model picker during a turn" (2 rows: Model picker during a turn; Refused model); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 16.8 Implement "Model picker during a turn"; verify `dart test test/tui/client/model_picker_during_a_turn_test.dart` passes and flip its 2 rows to green.
- [x] 16.9 Write failing tests in `test/tui/client/selection_drawn_before_it_is_used_test.dart` for terminal-client → "Selection drawn before it is used" (8 rows: Enter right after a model change; Idle Alt+M waits on a selection; Idle Alt+M on a refused selection; Edit after acceptance, before the frame, with Alt+M; Paste while Enter waits; Clear while Enter waits on a refusal; Change after the reply, before the frame; Effort change before the queue is sent); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 16.10 Implement "Selection drawn before it is used"; verify `dart test test/tui/client/selection_drawn_before_it_is_used_test.dart` passes and flip its 8 rows to green.
- [x] 16.11 Write failing tests in `test/tui/client/pending_queue_owns_the_next_submit_test.dart` for terminal-client → "Pending queue owns the next submit" (8 rows: Second pick before the frame; Second pick before a refusal is drawn; Done with an empty queue during a selection; Done with an empty queue, then acceptance; Done with an empty queue, then refusal; Alt+M while a queue waits on a selection; Alt+M while a queue waits, then a refusal; Alt+M while a queue waits, payload too large); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 16.12 Implement "Pending queue owns the next submit"; verify `dart test test/tui/client/pending_queue_owns_the_next_submit_test.dart` passes and flip its 8 rows to green.
- [x] 16.13 Write failing tests in `test/tui/client/selection_replies_during_shutdown_test.dart` for terminal-client → "Selection replies during shutdown" (1 row: Selection refused after shutdown starts); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 16.14 Implement "Selection replies during shutdown"; verify `dart test test/tui/client/selection_replies_during_shutdown_test.dart` passes and flip its row to green.
- [x] 16.15 Write failing tests in `test/tui/client/selection_refused_with_a_dispatch_pending_test.dart` for terminal-client → "Selection refused with a dispatch pending" (17 rows: Refusal after done; Refusal then done in one batch; Refusal, done and Alt+M before the frame; Acceptance, done and Alt+M before the frame; Last item pulled back while dispatch waits; Last item pulled back, then a refusal; Text after a pending queued command; Command draft after a pending queue; One of two items pulled back; Done then refusal in one batch; Refusal before done; Enter while a queue waits on a selection; Enter after acceptance, before the frame; Refusal with an appended draft; Late interrupt with a selection outstanding; Enter waiting on a refused selection; Second pick while one is outstanding); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 16.16 Implement "Selection refused with a dispatch pending"; verify `dart test test/tui/client/selection_refused_with_a_dispatch_pending_test.dart` passes and flip its 17 rows to green.
- [x] 16.17 Write failing tests in `test/tui/client/selection_counter_in_the_client_test.dart` for terminal-client → "Selection counter in the client" (3 rows: Old status after a switch; Select reply before an old status; Older status of the same selection); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 16.18 Implement "Selection counter in the client"; verify `dart test test/tui/client/selection_counter_in_the_client_test.dart` passes and flip its 3 rows to green.
- [x] 16.19 Write failing tests in `test/tui/client/status_line_test.dart` for terminal-client → "Status line" (4 rows: Unknown capacity; Usage unknown after compaction; Estimated usage; Narrow terminal); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 16.20 Implement "Status line"; verify `dart test test/tui/client/status_line_test.dart` passes and flip its 4 rows to green.
- [x] 16.21 Write failing tests in `test/tui/client/context_view_test.dart` for terminal-client → "Context view" (1 row: Unsupported policy); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 16.22 Implement "Context view"; verify `dart test test/tui/client/context_view_test.dart` passes and flip its row to green.
- [x] 16.23 Write failing tests in `test/tui/client/usage_footer_test.dart` for terminal-client → "Usage footer" (2 rows: Footer from usage; Usage missing); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 16.24 Implement "Usage footer"; verify `dart test test/tui/client/usage_footer_test.dart` passes and flip its 2 rows to green.
- [x] 16.25 Write failing tests in `test/tui/client/model_id_in_the_status_line_test.dart` for terminal-client → "Model id in the status line" (2 rows: Long ids cut at 60 columns; Ids that no cut separates); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [x] 16.26 Implement "Model id in the status line"; verify `dart test test/tui/client/model_id_in_the_status_line_test.dart` passes and flip its 2 rows to green.

## 17. Client: shutdown, recovery and exit printout

- [ ] 17.1 Write failing tests in `test/tui/client/exit_restores_the_terminal_test.dart` for terminal-client → "Exit restores the terminal" (6 rows: Exit with a prompt open; Engine exits soon after the grace-period kill; Engine input close remains pending; Terminated; Crash in the client; Client crash during a stalled frame on a shared terminal); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [ ] 17.2 Implement "Exit restores the terminal"; verify `dart test test/tui/client/exit_restores_the_terminal_test.dart` passes and flip its 6 rows to green.
- [ ] 17.3 Write failing tests in `test/tui/client/windows_console_termination_test.dart` for terminal-client → "Windows console termination" (7 rows: Termination cut short after restoration; Termination with time to finish; Transcript write fails after the draft on termination; Console closes during an ordinary transcript write; Console closes during ordinary engine grace; Windows handoff qualification; Console closes during the post-kill wait); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [ ] 17.4 Implement "Windows console termination"; verify `dart test test/tui/client/windows_console_termination_test.dart` passes and flip its 7 rows to green.
- [ ] 17.5 Write failing tests in `test/tui/client/recovery_after_a_failed_terminal_write_test.dart` for terminal-client → "Recovery after a failed terminal write" (3 rows: Incomplete CSI sequence; Failed batch with an unknown accepted prefix; Recovery write fails); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [ ] 17.6 Implement "Recovery after a failed terminal write"; verify `dart test test/tui/client/recovery_after_a_failed_terminal_write_test.dart` passes and flip its 3 rows to green.
- [ ] 17.7 Write failing tests in `test/tui/client/recovery_follows_the_terminal_phase_test.dart` for terminal-client → "Recovery follows the terminal phase" (3 rows: Partial alternate-screen exit recovered; Recovery fails during restoration; Draft write fails after restoration); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [ ] 17.8 Implement "Recovery follows the terminal phase"; verify `dart test test/tui/client/recovery_follows_the_terminal_phase_test.dart` passes and flip its 3 rows to green.
- [ ] 17.9 Write failing tests in `test/tui/client/exit_printout_after_a_failed_write_test.dart` for terminal-client → "Exit printout after a failed write" (4 rows: Printout fails at the draft with an independent standard error; Printout fails at the draft with a shared standard error; Printout fails before the request-specific parts; Printout fails inside the second request-specific part); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [ ] 17.10 Implement "Exit printout after a failed write"; verify `dart test test/tui/client/exit_printout_after_a_failed_write_test.dart` passes and flip its 4 rows to green.
- [ ] 17.11 Write failing tests in `test/tui/client/bounded_shutdown_writes_test.dart` for terminal-client → "Bounded shutdown writes" (5 rows: Diagnostics pipe never drains; Fallback pipe stalls after the notice; Restoration write stalls; Draft write stalls; Diagnostics stall, then standard output fails); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [ ] 17.12 Implement "Bounded shutdown writes"; verify `dart test test/tui/client/bounded_shutdown_writes_test.dart` passes and flip its 5 rows to green.
- [ ] 17.13 Write failing tests in `test/tui/client/process_exit_skips_abandoned_outputs_test.dart` for terminal-client → "Process exit skips abandoned outputs" (3 rows: Stalled standard error at process exit; Stalled standard output at process exit; Ordinary command keeps its final flush); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [ ] 17.14 Implement "Process exit skips abandoned outputs"; verify `dart test test/tui/client/process_exit_skips_abandoned_outputs_test.dart` passes and flip its 3 rows to green.
- [ ] 17.15 Write failing tests in `test/tui/client/shared_terminal_descriptors_abandoned_together_test.dart` for terminal-client → "Shared terminal descriptors abandoned together" (1 row: Diagnostics stall on a shared terminal); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [ ] 17.16 Implement "Shared terminal descriptors abandoned together"; verify `dart test test/tui/client/shared_terminal_descriptors_abandoned_together_test.dart` passes and flip its row to green.
- [ ] 17.17 Write failing tests in `test/tui/client/bounded_handoff_from_rendering_test.dart` for terminal-client → "Bounded handoff from rendering" (2 rows: Frame write stalls before SIGTERM; Outstanding frame completes within the guard); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [ ] 17.18 Implement "Bounded handoff from rendering"; verify `dart test test/tui/client/bounded_handoff_from_rendering_test.dart` passes and flip its 2 rows to green.
- [ ] 17.19 Write failing tests in `test/tui/client/shutdown_after_terminal_output_is_given_up_test.dart` for terminal-client → "Shutdown after terminal output is given up" (7 rows: Output given up with a shared standard error; Output given up with an independent standard error; Standard error opened through the controlling terminal; Write-only standard error to the same Windows console; Windows standard error redirected to a pipe; Terminal identification fails on standard error; Standard error identified as a pipe); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [ ] 17.20 Implement "Shutdown after terminal output is given up"; verify `dart test test/tui/client/shutdown_after_terminal_output_is_given_up_test.dart` passes and flip its 7 rows to green.
- [ ] 17.21 Write failing tests in `test/tui/client/shutdown_steps_and_errors_test.dart` for terminal-client → "Shutdown steps and errors" (4 rows: Engine close fails; Restore fails partway; Restore and recovery fail on a shared terminal; Standard output closed while unsent text prints); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [ ] 17.22 Implement "Shutdown steps and errors"; verify `dart test test/tui/client/shutdown_steps_and_errors_test.dart` passes and flip its 4 rows to green.
- [ ] 17.23 Write failing tests in `test/tui/client/diagnostics_collected_through_shutdown_test.dart` for terminal-client → "Diagnostics collected through shutdown" (5 rows: Diagnostics written during shutdown; Diagnostic after standard output ends; Engine output open after exit; Engine survives the kill; Diagnostics stream that never ends); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [ ] 17.24 Implement "Diagnostics collected through shutdown"; verify `dart test test/tui/client/diagnostics_collected_through_shutdown_test.dart` passes and flip its 5 rows to green.
- [ ] 17.25 Write failing tests in `test/tui/client/engine_diagnostics_in_the_fullscreen_client_test.dart` for terminal-client → "Engine diagnostics in the fullscreen client" (1 row: Engine writes control sequences to stderr); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [ ] 17.26 Implement "Engine diagnostics in the fullscreen client"; verify `dart test test/tui/client/engine_diagnostics_in_the_fullscreen_client_test.dart` passes and flip its row to green.
- [ ] 17.27 Write failing tests in `test/tui/client/input_reader_stops_first_test.dart` for terminal-client → "Input reader stops first" (1 row: Reader blocked on handoff); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [ ] 17.28 Implement "Input reader stops first"; verify `dart test test/tui/client/input_reader_stops_first_test.dart` passes and flip its row to green.
- [ ] 17.29 Write failing tests in `test/tui/client/exit_printout_test.dart` for terminal-client → "Exit printout" (2 rows: Normal exit; Long transcript); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [ ] 17.30 Implement "Exit printout"; verify `dart test test/tui/client/exit_printout_test.dart` passes and flip its 2 rows to green.
- [ ] 17.31 Write failing tests in `test/tui/client/shutdown_stops_new_sends_test.dart` for terminal-client → "Shutdown stops new sends" (5 rows: Done while the reader stops; Done while the engine closes; Admission reply during shutdown; Submit refused during shutdown; Cancelled end during shutdown); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [ ] 17.32 Implement "Shutdown stops new sends"; verify `dart test test/tui/client/shutdown_stops_new_sends_test.dart` passes and flip its 5 rows to green.
- [ ] 17.33 Write failing tests in `test/tui/client/admitted_steers_at_exit_test.dart` for terminal-client → "Admitted steers at exit" (3 rows: Quit before the steer is attached; Engine dies before settling; Engine dies after admission); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [ ] 17.34 Implement "Admitted steers at exit"; verify `dart test test/tui/client/admitted_steers_at_exit_test.dart` passes and flip its 3 rows to green.
- [ ] 17.35 Write failing tests in `test/tui/client/exit_after_an_incomplete_resync_test.dart` for terminal-client → "Exit after an incomplete resync" (2 rows: Engine dies during a backpressure resync; Engine dies during a rewind resync); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [ ] 17.36 Implement "Exit after an incomplete resync"; verify `dart test test/tui/client/exit_after_an_incomplete_resync_test.dart` passes and flip its 2 rows to green.
- [ ] 17.37 Write failing tests in `test/tui/client/typed_answer_kept_at_shutdown_test.dart` for terminal-client → "Typed answer kept at shutdown" (3 rows: Full budget and full answer at exit; Question withdrawn during shutdown; Withdrawn during shutdown behind an earlier answer); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [ ] 17.38 Implement "Typed answer kept at shutdown"; verify `dart test test/tui/client/typed_answer_kept_at_shutdown_test.dart` passes and flip its 3 rows to green.
- [ ] 17.39 Write failing tests in `test/tui/client/pending_text_printed_once_at_exit_test.dart` for terminal-client → "Pending text printed once at exit" (4 rows: Long pending prompt past the cut; Long pending prompt during an incomplete resync; Steer delivered before its reply; Steer delivered before its reply during an incomplete resync); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [ ] 17.40 Implement "Pending text printed once at exit"; verify `dart test test/tui/client/pending_text_printed_once_at_exit_test.dart` passes and flip its 4 rows to green.
- [ ] 17.41 Write failing tests in `test/tui/client/expanded_commands_printed_as_sent_test.dart` for terminal-client → "Expanded commands printed as sent" (5 rows: Expanded command before its reply; Literal double slash during an incomplete resync; Expansion equal to the sent text; Windows path in a pending command; Control character in a pending command); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [ ] 17.42 Implement "Expanded commands printed as sent"; verify `dart test test/tui/client/expanded_commands_printed_as_sent_test.dart` passes and flip its 5 rows to green.
- [ ] 17.43 Write failing tests in `test/tui/client/text_not_delivered_at_exit_test.dart` for terminal-client → "Text not delivered at exit" (5 rows: Engine dies while an answer is typed; Engine dies after admitting a submit; Engine dies with text not delivered; Exchange shown before the admission reply; Same order during an incomplete resync); run that file alone and confirm each fails for the missing behaviour, not a setup error.
- [ ] 17.44 Implement "Text not delivered at exit"; verify `dart test test/tui/client/text_not_delivered_at_exit_test.dart` passes and flip its 5 rows to green.

## 18. Carried constraints at their destinations

Each task checks that the fact is stated at its destination (the delta spec requirement or the doc comment named) and adds it where it is missing. ADR destinations ride tasks 1.1 and 1.2. Verify each: the destination text states the constraint; `openspec validate nocterm-client --strict` passes after spec edits.

- [ ] 18.1 C2: write the fact at spec: specs/terminal-input/spec.md → Requirement: Paste arrives as one event.
- [ ] 18.2 C6: write the fact at doc comment: lib/src/loop/driver.dart EngineSelection.
- [ ] 18.3 C7: write the fact at doc comment: lib/src/tui/app.dart runTerminalClient.
- [ ] 18.4 C8: write the fact at spec: specs/terminal-input/spec.md → Requirement: Paste arrives as one event.
- [ ] 18.5 C9: write the fact at spec: specs/terminal-client/spec.md → Requirement: Terminal-safe text.
- [ ] 18.6 C10: write the fact at spec: specs/tool-permissions/spec.md → Requirement: Relayed child prompts stay two-way.
- [ ] 18.7 C12: write the fact at spec: specs/terminal-client/spec.md → Requirement: Returned text goes to the draft.
- [ ] 18.8 C13: write the fact at spec: specs/tool-permissions/spec.md → Requirement: Program checked at launch.
- [ ] 18.9 C14: write the fact at doc comment: lib/src/results/reader.dart readLines.
- [ ] 18.10 C15: write the fact at spec: specs/turn-steering/spec.md → Requirement: Steer reservation outcomes.
- [ ] 18.11 C16: write the fact at spec: specs/terminal-client/spec.md → Requirement: Prompt arming.
- [ ] 18.12 C17: write the fact at spec: specs/terminal-input/spec.md → Requirement: Reader times a trailing Esc.
- [ ] 18.13 C18: write the fact at spec: specs/tool-permissions/spec.md → Requirement: Granting call bound to what was shown.
- [ ] 18.14 C19: write the fact at spec: specs/terminal-client/spec.md → Requirement: Selection counter in the client.
- [ ] 18.15 C20: write the fact at spec: specs/terminal-client/spec.md → Requirement: Pending sends.
- [ ] 18.16 C21: write the fact at spec: specs/terminal-client/spec.md → Requirement: Card output reads.
- [ ] 18.17 C22: write the fact at spec: specs/terminal-client/spec.md → Requirement: Clipboard start at shutdown.
- [ ] 18.18 C23: write the fact at spec: specs/terminal-client/spec.md → Requirement: Engine diagnostics in the fullscreen client.
- [ ] 18.19 C24: write the fact at spec: specs/tool-permissions/spec.md → Requirement: Grant reservation owner.
- [ ] 18.20 C25: write the fact at spec: specs/turn-steering/spec.md → Requirement: Steer settlement behind the step record.
- [ ] 18.21 C26: write the fact at spec: specs/tool-permissions/spec.md → Requirement: Prefix length and exact grants.
- [ ] 18.22 C27: write the fact at spec: specs/terminal-client/spec.md → Requirement: Card reads around the view.
- [ ] 18.23 C29: write the fact at spec: specs/terminal-client/spec.md → Requirement: Card output reads.
- [ ] 18.24 C31: write the fact at spec: specs/terminal-input/spec.md → Requirement: Acquisition time per segment.
- [ ] 18.25 C33: write the fact at spec: specs/terminal-client/spec.md → Requirement: Copied text bounded.
- [ ] 18.26 C34: write the fact at spec: specs/terminal-client/spec.md → Requirement: Allow confirmed as shown.
- [ ] 18.27 C35: write the fact at spec: specs/turn-steering/spec.md → Requirement: Steer admission.
- [ ] 18.28 C36: write the fact at spec: specs/terminal-client/spec.md → Requirement: Clipboard helper owned until exit.
- [ ] 18.29 C37: write the fact at spec: specs/terminal-input/spec.md → Requirement: Opening marker after the Esc timeout.
- [ ] 18.30 C38: write the fact at spec: specs/terminal-client/spec.md → Requirement: Shutdown stops new sends.
- [ ] 18.31 C39: write the fact at spec: specs/terminal-client/spec.md → Requirement: Selection drawn before it is used.
- [ ] 18.32 C40: write the fact at spec: specs/terminal-client/spec.md → Requirement: Session scope in the choice row.
- [ ] 18.33 C41: write the fact at spec: specs/turn-steering/spec.md → Requirement: Steers attached only when the request fits.
- [ ] 18.34 C43: write the fact at spec: specs/turn-steering/spec.md → Requirement: Steers attached only when the request fits.
- [ ] 18.35 C44: write the fact at spec: specs/turn-steering/spec.md → Requirement: Steer settlement behind the step record.
- [ ] 18.36 C45: write the fact at spec: specs/turn-steering/spec.md → Requirement: Cancellation wins over a steering decision.
- [ ] 18.37 C46: write the fact at spec: specs/terminal-client/spec.md → Requirement: Interrupt cancels automatic dispatch.
- [ ] 18.38 C47: write the fact at spec: specs/terminal-client/spec.md → Requirement: Selection drawn before it is used.
- [ ] 18.39 C48: write the fact at spec: specs/terminal-client/spec.md → Requirement: Dismissal follows user action.
- [ ] 18.40 C49: write the fact at spec: specs/terminal-client/spec.md → Requirement: Pending queue owns the next submit.
- [ ] 18.41 C51: write the fact at spec: specs/terminal-client/spec.md → Requirement: Commands sent alone.
- [ ] 18.42 C52: write the fact at spec: specs/terminal-client/spec.md → Requirement: Returned steer text stays literal.
- [ ] 18.43 C53: write the fact at spec: specs/terminal-client/spec.md → Requirement: Returned commands never take arguments.
- [ ] 18.44 C54: write the fact at spec: specs/terminal-client/spec.md → Requirement: Selection refused with a dispatch pending.
- [ ] 18.45 C55: write the fact at spec: specs/terminal-client/spec.md → Requirement: Visible result pages pinned.
- [ ] 18.46 C56: write the fact at spec: specs/session-tree/spec.md → Requirement: Request admission and outcome correlation.
- [ ] 18.47 C57: write the fact at spec: specs/terminal-input/spec.md → Requirement: Recalled commands shadowed by client commands.
- [ ] 18.48 C58: write the fact at spec: specs/terminal-client/spec.md → Requirement: Commands inside a collapsed paste.
- [ ] 18.49 C59: write the fact at spec: specs/terminal-client/spec.md → Requirement: Exit after an incomplete resync.
- [ ] 18.50 C60: write the fact at spec: specs/terminal-client/spec.md → Requirement: Dismissal follows user action.
- [ ] 18.51 C61: write the fact at spec: specs/terminal-client/spec.md → Requirement: Dismissal follows user action.
- [ ] 18.52 C62: write the fact at spec: specs/terminal-client/spec.md → Requirement: Clipboard text representation.
- [ ] 18.53 C63: write the fact at spec: specs/engine-rpc/spec.md → Requirement: Result ids in use.
- [ ] 18.54 C64: write the fact at spec: specs/terminal-client/spec.md → Requirement: Replies matched by kind.
- [ ] 18.55 C65: write the fact at spec: specs/engine-rpc/spec.md → Requirement: Fixed reply destinations.
- [ ] 18.56 C66: write the fact at spec: specs/terminal-client/spec.md → Requirement: Answer slot outlives a withdrawn prompt.
- [ ] 18.57 C67: write the fact at spec: specs/terminal-client/spec.md → Requirement: Withdrawn answer discarded.
- [ ] 18.58 C68: write the fact at spec: specs/terminal-client/spec.md → Requirement: Typed answer kept at shutdown.
- [ ] 18.59 C69: write the fact at spec: specs/terminal-client/spec.md → Requirement: One interrupt in flight.
- [ ] 18.60 C70: write the fact at spec: specs/terminal-client/spec.md → Requirement: Pending text printed once at exit.
- [ ] 18.61 C71: write the fact at spec: specs/result-store/spec.md → Requirement: Immutable full-result bytes.
- [ ] 18.62 C72: write the fact at spec: specs/terminal-client/spec.md → Requirement: Answer allowance.
- [ ] 18.63 C74: write the fact at spec: specs/terminal-client/spec.md → Requirement: Concealed command confirmed after the notice.
- [ ] 18.64 C75: write the fact at spec: specs/terminal-client/spec.md → Requirement: Full grant table beside the scope.
- [ ] 18.65 C76: write the fact at spec: specs/terminal-client/spec.md → Requirement: Diagnostics collected through shutdown.
- [ ] 18.66 C77: write the fact at spec: specs/terminal-client/spec.md → Requirement: Compact session scope.
- [ ] 18.67 C78: write the fact at spec: specs/terminal-input/spec.md → Requirement: Recall from the current projection.
- [ ] 18.68 C79: write the fact at spec: specs/terminal-client/spec.md → Requirement: Commands never steer.
- [ ] 18.69 C80: write the fact at spec: specs/terminal-input/spec.md → Requirement: History traversal.
- [ ] 18.70 C81: write the fact at spec: specs/terminal-client/spec.md → Requirement: Returned text goes to the draft.
- [ ] 18.71 C82: write the fact at spec: specs/terminal-client/spec.md → Requirement: Client commands consume returned steers.
- [ ] 18.72 C83: write the fact at spec: specs/terminal-client/spec.md → Requirement: One dismissal in flight.
- [ ] 18.73 C84: write the fact at spec: specs/terminal-input/spec.md → Requirement: Linux pasted control characters.
- [ ] 18.74 C85: write the fact at spec: specs/terminal-input/spec.md → Requirement: Esc timeout inside a paste.
- [ ] 18.75 C86: write the fact at spec: specs/terminal-input/spec.md → Requirement: Resize during a paste.
- [ ] 18.76 C87: write the fact at spec: specs/terminal-input/spec.md → Requirement: Resize ahead of a held Esc.
- [ ] 18.77 C88: write the fact at spec: specs/terminal-input/spec.md → Requirement: Windows resize records keep their order.
- [ ] 18.78 C89: write the fact at spec: specs/terminal-input/spec.md → Requirement: Windows resize run closes on an empty queue.
- [ ] 18.79 C90: write the fact at spec: specs/terminal-input/spec.md → Requirement: Oversized escape sequence recovery.
- [ ] 18.80 C91: write the fact at spec: specs/terminal-input/spec.md → Requirement: Lone Esc.
- [ ] 18.81 C92: write the fact at spec: specs/terminal-client/spec.md → Requirement: Clipboard provider outlives the helper.
- [ ] 18.82 C93: write the fact at spec: specs/terminal-client/spec.md → Requirement: Clipboard copy failures.
- [ ] 18.83 C94: write the fact at spec: specs/terminal-client/spec.md → Requirement: Direct clipboard routes.
- [ ] 18.84 C95: write the fact at spec: specs/terminal-client/spec.md → Requirement: Clipboard copy settles once.
- [ ] 18.85 C96: write the fact at spec: specs/terminal-client/spec.md → Requirement: Partial OSC 52 write recovery.
- [ ] 18.86 C97: write the fact at spec: specs/terminal-client/spec.md → Requirement: Recovery after a failed terminal write.
- [ ] 18.87 C98: write the fact at spec: specs/terminal-client/spec.md → Requirement: Shutdown after terminal output is given up.
- [ ] 18.88 C99: write the fact at spec: specs/terminal-client/spec.md → Requirement: Exit printout after a failed write.
- [ ] 18.89 C100: write the fact at spec: specs/terminal-client/spec.md → Requirement: Bounded shutdown writes.
- [ ] 18.90 C101: write the fact at spec: specs/terminal-client/spec.md → Requirement: Windows clipboard release unresolved.
- [ ] 18.91 C102: write the fact at spec: specs/terminal-client/spec.md → Requirement: Bounded handoff from rendering.
- [ ] 18.92 C103: write the fact at spec: specs/terminal-client/spec.md → Requirement: Shared terminal descriptors abandoned together.
- [ ] 18.93 C104: write the fact at spec: specs/engine-rpc/spec.md → Requirement: Result read deadline.
- [ ] 18.94 C105: write the fact at spec: specs/terminal-client/spec.md → Requirement: Busy retry admission.
- [ ] 18.95 C106: write the fact at spec: specs/engine-rpc/spec.md → Requirement: Result reads at shutdown.
- [ ] 18.96 C107: write the fact at spec: specs/terminal-client/spec.md → Requirement: Busy continuation recovery.
- [ ] 18.97 C108: write the fact at spec: specs/terminal-client/spec.md → Requirement: Failed read settlement.
- [ ] 18.98 C109: write the fact at spec: specs/terminal-client/spec.md → Requirement: Read orphaned by same-view trimming.
- [ ] 18.99 C110: write the fact at spec: specs/terminal-client/spec.md → Requirement: Failed continuation settlement.
- [ ] 18.100 C111: write the fact at spec: specs/terminal-client/spec.md → Requirement: Retries end at a view change.
- [ ] 18.101 C112: write the fact at spec: specs/terminal-client/spec.md → Requirement: Staged replies of a failed unit admitted.
- [ ] 18.102 C113: write the fact at spec: specs/terminal-client/spec.md → Requirement: Search follows the transcript.
- [ ] 18.103 C114: write the fact at spec: specs/terminal-client/spec.md → Requirement: Search frontier block changed.
- [ ] 18.104 C115: write the fact at spec: specs/terminal-client/spec.md → Requirement: Bounded work in a visible frame.
- [ ] 18.105 C116: write the fact at spec: specs/terminal-client/spec.md → Requirement: Search query size.
- [ ] 18.106 C117: write the fact at spec: specs/terminal-client/spec.md → Requirement: Pages larger than the cache.
- [ ] 18.107 C118: write the fact at spec: specs/terminal-client/spec.md → Requirement: Bounded work in a visible frame.
- [ ] 18.108 C119: write the fact at spec: specs/terminal-client/spec.md → Requirement: Admission after a start move.
- [ ] 18.109 C120: write the fact at spec: specs/terminal-client/spec.md → Requirement: Folded tail across replies.
- [ ] 18.110 C121: write the fact at spec: specs/terminal-client/spec.md → Requirement: Reads never overlap across units.
- [ ] 18.111 C122: write the fact at spec: specs/engine-rpc/spec.md → Requirement: Result id checked before capacity.
- [ ] 18.112 C123: write the fact at spec: specs/engine-rpc/spec.md → Requirement: Dismiss command.
- [ ] 18.113 C124: write the fact at spec: specs/engine-rpc/spec.md → Requirement: Reply destinations never shared.
- [ ] 18.114 C126: write the fact at spec: specs/terminal-client/spec.md → Requirement: Busy recovery from the admission start.
- [ ] 18.115 C127: write the fact at spec: specs/terminal-client/spec.md → Requirement: Refusal deadlines survive fold changes.
- [ ] 18.116 C128: write the fact at spec: specs/terminal-client/spec.md → Requirement: Late refusal of an obsolete read.
- [ ] 18.117 C129: write the fact at spec: specs/engine-rpc/spec.md → Requirement: Asynchronous output pauses command reading.
- [ ] 18.118 C130: write the fact at spec: specs/engine-rpc/spec.md → Requirement: Output failure stops the engine.
- [ ] 18.119 C131: write the fact at spec: specs/engine-rpc/spec.md → Requirement: Materialization then ordered updates.
- [ ] 18.120 C133: write the fact at spec: specs/terminal-client/spec.md → Requirement: Process exit skips abandoned outputs.
- [ ] 18.121 C134: write the fact at spec: specs/terminal-client/spec.md → Requirement: Stalled OSC 52 write.
- [ ] 18.122 C135: write the fact at spec: specs/terminal-client/spec.md → Requirement: Windows clipboard owner window.
- [ ] 18.123 C136: write the fact at spec: specs/terminal-client/spec.md → Requirement: Stalled OSC 52 recovery write.
- [ ] 18.124 C137: write the fact at spec: specs/turn-steering/spec.md → Requirement: Steer keeps the exchange going.
- [ ] 18.125 C138: write the fact at spec: specs/turn-steering/spec.md → Requirement: Calibration attachment is durable in its step record.

## 19. Final measurement and integration

- [ ] 19.1 [evidence] G4 final measurement with the production projection and the selected renderer, same `render` harness, fixtures, warm-up and boundaries as task 2, including a scroll through card pages charging more than 4 MiB so eviction and refetch are measured; run only when the gaming check exits 0 → evidence/g4-final.json
- [ ] 19.2 [evidence] G5: AOT binary size after the change (compare evidence/g5-size-before.json) and cold start to first frame → evidence/g5-size-after.json
- [ ] 19.3 Full suite green on CI for Windows and Linux: the draft PR's CI run (format, analyze, `dart test --exclude-tags slow`, OpenSpec validation) plus a dispatched `nightly.yml` run on the branch (`gh workflow run nightly.yml --ref feat/nocterm-client`) for the slow-tagged tests, with every test-map row `green`. Verify: both run URLs in the commit message.
- [ ] 19.4 [user] Usability pass in the fullscreen client on a real session (the user-verified part of the M2 exit criterion): multi-line paste and explicit newlines, steering a running turn, "allow for this session", `/sense`, `/model` and `/effort`, scroll, search and copy, and the exit printout. The owner ticks it.
- [ ] 19.5 Add probe checks for the checks moved from 3.4 and 3.5, driving the client built by groups 10 to 17: A7 recovery write after a partial `ESC [ 2` and a partial OSC 52 string; A6 clipboard route and arrival, two successive helper copies, and a killed helper followed by a new copy, read after 2 s; A8 Win32 copy read back by another process after the owner window is destroyed; A3 DEC 2026 begin and end sequences on conhost; A4 OSC 52 on GNOME Terminal and conhost; DEC 2026 support and visible tearing per terminal (G5, D7). Each check writes pass or fail; verify with a replay test per check in `test/tool/tui_probe_test.dart`.
- [ ] 19.6 [user] Run the 19.5 checks on Windows Terminal, conhost and GNOME Terminal before the pre-ship review. A failed A6, A7 or A8 check stops for the owner, as G2 does.
- [ ] 19.7 [evidence] Commit the 19.6 evidence → evidence/g2-g5-moved-checks.json; enable D7 frame wrapping only on a terminal where it records DEC 2026 support.

## Workflow follow-up

- Pre-ship review (Astra, at most 3 rounds this week, blocking findings only), push, PR with Codex review requested as `sh1ny`; the owner merges.
- Archive after merge.
