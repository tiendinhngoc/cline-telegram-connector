# Postmortem: boot-race auth desync (2026-08-02)

> Real incident that motivated v1.0.0. Sanitized: tokens, user IDs and home
> paths are replaced by placeholders.

## Symptom

Every Telegram message to the runner bot was answered with:

```
Telegram bridge error: WebSocket connection to 'ws://127.0.0.1:25463/hub' failed: Connection ended
```

Manually restarting the connector fixed it instantly. But after every reboot
the problem came back — and stayed broken for hours (no auto-recovery).

## What actually happened (timeline)

| Time | Event |
|---|---|
| 20:48:12 | Machine boots. The hub lockfile from the **previous boot** (dead pid, old `authToken`) is still on disk |
| 20:48:25 | `cline-hub.service` starts: **old cline v3.0.34** (a leftover install under `/usr/local`), binds port 25463, serves fine |
| 20:48:38 | Connector (**cline v3.0.49**) starts, registers with the old hub — **the boot-time connect SUCCEEDS** |
| 20:49:17 | The connector's backend manager sees a lockfile describing a dead/mismatched hub generation → **spawns its own hub (v3.0.49)** → takes over port 25463, writes a new lockfile with a **new authToken** |
| 20:49→23:17 | Every message: the connector opens a WS with **startup-cached credentials** → the new hub drops it right after `client.register` → `Connection ended` → bridge error. Clients started *after* 20:49 (reading the fresh lock) worked perfectly |
| 23:38 | Manual connector restart → reads the current lockfile → matching token → fixed |

## Root causes (4 design flaws)

1. **Two cline versions competed for the hub role at boot.** The systemd hub ran
   an old build (`/usr/local`, v3.0.34) while the connector/CLI were newer
   (`~/.npm-global`, v3.0.49). The connector would not adopt the old hub as its
   backend, spawned a competing hub, and desynced its own cached credentials.
2. **Stale lockfile survived reboots.** The first client after boot read
   discovery info of a dead hub generation.
3. **The connector never re-reads the lockfile / re-auths** when the hub
   generation changes (no reconnect logic).
4. **The old watchdog was blind:** it watched `NRestarts` of `cline-hub.service`
   (the old hub process stayed alive but port-less, so it never "restarted")
   and grepped the service **journal** for `Connection ended` — but the
   connector logs to a **file**, never to the journal.

## Why "restart fixes it" but "boot breaks it"

- At **boot**, the connector started before any valid hub lock existed → cached
  stale discovery → then a new hub generation took the port → permanent desync.
- A **manual restart** re-reads the *current* lockfile → credentials match → works.

## Fixes shipped in v1.0.0

| Flaw | Fix |
|---|---|
| Version skew / two hubs | `cline-hub.service` runs the **same cline build** as the connector (path resolved by installer); stray old installs removed |
| Stale lockfile at boot | `cline-hub-preclean.sh` (ExecStartPre) deletes the lockfile when its pid is dead |
| Connector starts too early | `cline-tg-connect.sh` waits up to 30s for lockfile with live pid + listening port |
| No self-healing | Watchdog rewritten: Signal 1 = lockfile **hash change**, Signal 2 = fresh `hub_connect_failed` in the **file log**, 240s cooldown |

## Lessons

- A component that "connects successfully at boot" can still be fatally broken
  40 seconds later — verify the whole generation lifecycle, not just startup.
- Log-based health checks must read the **actual log sink** (file vs journal).
- "Service is running" ≠ "service is serving": the old hub was alive for hours
  holding no port at all.
