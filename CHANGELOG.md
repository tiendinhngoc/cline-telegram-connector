# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.0] - 2026-08-03

### Added
- Hub always-on architecture (systemd user service shared by all Cline sessions)
- Telegram bridge via native `cline connect telegram` (long-polling, outbound only)
- Single-user allowlist (`RUNNER_ALLOWED_USER_ID`) enforced by the authorize hook
- Lockfile race protection: `cline-hub-preclean.sh` removes stale hub lockfiles at boot
- Watchdog recovery: restarts the connector on hub-generation change (lockfile hash)
  or fresh `hub_connect_failed` errors in the file log, with anti-loop cooldown
- Boot readiness check: connector waits up to 30s for the hub before starting
- One-command installer (`install/install.sh`) + dependency check + uninstaller
- `cline-setup.sh` bot bootstrap (token verify + auto-detect Telegram user ID)
- Full docs: ARCHITECTURE / OPERATIONS / TROUBLESHOOTING / BOOT-RACE-INCIDENT

### Fixed
- Boot race where the connector started before the hub and cached stale
  credentials from a previous hub generation → every message failed with
  `Connection ended` (`hub_connect_failed`) until manual restart
  (see docs/BOOT-RACE-INCIDENT.md)
- Watchdog blind spots: replaced journal-grep (connector logs to file) and
  NRestarts-of-wrong-service signals with lockfile-hash + file-log signals

[1.0.0]: https://github.com/<user>/cline-telegram-connector/releases/tag/v1.0.0
