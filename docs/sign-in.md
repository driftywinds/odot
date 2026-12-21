# Sign-in

Session cookie first (email + password, second factor, step-up for the
credential routes), API token second. The token is for scripts and for servers
where single sign-on has closed password sign-in. Credentials live in the
platform keystore (`flutter_secure_storage`), never in shared preferences.

## Workspace-limited tokens

Odot needs access to `POST /api/v1/sync` for its offline replica. Since
OpenTodo 1.24.0 a workspace-limited token (`otw_`) can pass the server's
`GET /api/v1/me` identity check. Sync still returns HTTP 403
`token_restricted`. Odot rejects these tokens before sign-in or local data
merge. Previously saved accounts keep their replica and show a sync message.
Use a normal session or a token authorized for account sync. If access must
stay confined to selected workspaces, Odot cannot sync with that credential.
See the [OpenTodo API guide](https://github.com/OpenTodoApp/OpenTodo/blob/v1.25.1/docs/api.md).

## Offline accounts

The welcome screen offers **Use the app offline**. That creates a normal
`StoredAccount` with `AuthMethod.local` and opens `otda-local.db`; there is no
server check and the sync engine runs in local-only mode, so the outbox stays on
the device but no request is made.

A local account can sign in later from **Settings → Sign in to sync**. Before the
first sync it must choose:

- **Merge** — keep `otda-local.db`, reset the sync cursor and let the first
  exchange push the local outbox and pull the server log.
- **Use the server's data** — discard the local replica and open the normal
  `otda-<userId>.db` account replica.

A third *replace the server with this device* is deliberately not offered:
deleting a whole remote account is not an atomic API operation, and a failure
half-way through could destroy shared or other-device data. The option is shown
disabled with that explanation rather than pretending merge is a replacement.

**Settings → Use without an account** keeps the current replica file, forgets the
server session and encryption key, and reopens it as a local account. Server data
is untouched. Encryption is disabled while local; app lock, biometrics, reminders
and the widget continue to work.

