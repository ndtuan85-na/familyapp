# v0.1.2
- Replace local enqueue transaction with atomic INSERT OR IGNORE and owner verification; retain original payload on retries.
- Add stage-specific error messages and console stack traces; show version on home screen.
- No schema migration or deletion of pending operations.
- Verify GitHub Pages deployment separately from Android build. Android failure requires build log.
- Check existing pending orders before creating another receipt. Flutter/device testing still required.
