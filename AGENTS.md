# Working on NightForge

Read README.md and docs/design.md. Keep runtime dependencies in the Python standard library. Run python -m unittest discover -v and the installed CLI demo. Add a regression test for behavior changes. Preserve local-only operation, external state, strict task fields and the human acceptance gate. Never require tokens in CI or execute network calls in tests. Use temporary folders and test doubles for provider integrations. Do not change global configuration, publish or merge on behalf of the harness.
