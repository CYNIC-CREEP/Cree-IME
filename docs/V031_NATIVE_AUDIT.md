# V0.31 native input audit

Baseline V0.30 fad5be9 (CI 47839204007 passed; real WeChat acceptance failed).
User observes first/second letter displacement in external preedit, recurring inline jitter, and delayed letters after typing stops.

## Source findings, not verified causal attribution
- KeyEventSink.cpp calls _EnsureServerConnected before each converted key; it calls synchronous Echo. ProcessKeyEvent performs another blocking named-pipe round trip. Ordinary key release can also reach the Rime engine and request a composition response. PipeChannel.cpp still uses synchronous ReadFile/WriteFile, despite removal of FlushFileBuffers.
- WeaselServerImpl.cpp serializes Rime requests under g_api_mutex, including response generation and server UI work; transport write is outside lock. Do not simply remove Rime serialization or blindly replay failed keys.
- Composition.cpp calls GetTextExt and position IPC during TSF write session, and OnLayoutChange may schedule another read. External first-frame async extent and subsequent sync extent differ; ordinary placeholder participates in host layout. No proof which causes actual first-letter offset.
- EditSession.cpp V0.30 merges pending pure composition snapshots but does not remove host message queue, synchronous IPC or rendering latency.
- TSF client owns candidate drawing, yet server UpdateInputPosition always calls UI::UpdateInputPosition even when hidden. Avoid hidden TSF server paint, stage anchor only; retain visible/countdown behavior.
- DirectWriteResources.cpp uses D2D DEFAULT; upstream #1940 reports hidden/status drawing resource accumulation and #1913 first-host rendering initialization costs. Not confirmed on user machine. Do not globally switch SOFTWARE without controlled A/B.
- Existing tests use synthetic IPC; not a real WeChat host. A successful build cannot certify physical input latency.

## Draft changes
- Hidden TSF server anchor staging, no change to geometry, key semantics, user options, or non-TSF paths.
- Opt-in existing 30s shared-memory diagnostic extended with phase duration records (14) and hidden anchor staging (15). No text, key codes, window titles or process names. Existing event IDs/mapping retained. Durations are nested and not additive; capturing itself has overhead; queue age is age of original requested write, not necessarily latest merged snapshot.
- Need real trace with TSF and server events. Compare Echo/key/position IPC, write request/queue/apply, GetTextExt, inline write, panel refresh/paint, Rime key and response; compare accepted and actual frames. No new claim of root-cause resolution.

## References
https://github.com/rime/weasel/issues/1878
https://github.com/rime/weasel/issues/1940
https://github.com/rime/weasel/issues/1913
https://github.com/rime/weasel/issues/913
https://learn.microsoft.com/en-us/windows/win32/api/msctf/nf-msctf-itfcontext-requesteditsession
