# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

End-to-end encrypted messenger with a Flutter client and Python/Flask+SocketIO backend. Encryption is RSA-2048 (key exchange) + AES-256-GCM (messages). The server never sees plaintext — all crypto happens on the client.

## Commands

### Flutter client (C:\dev\private_messenger)
```bash
flutter pub get          # install dependencies
flutter run              # run on connected device/emulator
flutter build apk        # build Android APK
flutter analyze          # lint
flutter test             # run tests
```

### Server (deployed via Docker on the VPS)
```bash
cd /path/to/private_messenger
docker compose up -d           # start
docker compose down            # stop
docker logs messenger -f       # server logs
docker logs messenger-caddy -f # TLS/proxy logs
docker compose up -d --build   # rebuild after code changes
```

The server entry point is `websocket_app.py` (a thin shim that re-exports `app`/`socketio` and calls `backend.app.main`). The real implementation lives in the `backend/` package. The database is SQLite at `/app/data/private_messenger.db` inside the container, persisted via a Docker volume.

## Architecture

### Client — `lib/`

**Services** (all singletons via factory constructor):
- `AppConfig` (`lib/config/app_config.dart:1`) — single source of truth `baseUrl`, supplied at build time via `--dart-define=BASE_URL=...` (local default: `http://localhost:38237`). Both `ApiService` and `WebSocketService` re-export it.
- `ApiService` — HTTP REST calls + owns the `WebSocketService` instance. Access WebSocket via `ApiService().websocket`.
- `WebSocketService` — Socket.IO connection. Exposes `ValueNotifier<T>` fields for reactive UI updates (`messages`, `friends`, `groups`, `groupMessages`, etc.) and callback slots (`onNewMessage`, `onGroupKeysReceived`, etc.).
- `CryptoService` — RSA and AES-GCM crypto via `pointycastle`. Key generation, PEM import/export, encryption/decryption.
- `StorageService` — Tiered storage: sensitive data (private key, JWT token, group AES keys) in `FlutterSecureStorage` (Keystore/Keychain); everything else in `SharedPreferences`.
- `ThemeService` / `SettingsService` — UI preferences, exposed as `ValueNotifier` for reactive rebuilds.
- `AuthLockService` — Biometric app lock on resume.

**Screens flow:** `SplashScreen` → `AuthScreen` → `UnifiedHomeScreen` (tabs: DMs, Groups, Channels, Settings). Chat opens `ChatScreen` (DM) or `GroupsChatScreen` (group).

**Key screen — `chat_screen.dart`:**
- Deduplication of notifications via `_notifiedMessageIds` set.
- Animation deduplication via `_seenMessageIds` set — only new messages animate, existing ones use `KeyedSubtree`.
- Messages loaded from `WebSocketService.messages` ValueNotifier, filtered to the current conversation.

**Key screen — `groups_chat_screen.dart`:**
- Supports two encryption modes passed via constructor: `per_participant` and `shared_key`.
- `shared_key` mode: loads group AES keys from secure storage on init, requests missing keys via `request_group_key_for_member`, auto-distributes keys to new members when `group_key_requested` socket event fires.

### Server — `backend/` package

Flask + SocketIO app split into focused modules (entry shim: `websocket_app.py`):
- `backend/config.py` — env-driven configuration values.
- `backend/extensions.py` — the `app`, `socketio`, `jwt`, `CORS`, and the SQLAlchemy `engine`/`Base`/`Session`.
- `backend/models.py` — all ORM models; calls `init_db()` (create_all) on import.
- `backend/state.py` — in-memory `connected_users`/`user_rooms` plus `get_ws_username()`.
- `backend/events/` — SocketIO handlers by domain: `connection`, `messages`, `reactions`, `presence`, `friends`, `users`, `groups`, `group_keys`. Importing `backend.events` registers them all.
- `backend/routes/` — REST endpoints by domain: `auth`, `users`, `channels`, `groups`. Importing `backend.routes` registers them all.
- `backend/app.py` — assembles the above and exposes `main()`.

All socket event handlers follow the pattern: resolve `username` via `get_ws_username()` (matches `request.sid` against `connected_users`), validate, open a SQLAlchemy `Session()` in a `try/finally: session.close()` block (or `with session_scope() as session:` from `backend/extensions.py:1`), act, commit.

**Auth flow:** REST login/register → JWT token → WebSocket `authenticate` event stores `{username: sid}` in `connected_users` dict.

**Group encryption modes** (stored in `Group.encryption_mode`):
- `per_participant`: each message stores `encrypted_aes_keys_json` (dict of `{username: RSA-encrypted AES key}`).
- `shared_key`: each message stores `key_version` (int). AES keys stored in `GroupKey` table, one row per `(group_id, key_version, username)`. Key rotation on member leave increments `key_version`.

**REST endpoints** (all JWT-protected except `/register`, `/login`):
- `/register`, `/login` — auth
- `/groups` POST/GET, `/groups/members/<id>` GET, `/groups/join` POST, `/groups/leave` POST
- `/users` GET

**Socket events** (selected):
- `authenticate` — registers SID, joins `user_<username>` room
- `send_message` — DM: encrypts nothing (client sends ciphertext), saves to DB, emits `new_message`
- `get_messages` — returns conversation history
- `create_group_message` — dual-mode: shared_key uses `key_version`, per_participant uses `encrypted_aes_keys`
- `distribute_group_keys` — stores encrypted group AES keys per member
- `get_group_keys` — returns all key versions for caller's username in a group
- `request_group_key_for_member` — broadcasts `group_key_requested` to room so online members can re-encrypt keys for a newcomer

## Critical Invariants

- **Never store the plaintext private key in `SharedPreferences`** — always `FlutterSecureStorage`.
- **`AppConfig.baseUrl` is the single source of truth** — change `lib/config/app_config.dart:1`; `ApiService`/`WebSocketService` re-export it (legacy note: previously duplicated at `lib/services/api_service.dart:11` and `lib/services/websocket_service.dart:10`).
- **`WebSocketService` connect() is idempotent** — guarded by `_socket != null` check; safe to call multiple times.
- **Group key distribution requires an online member** — if no member is online when a new user joins a `shared_key` group, the newcomer gets no keys until someone comes online and handles the `group_key_requested` event.
- **DB schema changes require recreating the SQLite DB** — there are no migrations. Delete `/app/data/private_messenger.db` inside the container to reset.

## Deployment

The server runs behind Caddy (DNS-01 TLS via deSEC) inside Docker Compose. The public host comes from `DOMAIN` / `HTTPS_PORT` in `.env` (defaults: `localhost` / `2115`) — no host, IP or domain is baked into the repo. Secrets live only in `.env` on the server: `SECRET_KEY`, `JWT_SECRET_KEY`, `DESEC_TOKEN`, plus `DOMAIN` / `HTTPS_PORT`.

The Flutter client is built with the matching URL:
```bash
flutter build apk --dart-define=BASE_URL=https://<your-domain>:<port>
```
