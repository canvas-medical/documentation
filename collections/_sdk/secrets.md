---
title: "Managing Variables"
slug: "secrets"
hidden: false
---

Canvas provides a secure key-value store that lets your plugins access configuration data — including sensitive secrets such as API tokens — without hardcoding values into source files. Configuration values are declared in your plugin's [`CANVAS_MANIFEST.json`](/sdk/canvas_manifest/#variables) as **variables**, set at install time or through the Admin UI, and read from `self.secrets` at runtime.

Each variable can be marked **sensitive** (treated like a secret: not displayed in admin or CLI listings) or **non-sensitive** (a regular configuration value, displayed in plaintext for verification). All variable values are write-only through the CLI and API.


### Declaring Variables in `CANVAS_MANIFEST.json`

Variables are declared in your plugin's `CANVAS_MANIFEST.json` file under the top-level `variables` field. Each variable is an object with a `name` and an optional `sensitive` flag (defaults to `false`). Variables marked as `sensitive: true` are write-only and behave like secrets. These declared variables become available for configuration in the Canvas Admin UI when the plugin is installed.

```json
{
  "sdk_version": "0.1.4",
  "plugin_version": "0.0.1",
  "name": "live_notifications",
  "description": "Edit the description in CANVAS_MANIFEST.json",
  "components": {
    "handlers": [
      {
        "class": "live_notifications.handlers.my_handler:Handler",
        "description": "A handler that does xyz..."
      }
    ]
  },
  "variables": [
    {"name": "API_TOKEN", "sensitive": true},
    {"name": "WEBHOOK_URL"},
    {"name": "LOG_LEVEL", "sensitive": false}
  ],
  "tags": {}
}
```

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `name` | string | Yes | The variable name used in your plugin code |
| `sensitive` | boolean | No | When `true`, marks the variable as sensitive for display purposes (default: `false`) |

#### Legacy `secrets` array (deprecated)

The flat `secrets` array is still accepted for backwards compatibility:

```json
"secrets": ["API_TOKEN"]
```

It emits a deprecation warning during `canvas validate-manifest`. Canvas Platform treats every name in the list as a sensitive variable. To keep ordinary settings readable in Admin, move them to the `variables` schema with `sensitive: false` on the plugin's `main` branch before you deploy it or run `canvas config set` (see [Making a sensitive variable readable](#making-a-sensitive-variable-readable)).

{% include alert.html type="warning" content="<b>Deprecation Notice:</b> The legacy <code>secrets</code> array format is deprecated. Use the <code>variables</code> format shown above instead. The legacy format will continue to work but displays a deprecation warning during <code>canvas validate-manifest</code>." %}

> ⚠️ **Values become sensitive on the first Canvas Platform deploy of a legacy manifest.** A value set before Canvas Platform managed the plugin keeps the sensitivity it had on the instance until Platform deploys or configures the plugin. If the plugin's manifest still uses the `secrets` array at that point, its values are stored as sensitive and hidden in Admin, and they stay sensitive after a rollback.


### Configuring Variables from the CLI

