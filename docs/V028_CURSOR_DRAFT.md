# V0.28 targeted draft — hide external soft cursor

V0.27 first-to-second-letter movement and inline jitter remain in real WeChat. User's V0.27 capture had 1,334 samples and zero native or external window events, so coordinates and root cause remain unverified. Do not describe these bugs as fixed. Both server session creation and inline-mode refresh previously enabled Rime soft_cursor for external preedit. Disable that visual option without removing actual input characters or changing composition cursor offsets. Add installed service preedit checks for the first two keys. This draft has not been built; retain V0.27 as the latest verified package. Investigate the loaded host DLL / trace transport before further speculative geometry changes.

## V0.28 development
- Use a V0.28-specific shared mapping to distinguish old host DLLs, record text-free TSF/client and server key-path events, and expose live counts at 250 ms intervals. Zero counters are ambiguous (old binaries, permissions or missing execution); no geometry fix is claimed.
- The installed synthetic service test requires server key-path events in addition to actual frame events. Real WeChat TSF tests remain manual. No change to caret geometry, dictionary, ranking or input state semantics.
