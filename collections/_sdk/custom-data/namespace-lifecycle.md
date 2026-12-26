---
title: "Namespace Lifecycle"
slug: "custom-data-namespace-lifecycle"
---

Every plugin that uses custom data operates within a **namespace** — an isolated PostgreSQL schema that holds the plugin's
AttributeHubs and CustomModels. During iterative development, namespaces accumulate tables, columns,
and data that can get in the way. This page explains how namespaces are created and managed, and how to use
the Canvas CLI to inspect and clean up namespaces as you work.

## Namespace Naming Rules

Namespace names use the format `org__name` (two parts separated by a double underscore). Each part must start
with a lowercase letter and contain only lowercase letters, digits, and single underscores. The total length
must not exceed **63 characters** (PostgreSQL's identifier limit).

Examples of valid names: `acme__shared_data`, `myorg__analytics`

## How Namespaces Are Created

A namespace is created automatically when the **first plugin** with `"access": "read_write"` is installed into it.
The installation process:

1. Creates a PostgreSQL schema named after the namespace
2. Establishes two authentication keys (`namespace_read_access_key` and `namespace_read_write_access_key`) — auto-generated UUIDs by default, or values supplied by the installer (see [Pre-Supplying Keys at Creation](/sdk/custom-data-sharing-data/#pre-supplying-keys-at-creation))
3. Stores the keys as secrets in the plugin
4. Creates any CustomModel tables defined by the plugin

Subsequent plugins can join the namespace with the appropriate access key. See [Sharing Data](/sdk/custom-data-sharing-data/) for details on multi-plugin namespaces.

### Installation Flow

[//]: # (COMMENTED OUT SINCE JEKYLL DOESN'T SUPPORT MERMAID)
[//]: # (```mermaid)
[//]: # (flowchart TD)
[//]: # (    A[Plugin Installation Begins] --> B{Access level?})
[//]: # ()
[//]: # (    B -->|read_write| C{Namespace exists?})
[//]: # (    B -->|read| D{Namespace exists?})
[//]: # ()
[//]: # (    C -->|No| E[Create PostgreSQL Schema])
[//]: # (    E --> F[Generate Authentication Keys])
[//]: # (    F --> G[Store Keys as Plugin Secrets])
[//]: # (    G --> H[Create Custom Tables])
[//]: # (    H --> I[✅ Plugin Installed Successfully])
[//]: # ()
[//]: # (    C -->|Yes| J{Has valid read_write key?})
[//]: # (    J -->|Yes| K[Create Custom Tables])
[//]: # (    J -->|No| L[❌ Installation Fails])
[//]: # (    K --> I)
[//]: # ()
[//]: # (    D -->|No| M[❌ Installation Fails])
[//]: # (    D -->|Yes| N{Has valid access key?})
[//]: # (    N -->|Yes| O[Ready for Read Access])
[//]: # (    N -->|No| P[❌ Installation Fails])
[//]: # (    O --> I)
[//]: # (```)

<img src="/assets/images/sdk/custom-data/installation_flowchart.jpg" width="80%">

The path depends on the declared access level and whether the namespace already exists:

| Declared Access | Namespace Exists | Key Provided | Result |
|-----------------|------------------|--------------|--------|
| `read_write` | No | Neither | Creates namespace and tables; auto-generates both keys |
| `read_write` | No | Both `namespace_read_access_key` and `namespace_read_write_access_key` | Creates namespace and tables using the supplied keys (see [Pre-Supplying Keys at Creation](/sdk/custom-data-sharing-data/#pre-supplying-keys-at-creation)) |
| `read_write` | Yes | Valid `namespace_read_write_access_key` | Plugin installed, tables created |
| `read_write` | Yes | Invalid or missing | Installation fails |
| `read` | Yes | Valid `namespace_read_access_key` | Plugin installed with read access |
| `read` | No | N/A | Installation fails |
| `read` | Yes | Invalid or missing | Installation fails |

## What Installing a Plugin Does to Existing Tables

Each time a plugin with `"access": "read_write"` is installed or redeployed, Canvas builds tables from that plugin's own model files. A plugin with `read` access creates no tables. A model whose table points at a schema other than the plugin's namespace stops the installation with an error that ends in `A plugin may only define tables within its own namespace.`

Installation only adds to the namespace:

- It creates a table for each CustomModel whose table doesn't exist yet.
- It adds a column for each field that the table doesn't have yet. New columns get no default value and no database constraints.
- It creates each index and unique constraint that the model declares, if it doesn't exist yet.

Installation never drops a table or a column, changes the type of an existing column, or deletes rows. A table or column left behind by a renamed or removed model stays in the namespace until you run [`canvas namespace reset`](#resetting-a-namespace) or [`canvas namespace drop`](#dropping-a-namespace).

A unique constraint added to a table that already holds rows can't be built if those rows already break it, and the installation fails. Remove or fix the duplicate rows, then install again.

### Plugins That Share a Namespace

Installing a plugin leaves the other plugins' tables in its namespace alone. The exception is a CustomModel with the same class name as one of theirs. A CustomModel's table is named after its class name in lowercase, with no plugin prefix (see [Basic CustomModel](/sdk/custom-data-custom-models/#basic-custommodel)). So two plugins that each define a `HealthCoach` model in one namespace share a single `healthcoach` table:

- The second plugin's installation finds the table already there and adds its own fields to it as columns, along with its indexes and unique constraints.
- A field whose column already exists keeps the column type from the earlier installation.
- Both plugins read and write the same rows.

Teams that share a namespace should agree on model class names, or share a model on purpose with identical definitions, as in [Example: Sharing CustomModels](/sdk/custom-data-sharing-data/#example-sharing-custommodels).

## Development Workflow

When developing a plugin with custom data, you'll typically iterate through cycles of changing your models,
reinstalling the plugin, and testing. Each reinstall can leave behind tables from previous iterations —
renamed models leave orphaned tables, and test data accumulates. The `canvas namespace` CLI commands let you
inspect what's in a namespace and clean it up without having to connect to the database directly.

### Typical Iteration Cycle

1. Edit your CustomModel definitions or manifest
2. Redeploy the plugin: `canvas deploy acme__my_plugin --instance dev-instance`
3. Test your changes
4. If models were renamed or removed, use `canvas namespace reset` to clean up orphaned tables
5. Repeat

## CLI Commands

All namespace commands require a running Canvas instance. Pass `--host` to specify which instance to connect to. When you're signed in to Canvas Platform and it manages the instance, the commands go through Canvas Platform. When you're not signed in, or for `localhost`, they connect with the [instance API credentials](/sdk/canvas_cli/#instance-api-credentials-credentialsini-deprecated) in `~/.canvas/credentials.ini`, which are deprecated, with support ending on December 14, 2026. Signed in, an instance Canvas Platform does not manage is refused until you sign out with `canvas logout`. See [Which instances go through Canvas Platform](/sdk/canvas_cli/#which-instances-go-through-canvas-platform). The dry run and confirmation steps below work the same either way, except for the extra confirmation on a production instance.

Through Canvas Platform, two cases differ from a direct connection:

- If the instance runs a Canvas release that can't manage namespaces through Canvas Platform yet, the CLI says so and explains how to sign out and use `credentials.ini` until the instance updates.
- A `reset` or `drop` with `--execute` waits up to 90 seconds for an answer. If none arrives, the connection drops, or a gateway answers with a 502 or 504 error in its place, the CLI reports that it can't tell whether the namespace changed, because the instance may still finish the work. Run `canvas namespace inspect <namespace> --host <instance>` to check before you retry.

### Listing Namespaces

See all custom data namespaces on an instance:

```bash
canvas namespace list --host dev-instance
```

Output shows each namespace with its total table count and the number of custom (non-system) tables:

```text
acme_corp__shared_data    tables: 7    custom: 3
acme_corp__analytics      tables: 5    custom: 1
```

### Inspecting a Namespace

View the tables and columns in a specific namespace:

```bash
canvas namespace inspect acme_corp__shared_data --host dev-instance
```

Output separates system tables (managed by the framework) from custom tables (defined by your plugin),
and shows column details for custom tables:

```text
Namespace: acme_corp__shared_data

System tables:
  namespace_auth       ~2 rows
  schema_version       ~2 rows
  custom_attribute     ~150 rows
  attribute_hub        ~3 rows

Custom tables:
  customnote   ~25 rows
    dbid     bigint    not null
    title    text      nullable
    body     text      nullable
  specialty    ~8 rows
    dbid     bigint    not null
    name     character varying    nullable
```

This is useful for verifying that your models were created correctly after installation, or for understanding
what's in a namespace before deciding whether to reset or drop it.

### Resetting a Namespace

Reset drops your custom tables and truncates the data in system tables, but preserves the namespace itself
and its authentication keys. This is the right choice when you want to start fresh with your models
while keeping the namespace intact for reinstallation.

By default, reset runs in **dry-run mode** and only shows what would happen:

```bash
canvas namespace reset acme_corp__shared_data --host dev-instance
```

```text
Namespace: acme_corp__shared_data

Custom tables to drop:
  customnote    ~25 rows
  specialty     ~8 rows

Data tables to truncate:
  custom_attribute    ~150 rows
  attribute_hub       ~3 rows

This is a dry run. To execute, re-run with --execute
```

To actually perform the reset, add `--execute`. The prompt names the instance the command acts on, because a namespace has the same name on every instance your plugin runs on. Confirm by typing the full namespace name:

```bash
canvas namespace reset acme_corp__shared_data --host dev-instance --execute
```

```text
This will reset namespace 'acme_corp__shared_data' on dev-instance. This cannot be undone.
Type the full namespace name to confirm: acme_corp__shared_data

Namespace 'acme_corp__shared_data' has been reset.
  Dropped tables: customnote, specialty
  Truncated tables: custom_attribute, attribute_hub
```

Through Canvas Platform, the prompt names the instance by its slug. With `credentials.ini`, it names the host.

On an instance that Canvas Platform marks as production, the prompt adds `(PRODUCTION)` after the instance name and also asks you to type the instance slug:

```text
This will reset namespace 'acme_corp__shared_data' on acme-prod (PRODUCTION). This cannot be undone.
Type the full namespace name to confirm: acme_corp__shared_data
Type the instance slug to confirm: acme-prod
```

If either entry doesn't match, the CLI aborts without changing the namespace.

After a reset, reinstall your plugin to recreate the tables with your updated model definitions.

### Dropping a Namespace

Drop removes the entire namespace — the schema, all tables, all data, and all authentication keys.
Use this when you want to completely remove a namespace and start over, or when you're done
with a development namespace and want to clean up.

Dry-run mode (default):

```bash
canvas namespace drop acme_corp__shared_data --host dev-instance
```

```text
Namespace: acme_corp__shared_data

All tables that will be dropped:
  attribute_hub        ~3 rows
  custom_attribute     ~150 rows
  customnote           ~25 rows
  schema_version       ~4 rows
  namespace_auth       ~2 rows
  specialty            ~8 rows

This is a dry run. To execute, re-run with --execute
```

To execute:

```bash
canvas namespace drop acme_corp__shared_data --host dev-instance --execute
```

Drop asks for the same confirmation as reset, including the instance slug on a production instance.

After a drop, the next plugin installation with that namespace name will create it from scratch,
generating new authentication keys. Any other plugins that were sharing the namespace will need
to be reconfigured with the new keys.

## Uninstalling and Reinstalling a Plugin

Uninstalling a plugin **deletes its secrets**, including the system-generated `namespace_read_access_key`
and `namespace_read_write_access_key`. The namespace schema and its data, however, **survive the uninstall**.
This is by design: uninstalling a plugin should never destroy custom data, and a namespace shared by multiple
plugins must not be torn down while another plugin is still using it.

A plugin deployed with [`canvas deploy`](/sdk/canvas_cli/#canvas-deploy) keeps its access across an uninstall: Canvas
Platform holds the namespace's keys and sends them with every install, so the next deploy restores them. The rest of
this section applies to plugins installed with the deprecated `canvas install`.

Because the namespace still exists, reinstalling the plugin does **not** regenerate the keys — key generation
only happens when the namespace is first created. The reinstalled plugin is therefore left without valid access
keys and cannot read or write its own data, even though configuring the secrets appeared to succeed.

This applies in production as well as during development. To avoid getting stuck:

- **Before uninstalling**, copy the namespace keys from the Canvas admin UI into an external secret store such
  as 1Password. On reinstall, set them back as plugin secrets and the plugin regains access immediately. (To
  find the keys: open the Canvas admin UI, find the plugin that created the namespace, and read the
  `namespace_read_access_key` / `namespace_read_write_access_key` secret values.)
- **If the keys are already lost**, run `canvas namespace drop <namespace> --host <instance> --execute` to remove
  the namespace, then reinstall. Installation recreates the namespace and generates fresh keys. Any other plugins
  that were sharing the namespace must be reconfigured with the new keys.

## When to Reset vs. Drop

| Scenario | Command |
|----------|---------|
| You renamed or removed a CustomModel and want to clean up the old table | `reset` |
| Test data has accumulated and you want a clean slate | `reset` |
| You changed your namespace name in the manifest | `drop` the old, then reinstall |
| You're done developing and want to remove all traces | `drop` |
| Other plugins share this namespace and you want to preserve their access | `reset` (keys are preserved) |
| You want to regenerate the namespace authentication keys | `drop`, then reinstall |
| You uninstalled a plugin and a reinstall can't access its data (keys were deleted) | `drop`, then reinstall — or restore the saved keys |

## See Also

- [Quick Start](/sdk/custom-data-quick-start/) - Get started with custom data in 10 minutes
- [CustomModels](/sdk/custom-data-custom-models/) - Define structured database tables
- [Sharing Data](/sdk/custom-data-sharing-data/) - Share data between plugins
- [Testing](/sdk/custom-data-testing/) - Automated tests for custom data
- [Design Considerations](/sdk/custom-data-design-considerations/) - Choosing the right approach

<br/>
<br/>
<br/>
