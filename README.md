# Keycloak Workflow Step: `send-verify-email`

[![CI](https://github.com/jul-m/keycloak-workflow-send-verify-email/actions/workflows/ci.yml/badge.svg)](https://github.com/jul-m/keycloak-workflow-send-verify-email/actions/workflows/ci.yml)
[![CodeQL](https://github.com/jul-m/keycloak-workflow-send-verify-email/actions/workflows/codeql.yml/badge.svg)](https://github.com/jul-m/keycloak-workflow-send-verify-email/actions/workflows/codeql.yml)
[![Latest release](https://img.shields.io/github/v/release/jul-m/keycloak-workflow-send-verify-email)](https://github.com/jul-m/keycloak-workflow-send-verify-email/releases/latest)
[![License](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)

**English** | [Français](README.fr.md)

A Keycloak extension that adds a `send-verify-email` step to
[Keycloak workflows](https://www.keycloak.org/docs/latest/server_admin/#_workflows). The step emails
the user a signed action link, the same one the native Admin API `send-verify-email` endpoint
produces, without any external script or scheduler.

```yaml
name: Verify email on user creation
on: user-created
steps:
  - uses: send-verify-email
```

## Contents

- [Why this step](#why-this-step)
- [Requirements](#requirements)
- [Installation](#installation)
- [Compatibility](#compatibility)
- [Quick start](#quick-start)
- [Configuration reference](#configuration-reference)
- [Sending modes](#sending-modes)
- [Template variables](#template-variables)
- [Examples](#examples)
- [Behavior and limitations](#behavior-and-limitations)
- [Troubleshooting](#troubleshooting)
- [Contributing](#contributing)
- [Security](#security)
- [License](#license)

## Why this step

Keycloak workflows could long send only a plain notification (`notify-user`), not an *actionable*
link that lets the user verify their email address, set a password and complete the required
actions on their account. Getting one meant calling the Admin API from an external script.

- **On Keycloak 26.7**, no built-in step sends such a link: this extension is the only way to do it
  from a workflow.
- **Keycloak 26.8** added a native `invite-user` step, which sends an execute-actions link using
  the theme's standard email. `send-verify-email` covers that case as well, and goes further.

| Capability | `invite-user` (Keycloak 26.8+) | `send-verify-email` |
| --- | --- | --- |
| Available on Keycloak 26.7 | No | Yes |
| Link carrying required actions (execute-actions) | Yes (`actions`, defaulting to `UPDATE_PASSWORD` and `VERIFY_EMAIL`) | Yes (`link_actions`) |
| Plain verify-email link, as sent by the Admin API `send-verify-email` endpoint | No | Yes (default) |
| Custom message and subject, with user and realm variables | No (always the theme's execute-actions email) | Yes (`message`, `subject`) |
| Configurable link lifespan | No (always the realm's default) | Yes (`lifespan`) |
| Variables in the redirect URI | No | Yes |
| Reset `emailVerified` before sending, to force a new confirmation | No | Yes (`reset_email_verification`) |

In practice, this makes the following scenarios possible without any external automation:

- **Onboarding**: when an account is provisioned (`user-created`, or when the user joins a group),
  email a link with your own wording, lifespan and landing page.
- **Reminders**: re-send a plain verification link on a schedule to users who never confirmed their
  address, without forcing any other action on them.
- **Re-verification**: reset `emailVerified` and ask users to confirm their address again after a
  change of policy or of email provider.

If you run Keycloak 26.8 or later and only need a standard invitation with the theme's email, the
native `invite-user` step is enough and needs no extension. This step also validates the client,
redirect URI and hostname configuration when the workflow is created, and accepts a full-URL
`--hostname` option as an alternative to the realm's `frontendUrl` (see
[Behavior and limitations](#behavior-and-limitations)).

User, client and redirect-URI validation, as well as all default values, are delegated to the same
internal code path as the native Admin API (`UserResource.verifySendEmailParams`), so behavior
stays consistent with the rest of Keycloak.

## Requirements

| Requirement | Details |
| --- | --- |
| Keycloak | A version listed in the [compatibility table](#compatibility). |
| `workflows` feature | A supported Keycloak feature, enabled by default. No `--features=workflows` flag is needed unless an administrator has explicitly disabled it. |
| Realm SMTP | A working **Realm settings → Email** configuration. The step sends mail through Keycloak's own email provider. |
| Public base URL | **Required.** Configure the realm's `frontendUrl` or Keycloak's `--hostname` as a full URL. The workflow is rejected at creation time if neither is configured (see [Behavior and limitations](#behavior-and-limitations)). |

## Installation

1. Download the JAR from the
   [Releases](https://github.com/jul-m/keycloak-workflow-send-verify-email/releases) page. Each
   release ships a **single JAR** covering every Keycloak version listed in its release notes; the
   extension's version number never encodes a Keycloak version.
2. Optionally, verify the download against the SHA-256 digest GitHub publishes for the asset
   (shown on the release page, or through `gh release view`):

   ```bash
   version=<version> # e.g. 0.1.0
   jar="keycloak-workflow-send-verify-email-$version.jar"
   gh release view "v$version" --repo jul-m/keycloak-workflow-send-verify-email \
     --json assets --jq ".assets[] | select(.name == \"$jar\") | .digest"
   sha256sum "$jar"
   ```

   Both commands must print the same digest.
3. Copy the JAR into Keycloak's `providers/` directory.
4. Rebuild the server and restart Keycloak:

   ```bash
   bin/kc.sh build
   bin/kc.sh start
   ```

To confirm the step is registered, check that `send-verify-email` is listed under the
`workflow-step` provider category:

- **Admin Console**: switch to the **master** realm, open **Server info**, then the
  **Provider info** tab.
- **REST API**:

  ```bash
  curl -s -H "Authorization: Bearer $TOKEN" \
    "https://keycloak.example.com/admin/serverinfo" \
    | jq '.providers."workflow-step".providers | keys'
  ```

## Compatibility

<!-- kc-compat:start -->
| Keycloak | Extension |
| --- | --- |
| 26.7.x - 26.8.x | Latest release (see [Releases](https://github.com/jul-m/keycloak-workflow-send-verify-email/releases) for older extension versions and their supported range) |
<!-- kc-compat:end -->

The table is generated from [`scripts/kc-versions.sh`](scripts/kc-versions.sh), the single source of
truth for the supported range:

- The released JAR itself is tested against a real Keycloak server of every listed version before
  each release, and each GitHub release states the range it was validated against.
- New Keycloak releases, patch releases included, are detected automatically, run through the same
  integration tests (see [`new-keycloak-version.yml`](.github/workflows/new-keycloak-version.yml)),
  and recorded through a reviewed pull request.

## Quick start

In the Admin Console, open your realm's **Workflows** page and create a workflow. The editor takes
the whole definition as YAML text: step parameters are written under `with:` rather than entered
in a form. Paste the following to email a verification link to every newly created user, using
Keycloak's standard verify-email template:

```yaml
name: Verify email on user creation
on: user-created
steps:
  - uses: send-verify-email
```

Then create a user with an email address in that realm: they receive the verification email.

For scripting or automation, post the same definition to the Admin REST API, which accepts both
YAML and JSON. Save it as `workflow.yml` and run:

```bash
curl -X POST "https://keycloak.example.com/admin/realms/myrealm/workflows" \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/yaml" \
  --data-binary @workflow.yml
```

`$TOKEN` is an admin access token for the target realm. Use `Content-Type: application/json` to
post the JSON equivalent.

## Configuration reference

The step applies to **user** resources. All parameters are optional:

| Parameter | Type | Default | Description |
| --- | --- | --- | --- |
| `message` | string | *(none)* | Custom email body. Setting it switches the step to [custom-message mode](#sending-modes). Supports [template variables](#template-variables). |
| `subject` | string | `accountNotificationSubject` | Subject used in custom-message mode. Normally a Keycloak message key; supports [template variables](#template-variables). |
| `client_id` | string | The system client used by the native Admin API | Client used to validate `redirect_uri` and recorded in the action token. |
| `redirect_uri` | string | *(none)* | Where to send the user once the link has been processed. Static values are validated against `client_id` when the workflow is created; templated values are validated after substitution at runtime. Supports [template variables](#template-variables). |
| `lifespan` | integer (seconds) | The realm's `action-token-generated-by-admin` lifespan | Validity of the generated action token. |
| `reset_email_verification` | boolean | `false` | If `true`, sets `emailVerified` to `false` and adds the built-in `VERIFY_EMAIL` required action before sending. |
| `link_actions` | list of strings | *(none)* | Required actions (e.g. `UPDATE_PASSWORD`, `VERIFY_EMAIL`) embedded in the link: the user is asked to complete them when following it. Setting it turns the link into an [execute-actions link](#sending-modes), independently of `reset_email_verification`. When combining both, include `VERIFY_EMAIL` in the list: otherwise the address stays unverified and the user has to confirm it through a second email. Same semantics as the `actions` parameter of the native `invite-user` step (Keycloak 26.8+). Unknown action names are rejected when the workflow is created. |

## Sending modes

Two parameters shape the email. `link_actions` selects the **type of link**, and `message` selects
the **template** used to render it:

| `message` | `link_actions` | Link | Email template |
| --- | --- | --- | --- |
| *(unset)* | *(unset)* | Verify-email | The theme's verify-email template |
| *(unset)* | set | Execute-actions | The theme's execute-actions template |
| set | *(unset)* | Verify-email | Workflow notification template, with your message as the body |
| set | set | Execute-actions | Workflow notification template, with your message as the body |

**Default mode** (no `message`) delegates to Keycloak's `EmailTemplateProvider`
(`sendVerifyEmail`, or `sendExecuteActions` when `link_actions` is set). The email is the one the
native Admin API sends, so any theme customization already in place keeps working unchanged.

**Custom-message mode** (with `message`) renders the workflow notification template
(`workflow-notification.ftl`, the one `notify-user` uses) with your message as the body, after
substituting [template variables](#template-variables) in both `message` and `subject`.

In custom-message mode, `subject` is resolved the way `notify-user` resolves it: variables are
substituted first, then the result is looked up as a key in the theme's message bundle. If no key
matches, the value is used verbatim as the subject line. Both forms therefore work:

```yaml
subject: emailVerificationSubject           # resolved from the theme's message bundle
subject: Verify your ${realm.name} account  # used as literal text
```

## Template variables

The following variables can be used in `message`, `subject` and `redirect_uri`:

| Variable | Value |
| --- | --- |
| `${link}` | The signed action link. **Not available in `redirect_uri`**, which is resolved and validated before the link is generated. |
| `${user.<attribute>}` | First value of the user attribute `<attribute>`, as with `notify-user`. Covers profile fields (`username`, `email`, `firstName`, `lastName`) and custom attributes. |
| `${realm.name}` | The realm's technical name. |
| `${realm.displayName}` | The realm's display name. |
| `${realm.frontendUrl}` | The `frontendUrl` configured on the realm, if any. |
| `${realm.baseUrl}` | Keycloak's computed base URL, e.g. `https://keycloak.example.com/realms`. |
| `${realmFullBaseUrl}` | Full realm URL, including the realm name, e.g. `https://keycloak.example.com/realms/myrealm`. |

A variable that cannot be resolved is left as-is in the output: look for a literal `${...}` in a
received email if a value seems to be missing.

Reading a **custom** user attribute (one not declared in the realm's user profile) also requires
the realm's unmanaged attribute policy to allow it. Otherwise, `${user.department}` and similar
variables stay unresolved.

## Examples

A complete onboarding workflow: a custom message with a 48-hour link, a redirect to the account
console, and `emailVerified` reset so the user must confirm their address.

```yaml
name: Onboarding new users
on: user-created
steps:
  - uses: send-verify-email
    with:
      subject: Verify your ${realm.name} account
      lifespan: "172800"
      reset_email_verification: true
      client_id: account
      redirect_uri: ${realmFullBaseUrl}/account
      message: >-
        <p>Dear ${user.firstName} ${user.lastName},</p>

        <p>An account has been created for you by your administrator.</p>

        <p><a href="${link}">Click here</a> to verify your email address, set your
        password and activate your account. This link is valid for 48 hours.</p>

        <p>Once it expires, you can still activate your account from your
        <a href="${realmFullBaseUrl}/account">account page</a>, using the username
        "${user.username}" or your email address, together with the temporary
        password set by your administrator, or through the "Forgot password" link.</p>

        <p>Best regards,<br/>The technical team</p>
```

An invitation that requires the user to set a password and verify their address when they follow
the link, sent with the theme's standard execute-actions email:

```yaml
name: Invite new users
on: user-created
steps:
  - uses: send-verify-email
    with:
      link_actions:
        - UPDATE_PASSWORD
        - VERIFY_EMAIL
```

More ready-to-post definitions are available in [`docs/examples/`](docs/examples/).

## Behavior and limitations

- **A static public base URL is required.** Workflow steps run outside of an incoming HTTP
  request, whether they are triggered by an event such as `user-created` or by a schedule, so
  there is no request URI to build the link from. The step uses the realm's `frontendUrl`, or
  Keycloak's full-URL `--hostname` when no valid realm URL is set. Workflow creation fails with an
  explicit error if neither is configured rather than emitting a broken or relative link.
- **Ineligible users are skipped.** Eligibility is delegated to
  `UserResource.verifySendEmailParams`, which requires the user to be enabled and to have an email
  address. When either check fails, the workflow engine catches and logs the error: no email is
  sent, and nothing else (user creation included) is disrupted.
- **Delivery failures do not fail the workflow.** An SMTP error is logged at `ERROR` level and the
  workflow keeps going. Watch the server log for `Failed to send verify email to user ...`.
- **`reset_email_verification` applies before sending** and is not rolled back if the send then
  fails. The user is left with `emailVerified = false` and the `VERIFY_EMAIL` required action,
  which keeps them blocked at login until a link reaches them. Re-run the workflow, or use the
  Admin API, to send a new one.
- **Custom-message mode ignores the theme's verify-email and execute-actions templates.** It
  renders the workflow notification template instead; style your HTML accordingly.

## Troubleshooting

| Symptom | Likely cause |
| --- | --- |
| `send-verify-email` is missing from the master realm's Provider info tab or from `serverinfo` | The JAR is not in `providers/`, or `bin/kc.sh build` was not re-run after copying it. |
| No email at all, and no `Failed to send verify email` error in the log | The user is disabled or has no email address (see [Behavior and limitations](#behavior-and-limitations)). |
| `Failed to send verify email to user ...` in the log | Realm SMTP settings are missing or wrong. Test them from **Realm settings → Email**. |
| `send-verify-email requires a configured Keycloak hostname` | Set a realm `frontendUrl` or configure Keycloak's `--hostname` as a full URL. |
| Links point to the wrong host (e.g. an internal address) | Set the realm's `frontendUrl`, or Keycloak's `hostname` option, to the externally reachable URL. |
| The email contains a literal `${user.something}` | Unknown variable, or a custom attribute blocked by the realm's unmanaged attribute policy. |
| `400 Bad Request` when creating the workflow | Missing or unknown `client_id`, invalid redirect URI, missing public base URL, invalid `lifespan`, unknown required action in `link_actions`, or unknown step parameter. The response body names the offending value. |

## Contributing

Contributions are welcome. See [CONTRIBUTING.md](docs/CONTRIBUTING.md) for local setup, coding
conventions, the test structure and the pull request process. Notable changes are recorded in the
[changelog](CHANGELOG.md).

## Security

Please do not report vulnerabilities through public issues. See [SECURITY.md](docs/SECURITY.md)
for the disclosure process.

## License

Distributed under the [Apache License 2.0](LICENSE).
