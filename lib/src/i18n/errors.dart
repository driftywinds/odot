/// The server error codes OpenTodo translates, ported verbatim from
/// `web/src/lib/i18n/errors.ts` at OpenTodo v1.17.2 (upstream `ERROR_MESSAGES`).
///
/// The value is the English source message; the translation comes from the
/// active catalogue. `{detail}` is the server's own English message.
const Map<String, String> errorMessages = <String, String>{
  'account_active': 'This account is already active.',
  'account_locked': 'Too many failed attempts for this account. Wait 15 minutes and try again.',
  'account_deactivated':
      'This account has been deactivated. Ask the server owner or an admin.',
  'already_member': 'This account is already a member of the project.',
  'already_undone': 'This run was undone already.',
  'proposal_closed': 'This proposal was already applied, dismissed or expired.',
  'run_closed': 'This run already finished.',
  'routine_changed':
      'The routine changed while this run waited. Nothing was written.',
  'other_workspace':
      'This routine works only in its workspace. Nothing was written.',
  'workspace_gone':
      'This routine’s workspace is gone. Choose another one in the routine.',
  'fallback': 'Apply without asking does not allow this result, so it waits as a proposal.',
  'write_limit':
      'The run would write more than 500 items. Nothing was written.',
  'plaintext': 'This account is encrypted: the change must be sent encrypted.',
  'session_only': 'Only a signed-in device can run a routine itself.',
  'encrypted': 'This is encrypted: open it on one of your devices.',
  'already_uploaded': 'This file is already stored.',
  'assistant_busy':
      'The assistant is busy on this server. Try again in a few seconds.',
  'assistant_disabled': 'The assistant is not enabled on this server.',
  'assistant_quota': 'You have used this month’s assistant allowance.',
  'images_unsupported':
      'The chosen model does not read photos. Remove them to send the message.',
  'attachment_mismatch': 'The upload does not match the attachment. Try again.',
  'attachment_too_large':
      'The file is larger than this server allows ({detail}).',
  'attachments_disabled': 'Attachments are turned off on this server.',
  'attachments_unavailable': 'This server has no file store.',
  'automations_off': 'Automations are off on this server.',
  'bad_origin': 'The request was rejected because it came from another site.',
  'bad_request': 'The server could not read the request: {detail}',
  'body_changed':
      'This note changed since it was read. Read it again and retry.',
  'busy': 'The server is busy. Try again in a moment.',
  'channels_disabled': 'The server owner has turned notification channels off.',
  'base_url_required': 'This server cannot email links until the owner sets its public address (OPENTODO_BASE_URL).',
  'confirmation_mismatch': 'The email you typed does not match the account.',
  'conflict': 'This conflicts with another change: {detail}',
  'consent_required':
      'Read which data is sent to the assistant and accept it first.',
  'default_workspace':
      'Your default workspace cannot be deleted, left, transferred or shared.',
  'demo_busy': 'The demo is busy. Try again in a moment.',
  'demo_expired': 'Your demo sandbox has expired.',
  'demo_limit': 'This demo sandbox has reached its limit. Try again later.',
  'demo_restricted': 'This is disabled on the demo instance.',
  'paused': 'The server paused this routine because it ran too often. Turn it on again first.',
  'task_required': 'This routine works on a task: open one, then run it.',
  'note_required': 'This routine works on a note: open one, then run it.',
  'demo_token': 'This demo link is not valid.',
  'destination_error':
      'The backup destination answered with an error: {detail}',
  'email_disabled': 'Email to task is not enabled on this server.',
  'email_failed': 'The email could not be sent; nothing was created. Try again or create a link to copy.',
  'email_taken': 'An account with this email already exists.',
  'encryption_conflict': 'The encryption key was created or changed on another device. Unlock with the existing passphrase.',
  'encryption_disabled':
      'End-to-end encryption is not enabled for this account.',
  'group_exists': 'A group with this name already exists in the workspace.',
  'not_encrypted': 'Only an account with end-to-end encryption answers AI connectors from a device.',
  'mcp_disabled': 'The server owner has turned AI assistants off.',
  'not_in_workspace': 'This person is not a member of the workspace. Ask the workspace owner to add them first.',
  'not_opted_in':
      'This device does not answer AI connectors from this session.',
  'not_recurring': 'This task does not repeat.',
  'not_an_occurrence':
      'That date is not a coming occurrence of this repeating task.',
  'encryption_enabled': 'Not available with end-to-end encryption: {detail}',
  'feeds_disabled': 'Calendar feeds are not enabled on this server.',
  'issues_disabled': 'Issue connections are not enabled on this server.',
  'calendar_sync_disabled': 'Calendar sync is not enabled on this server.',
  'calendar_unreachable': 'The calendar server could not be used: {detail}',
  'google_not_configured':
      'The server owner has not set up a Google client for calendar sync.',
  'base_url_mismatch': 'Google would send you back to another address than the one this page is open at. The server owner must set OPENTODO_BASE_URL to the address people open OpenTodo at.',
  'microsoft_not_configured':
      'The server owner has not set up a Microsoft client for calendar sync.',
  'managed_by_environment':
      'This is set by environment variables on the server.',
  'no_calendars': 'This account has no calendar that holds events.',
  'unauthorized_remote':
      'The calendar server refused the username or the app password.',
  'maps_disabled': 'Maps are turned off on this server.',
  'maps_unavailable': 'The map provider did not answer. Try again later.',
  'connection_disabled': 'This connection is disabled. Enable it first.',
  'connection_stopped': 'This connection is stopped. Replace its token, edit its host or enable it again.',
  'provider_rate_limited': 'The provider\'s rate limit was reached. Polling resumes later on its own.',
  'forbidden': 'You are not allowed to do this: {detail}',
  'host_managed': 'This is managed by the operator of this hosted service.',
  'idempotency_conflict':
      'This request was already sent with different content.',
  'identity_taken': 'This identity is already linked to another account.',
  'insufficient_scope':
      'This token or session is not allowed to do this: {detail}',
  'token_restricted':
      'This token is limited to chosen workspaces and cannot do this.',
  'insufficient_storage': 'The server does not have enough disk space.',
  'integrity': 'The archive is damaged: {detail}',
  'internal': 'Something went wrong on the server. Try again.',
  'invalid_credentials': 'The email or password is not correct.',
  'invalid_aisle': 'This aisle is not one of the standard aisles.',
  'invalid_energy': 'The energy must be deep, medium or low.',
  'invalid_file': 'The file could not be read: {detail}',
  'invalid_input': 'The server did not accept this: {detail}',
  'invalid_op': 'The server refused a change: {detail}',
  'invalid_grant': 'Sign in again from the app.',
  'invalid_request': 'The server could not read the request: {detail}',
  'invalid_redirect_uri': 'Enter a valid redirect address: the exact address, starting with https://, without wildcards.',
  'invalid_rotation': 'Only a recurring task in a project shared with others can take turns, with up to 20 different people.',
  'invalid_scope': 'Choose read-only access or access that may make changes.',
  'invalid_token': 'This link is not valid any more. Ask for a new one.',
  'invitation_email_mismatch':
      'This invite link was issued for a different email address.',
  'invitation_invalid': 'This invite link is not valid.',
  'invitation_spent': 'This invite link has already been used.',
  'invitation_stale': 'This invitation can no longer be accepted. Ask the person who invited you to add you again.',
  'last_credential': 'This is the last way to sign in to the account. Add another before removing it.',
  'limit_members': 'This server has as many members as its plan allows. Ask the owner to make room or upgrade.',
  'limit_ops_hour': 'This server reached its limit of changes per hour. Your latest changes stay on this device and upload later.',
  'limit_ops_total': 'This server reached its limit of stored changes. Your latest changes stay on this device; ask your provider for a larger plan.',
  'limit_requests': 'This server is receiving too many requests. Wait a minute and try again.',
  'limit_storage': 'This server is full. Your latest changes stay on this device until there is room: empty the Trash or ask your provider for more space.',
  'limit_reached': 'You have reached the limit: {detail}',
  'link_invalid': 'This link is no longer valid.',
  'page_invalid': 'This page is no longer available.',
  'page_not_encrypted':
      'This task is shown live on its page; it needs no snapshot.',
  'managed_by_env': 'This setting is managed by the server configuration.',
  'method_not_allowed': 'This request is not allowed here.',
  'mfa_already_enrolled':
      'Two-factor authentication is already turned on for this account.',
  'mfa_challenge_invalid': 'The sign-in attempt expired or had too many wrong codes. Enter your password again.',
  'mfa_code_invalid': 'The code is not valid. Check that your device’s clock is set automatically and try again.',
  'mfa_enrolment_required': 'Set up two-factor authentication to continue: the server owner requires it for this account.',
  'mfa_not_enrolled':
      'Two-factor authentication is not turned on for this account.',
  'mfa_required_by_policy':
      'The server owner requires two-factor authentication for this account.',
  'newer_schema': 'This archive comes from a newer version of OpenTodo. Upgrade the server first.',
  'no_key': 'No API key is configured for this assistant.',
  'not_a_member': 'You are not a member of this project.',
  'not_acceptable': 'The server cannot answer in the requested format.',
  'not_deleted':
      'Only items in the Trash can be deleted permanently. Delete it first.',
  'not_found': 'Not found. It may have been deleted.',
  'oidc_disabled': 'Single sign-on is not configured on this server.',
  'oidc_email_unverified':
      'The sign-in provider did not confirm a verified email address.',
  'oidc_failed': 'Single sign-on failed. Try again.',
  'oidc_link_required': 'Sign in with your password first, then link single sign-on in Settings → Account.',
  'oidc_state_invalid': 'Sign in again before linking an account.',
  'owner_must_transfer': 'The owner cannot leave the project. Transfer ownership to another member first.',
  'passkey_challenge_invalid':
      'The passkey request expired or was already used. Try again.',
  'passkeys_unavailable': 'Passkeys are not available on this server: it must be served over HTTPS.',
  'passphrase_invalid': 'The passphrase does not open this archive.',
  'passphrase_required': 'This archive is encrypted. Enter its passphrase.',
  'private_target': 'This address is on a private network. The server owner can allow private targets.',
  'project_id_conflict': 'This project cannot be shared: another account has a project with the same id. Duplicate it and share the copy.',
  'project_invite_not_allowed': 'This link can only be used by people who already have an account on this server. Sign in first, or ask the server owner for an account.',
  'provider_changed':
      'The provider changed. Read the updated disclosure and accept again.',
  'quota_exceeded': 'This upload would go over your attachment storage.',
  'rate_limited': 'Too many attempts. Try again later.',
  'upstream_failed': 'The other service could not be reached. Try again.',
  'reauth_required': 'Confirm your password or a code to continue.',
  'reset_invalid': 'This password reset link is not valid.',
  'scope_change':
      'This change would move the item out of its project’s sharing.',
  'self_action': 'You cannot do this to your own account.',
  'session_required':
      'This needs a signed-in browser session, not an API token.',
  'set_by_environment':
      'A server variable sets this; change it in the server configuration.',
  'setup_code_invalid': 'That setup code is not right. Copy it from the server log and try again.',
  'setup_token_invalid': 'The setup token is missing or wrong.',
  'signup_closed': 'Sign-up is disabled on this server.',
  'smtp_disabled': 'Outgoing email is not available on this server.',
  'stt_not_configured': 'This server has no speech service. Use this browser’s recognition instead.',
  'stt_unavailable':
      'The speech service did not answer. Try again, or type the task.',
  'sso_required': 'This server requires signing in with single sign-on.',
  'too_large': 'This is too large for the server: {detail}',
  'too_many_appends': 'This note has too many additions waiting. Open it in the app, then try again.',
  'too_many_objectives': 'Five is plenty. Finish or drop one first.',
  'turn_in_progress':
      'Another answer is still being written. Wait for it or stop it first.',
  'unauthorized': 'Sign in to continue.',
  'unavailable': 'This is not available on this server.',
  'unhealthy': 'The server’s database is unavailable.',
  'unknown_skill': 'There is no skill with this id.',
  'unsupported_format': 'The file matches no supported format.',
  'unsupported_protocol_version':
      'The server does not support this protocol version.',
  'user_not_found': 'No account with this email exists on this server.',
  'verification_invalid': 'This confirmation link is no longer valid.',
  'workspace_not_empty': 'Move or delete the workspace’s projects and remove its other members first.',
};
