# Cree IME V0.24 Beta

Baseline: V0.23 6c3bde1, run 47638974033 (12 successful jobs).

- Merge planned V0.24 and V0.25: stability, lightweight apply, diagnostics, intelligent ranking.
- Short-lived valid caret lease, same composition/view/monitor only; 2px jitter tolerance; full signed physical rectangle IPC appended without renumbering older messages.
- Real mixed spelling aliases from pinned dictionary readings and weights, bounded candidate lookahead, session-only repeated Han candidate recency. Existing Rime user dictionaries and optional LTS context model remain authoritative; no new global language model or keystroke logging.
- Shift+Delete native selected candidate removal; confirmed reset backs up known native user DBs while closed, preserves personal dictionaries, customizations and model. No recursive deletion.
- No-op apply requires verified matching fingerprint and appearance digest; otherwise existing lightweight/full paths. Privacy-safe diagnostic export, tray label, supersampled logo alpha mask.
- New regression tests and four verified prior upgrade baselines. Physical mixed-DPI/WeChat acceptance and real language quality remain required; source review is not runtime proof.

## Follow-up to run 47654209003
All build, fresh install, coexistence and installer UI jobs passed. All four upgrade jobs reached model-enabled redeployment and failed only because ci_redeploy_model expected a fast deployment immediately after a full deployment without changing configuration; V0.24 correctly returned the no-op result. The CI-only model probe now explicitly tests full deployment, unchanged no-op, a real horizontal-setting change and fast deployment, another no-op, restoration via fast deployment, equality of the original YAML document, and final no-op. Existing model hash checks, candidate quality, stress and duplicate-install gates remain mandatory. Production deployment logic is unchanged.