Set values with [`canvas config set`](/sdk/canvas_cli/#canvas-config-set), passing `KEY=value` pairs. Each value takes the sensitivity declared in the manifest at the head of the plugin's `main` branch on Canvas Platform, whichever branch you deployed from. Once a value is stored as sensitive, it stays sensitive: a later manifest that declares it `sensitive: false` does not change it, and Canvas Platform refuses to deploy that version until the value is cleared and set again.

For a plugin deployed with [`canvas deploy`](/sdk/canvas_cli/#canvas-deploy), Canvas Platform stores the values for each instance and a configure deployment brings them to the running plugin:

```console
$ canvas config set acme__my_plugin API_TOKEN=abc123 LOG_LEVEL=info --instance acme-staging
```

Values stored for an instance before the plugin is installed there wait for its first deploy, so a plugin that needs a value from its first run can have it set first:

```console
$ canvas deploy my-plugin/acme__my_plugin --push-only
$ canvas config set acme__my_plugin API_TOKEN=abc123 --instance acme-staging
$ canvas deploy my-plugin/acme__my_plugin --instance acme-staging
```

Clear a value with [`canvas config unset`](/sdk/canvas_cli/#canvas-config-unset):

```console
$ canvas config unset acme__my_plugin LOG_LEVEL --instance acme-staging
```

For a plugin Canvas Platform manages, when `config set` or `config unset` adds, changes, or clears a value, the instance reloads the plugin so it reads the new values, then sends a [`PLUGIN_UPDATED`](/sdk/events/#other-events) event. Respond to that event to rebuild anything your plugin derives from `self.secrets`, such as a cached client. A command that leaves every value as it was sends no event. The event follows the reload by a few seconds, but if the reload is slow, the plugin can still have its old values when it handles the event.

{% include alert.html type="warning" content="<b>Deprecated:</b> <code>canvas install --secret</code> and <code>--variable</code> set values while installing straight onto an instance with <code>credentials.ini</code>. Support ends on December 14, 2026; see <a href='/guides/upgrading-to-canvas-platform/'>Upgrading to Canvas Platform</a>." %}

#### Listing configured values

Run `canvas config list <plugin_name>` to see which variables are configured for a plugin. Each variable is rendered as `[set]` or `[not set]`, with a `(sensitive)` annotation for sensitive variables. Values themselves are never displayed in the listing.

```console
$ canvas config list my_plugin
  API_TOKEN  [set]  (sensitive)
  LOG_LEVEL  [not set]
```

To read a non-sensitive value, use the Django Admin UI (access is gated by managing-user permissions). Sensitive values cannot be read back in Admin or the CLI.

> _The `--variable` flag, `canvas config list` sensitive marking, and Admin UI masking require Canvas CLI 0.146.0 or newer. Upgrade with `pip install --upgrade canvas`._

#### Making a sensitive variable readable

A value stored as sensitive stays sensitive until it is cleared and set again. To make an ordinary setting readable in Admin, for example after deploying a plugin whose manifest still used the legacy `secrets` array:

1. Note the setting's current value. It can't be read back once it is sensitive, and clearing it removes it.
2. Merge a manifest that declares the setting `sensitive: false` into the plugin's `main` branch on Canvas Platform.
3. Clear the setting: `canvas config unset acme__my_plugin LOG_LEVEL --instance acme-staging`. You can list several settings in one command.
4. Set it again: `canvas config set acme__my_plugin LOG_LEVEL=info --instance acme-staging`. Admin keeps showing it as sensitive until the next step, because the running version still declares it sensitive.
5. Deploy the new version from `main`.

The plugin has no value for a setting between steps 3 and 4. Leave credentials sensitive.


### Configuring Variables in the Admin UI

After install you can also set values through the Admin interface.

Navigation path:
`Home` › `Plugin_IO` › `Plugins` › `(your plugin)`

Or, go directly to:

```generic
https://<your_canvas_instance>/admin/plugin_io/plugin/<plugin_id>/change/
```
On this page, you will find input fields for each variable defined in your manifest. Sensitive values display as `SENSITIVE` and are no longer rendered in the form HTML — submit a new value to overwrite, or leave the field blank to keep the existing value. Non-sensitive values display their current value and can be edited inline.

<div style="text-align:center;">
  <img src="/assets/images/sdk/secrets/plugins_secrets_settings_with_permissions.png" alt="Setting plugin variables" width="100%">
</div>

Sensitive variables can be protected by managing user permissions. Only users explicitly assigned as "managing users" for a plugin can see its variables section or overwrite its sensitive variables (as well as other sensitive settings like the plugin package file download link). Other users can see basic plugin details and enable or disable plugins, but they will not be able to access or change sensitive variable values. To add or remove managing users for a plugin, use the "Managing users" section on the plugin detail page in the Admin UI. This ensures that sensitive configuration, such as API tokens, remains visible only to authorized personnel.


### Accessing Variables in Your Plugin

All variables — sensitive and non-sensitive alike — are exposed to your plugin code through `self.secrets`, a Python dictionary keyed by variable name:

```python
from canvas_sdk.handlers import BaseHandler
from canvas_sdk.effects import Effect

class MyHandler(BaseHandler):
    def compute(self) -> list[Effect]:
        api_token = self.secrets["API_TOKEN"]
        webhook_url = self.secrets["WEBHOOK_URL"]
        log_level = self.secrets["LOG_LEVEL"]
        ...
```

This access pattern is unchanged from earlier Canvas versions, so migrating a plugin from the legacy `secrets:` array to the new `variables:` schema requires no handler code changes.

<!-- source: discussion #618 -->
> **Both steps are required.** `self.secrets["KEY"]` returns a value only after you have:
>
> 1. Declared the key in `CANVAS_MANIFEST.json`.
> 2. Set a value for it, with the CLI or on the plugin configuration page in the Admin UI (`/admin/plugin_io/plugin/`).
>
> If either step is missing, the lookup returns no value.

<!-- source: discussion #1415 -->
### Configuring SimpleAPI credentials

A SimpleAPI route that authenticates with [`APIKeyAuthMixin`](/sdk/handlers-simple-api-http/#authentication-mixins) reads its key from the `simpleapi-api-key` secret, unless the route sets a different name in `API_KEY_SECRET_NAME`. Declare that secret, set its value in the secrets Admin UI, then send the **same** value in the `Authorization` header of each request to the route. If the configured secret and the header value do not match, or the secret has no value set, the endpoint responds with `401 Unauthorized` ("Provided credentials are invalid").
