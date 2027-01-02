---
title: "Canvas CLI"
---

{% include alert.html type="warning" content="The Canvas CLI signs in with <a href='#signing-in-to-canvas-platform'><code>canvas login</code></a> and ships plugins with <a href='#canvas-deploy'><code>canvas deploy</code></a>. Instance API credentials in <code>credentials.ini</code> and <code>canvas install</code> are deprecated, and support for them ends on <b>December 14, 2026</b>. See <a href='/guides/upgrading-to-canvas-platform/'>Upgrading to Canvas Platform</a>." %}

## Getting Started

### Installation using `pip`

To install the Canvas CLI using `pip`, execute `pip install canvas`. Python 3.11–3.15 (`>=3.11, <3.16`) is required.

On Python 3.15, installing `canvas` also requires a C++ compiler. The `snowflake-connector-python` package that `canvas` depends on publishes no Python 3.15 wheels, so the installer builds it from source.

To upgrade the Canvas CLI if you installed using `pip`, execute `pip install --upgrade canvas`.

### Installation using `uv`

To install the Canvas CLI using `uv`, execute `uv tool install canvas`. `uv` will find or procure an acceptable Python version. If it uses Python 3.15, the install needs a C++ compiler, as described in [Installation using `pip`](#installation-using-pip).

To upgrade the Canvas CLI if you installed using `uv`, execute `uv tool upgrade canvas`.

### Installing the plugin runner's packages

`canvas` installs the CLI and what [`canvas validate`](#canvas-validate) and [`canvas deploy`](#canvas-deploy) need to load a plugin in the sandbox. The packages a running plugin runner uses come with the `runner` extra. Install it when you:

- Run plugins on your machine with `canvas run-plugin`, `canvas run-plugins`, or `canvas emit`. Without the extra, these commands exit with code 1 and print the command that installs it.
- [Validate](#sandbox-load-validation) or deploy a plugin that imports a package only the extra installs, such as `snowflake.connector`, `rapidfuzz`, `defusedxml`, or `jwt`, or that uses the SDK's Stripe client or HTML sanitizer.

```console
$ pip install 'canvas[runner]'
```

With `uv`, execute `uv tool install 'canvas[runner]'`. The [`test-utils` extra](/sdk/testing-utils/#plugin-testing-with-pytest) for plugin test suites includes the runner's packages.

### Signing in to Canvas Platform

The Canvas CLI signs in to [Canvas Platform](https://platform.canvasmedical.com), which hosts each plugin's git repository and deploys it to the instances your organizations manage. Sign in once per machine:

```console
$ canvas login
Signed in to https://platform.canvasmedical.com as you@example.com.
  Acme Health (acme): plugin prefix acme__
```

`canvas login` opens your browser and also prints the sign-in URL, for a machine without a browser. Once you approve or decline the sign-in, the browser tab ends on a Canvas Platform page that says whether you signed in, and you can close it. The command then lists each organization you belong to with its plugin prefix. The session is stored in `~/.canvas/platform-credentials.json`, readable only by you, and refreshes itself. `canvas logout` revokes it. A CI/CD pipeline signs in with a [service account](#service-accounts-for-cicd) instead.

A plugin's name is used for the manifest `name`, the package folder and its imports. It starts with a lowercase letter, holds only lowercase letters, digits and underscores, and is at most 255 characters. A plugin that already runs on your instances under a name outside that rule, such as one with hyphens or uppercase letters, keeps its name: `canvas deploy` deploys it as long as one of your organizations publishes a plugin of exactly that name on Canvas Platform. We recommend naming a plugin with your organization's prefix, `<org prefix>__<package>` (for example `acme__intake`), which [`canvas init`](#canvas-init) does for you.

The organization that publishes a plugin is its manifest [`publisher`](/sdk/canvas_manifest/#top-level-fields), the organization slug that `canvas login` lists in parentheses (`acme` above). [`canvas deploy`](#canvas-deploy) chooses the publisher when the manifest has none.

`canvas login --platform <url>` or the `CANVAS_PLATFORM_URL` environment variable points the CLI at a platform other than https://platform.canvasmedical.com, and later commands keep using the platform you last signed in to.

[`canvas whoami`](#canvas-whoami) shows which platform the CLI is using, why, and who you are signed in as there:

```console
$ canvas whoami
Platform: https://platform.canvasmedical.com (from your last `canvas login`)
Signed in as you@example.com (browser session from `canvas login`)
  Acme Health (acme): plugin prefix acme__, can push, deploy, configure, uninstall
```

**You are now ready to use the Canvas CLI.** Continue with [`canvas init`](#canvas-init) and [`canvas deploy`](#canvas-deploy).

### Service accounts for CI/CD

The Canvas CLI supports service accounts for automated pipelines such as GitHub Actions, GitLab CI or any other CI/CD system. A service account is an identity that belongs to your organization rather than to a person, so a pipeline that publishes and deploys plugins keeps working when the person who set it up leaves, and Canvas Platform's audit log names the service account behind each push and deploy. A pipeline signs in with the account's token instead of `canvas login`, which needs a browser.

**Create a service account.** An Organization admin, Plugin developer or Deploy manager creates one on the Credentials page in Canvas Platform. A service account can hold the Plugin developer and Deploy manager roles. An Organization admin can give it either role; a Plugin developer or Deploy manager can give only the roles they hold, so a Plugin developer cannot create an account that deploys. Its token is shown once and is valid for a year.

**Use it in a pipeline.** Store the token as a secret in your CI/CD system and expose it to the job as the `CANVAS_PLATFORM_TOKEN` environment variable. No `canvas login` step is needed:

```yaml
- uses: actions/checkout@v4
  with:
    fetch-depth: 0
- run: pip install canvas
- run: canvas deploy my-plugin/acme__my_plugin --instance acme-staging --yes
  env:
    CANVAS_PLATFORM_TOKEN: {% raw %}${{ secrets.CANVAS_PLATFORM_TOKEN }}{% endraw %}
```

- Check out the full history (`fetch-depth: 0` in GitHub Actions). `canvas deploy` pushes the checkout to the plugin's repository on Canvas Platform, and git refuses to push a shallow clone to a repository that lacks its history. [`--snapshot`](#deploying-from-a-larger-repository) pushes a new commit instead and needs no git identity. Give it full history too, without file contents if the repository is large (`fetch-depth: 0` with `filter: blob:none`): its rollback check needs the commit `main` was last deployed from, and it skips that check in a shallow checkout.
- The push to Canvas Platform's `main` is not forced, so it is refused when Canvas Platform's `main` has a commit the checkout lacks, such as one a developer deployed from their machine without pushing it to the repository the pipeline checks out. Once a pipeline deploys a plugin, deploy it only from the pipeline.

- When `CANVAS_PLATFORM_TOKEN` is set, every command uses it in place of a `canvas login` session, including the git pushes `canvas deploy` makes. It takes precedence over a session already stored on the machine, so a runner always acts as its service account.
- `--yes` commits uncommitted changes without prompting. A deployment that needs consent for another plugin's custom data exits non-zero and lists the requests, because only a person at a terminal answers those.
- `CANVAS_PLATFORM_URL` points the job at a platform other than https://platform.canvasmedical.com.

**Rotate or revoke it.** The token does not refresh. Rotating it on the Credentials page ends the old token, and revoking the service account ends it for good; either way the CLI's next request says that Canvas Platform did not accept `CANVAS_PLATFORM_TOKEN`. `canvas logout` signs out only a browser session and leaves the token alone.

### Instance API credentials (`credentials.ini`): deprecated

{% include alert.html type="warning" content="<b>Deprecated:</b> authenticating the Canvas CLI with OAuth client credentials in <code>~/.canvas/credentials.ini</code>, and installing plugins with <code>canvas install</code>, are deprecated. Support ends on <b>December 14, 2026</b>. Sign in with <a href='#signing-in-to-canvas-platform'><code>canvas login</code></a> and deploy with <a href='#canvas-deploy'><code>canvas deploy</code></a> instead. <a href='/guides/upgrading-to-canvas-platform/'>Upgrading to Canvas Platform</a> walks through the switch." %}

With `credentials.ini`, the CLI authenticates to each instance with an OAuth client registered on that instance. `canvas install` always authenticates this way. `enable`, `disable`, `config list`, `config set`, `config unset`, `uninstall`, `list`, `logs` and the `namespace` commands use it when you're not signed in to Canvas Platform, and for `localhost`. Signed in, they refuse a plugin or instance Canvas Platform does not manage, so sign out with `canvas logout` to reach it with `credentials.ini`. Keep `credentials.ini` while you still work with plugins or instances that Canvas Platform does not manage.

From midnight UTC on December 14, 2026, Canvas instances refuse the commands among these that change a plugin directly: `canvas install`, `enable`, `disable`, and `config set`, `config unset` and `uninstall` for a plugin Canvas Platform does not manage. Each one fails with an error that points to `canvas deploy`. `list`, `config list`, `logs` and the `namespace` commands keep working with `credentials.ini`.

A machine can hold both a Canvas Platform sign-in and `credentials.ini` at once. The CLI picks per plugin for plugin commands, as described in [Which plugins go through Canvas Platform](#which-plugins-go-through-canvas-platform), and per instance for instance commands, as described in [Which instances go through Canvas Platform](#which-instances-go-through-canvas-platform).

The file has a section for each Canvas instance subdomain, with that instance's `client_id` and `client_secret`. For example, if your Canvas instance URL is `https://buttered-popcorn.canvasmedical.com/`, its section is `[buttered-popcorn]`. [Customer Authentication](/api/customer-authentication/#registering-a-third-party-application-on-canvas) explains how to register a client.

**Example:**

```ini
[buttered-popcorn]
client_id=butter
client_secret=salt

[dev-buttered-popcorn]
client_id=devbutter
client_secret=devsalt
is_default=true

[localhost]
client_id=localclientid
client_secret=localclientsecret
```

You can define your default host with `is_default=true`. If no default is explicitly defined, the Canvas CLI will use the first instance in the file as the default for each of the CLI commands.

### Deprecation notices

`canvas install` prints a deprecation warning each time it installs onto a Canvas instance at canvasmedical.com. It prints none for a preview environment such as `https://pull-x.preview.canvasmedical.com`, for `localhost`, or for another host outside canvasmedical.com. `canvas list`, `logs`, `enable`, `disable`, `config list`, `config set`, `config unset`, `uninstall` and the `namespace` commands print the warning each time they connect to a Canvas instance with `credentials.ini`. `list`, `logs` and the `namespace` commands print no deprecation notice for `localhost` or another host that is not a Canvas instance, because `canvas login` can't serve those hosts. The plugin commands skip the notice for such a host too, whether you name it with `--host` or `--instance` or it's the default host in `credentials.ini`. Separately, at most once a day, any command, `canvas install` included, prints a notice that authentication and deployment are changing, with a link to the migration steps. All of these notices go to standard error, so they do not interfere with piped or redirected output.

### Which plugins go through Canvas Platform

`canvas enable`, `canvas disable`, `canvas config list`, `canvas config set`, `canvas config unset` and `canvas uninstall` work for plugins Canvas Platform manages and for plugins installed straight onto an instance, and each decides per plugin:

- When the target is `localhost` or another host that is not a Canvas instance, the command goes straight to that host with its `credentials.ini` client, signed in or not, without asking Canvas Platform. The target is every host you name with `--host` or `--instance`, or, with neither option, the default host in `credentials.ini`. For example, with a `[localhost]` default, `canvas enable acme__intake` enables the plugin on `localhost`, even when Canvas Platform has it installed on `acme`.
- On a machine that is not signed in, the command goes straight to the instance with its `credentials.ini` client.
- Signed in with `canvas login` or a [service account token](#service-accounts-for-cicd), the CLI asks Canvas Platform for the plugin, whatever its name. If Canvas Platform manages it, the command goes through Canvas Platform, and each `--instance` must be one Canvas Platform manages in your list of instances. Any other plugin aimed at a Canvas instance, or named with no `--instance`, no `--host` and no default host in `credentials.ini`, is refused, and so is an `--instance` outside your list. The refusal comes with the way to sign out: `canvas logout`, or unsetting `CANVAS_PLATFORM_TOKEN` when a service account token is in use.

When more than one organization publishes a plugin with the same name, `--instance` chooses the one installed on that instance. Without `--instance`, Canvas Platform chooses the one your organization publishes. The `config` commands list, set and unset the variables of the plugin Canvas Platform chose. When Canvas Platform can't choose, the command stops and names the publishers. Pass `--instance` with an instance that plugin is installed on to choose it. Every `--instance` in one command must resolve to the same publisher, so to work with two publishers' plugins of that name, run the command once per publisher.

To work with a plugin Canvas Platform does not manage on a Canvas instance, sign out first. `credentials.ini` keeps working for those plugins until December 14, 2026.

`--instance` names the target instances for either kind of plugin, and you can repeat it. For a plugin Canvas Platform does not manage, the CLI connects to each `--instance` directly with its `credentials.ini` client. `--host` names a single instance instead, and without either option the command uses the default host from `credentials.ini`; pass `--instance` or `--host`, not both. For a plugin Canvas Platform manages, the CLI refuses `--host`.

Until December 14, 2026, an instance accepts direct writes for every plugin, including one Canvas Platform deployed. A `canvas install`, `config set`, `config unset` or `uninstall` that goes straight to the instance changes that instance's copy of the plugin. The next deploy from Canvas Platform installs its own revision over it and replaces the plugin's variables with the values Canvas Platform stores. Canvas Platform can also deploy over a plugin first installed with `canvas install`.

git signs in to Canvas Platform's git server through `canvas git-credential`, a hidden command that `canvas deploy`, `canvas init` and `canvas clone` register as the repository's credential helper. It mints a one-hour git token for the plugin and publisher named in the repository path.

### Which instances go through Canvas Platform

`canvas list`, `canvas logs` and the `canvas namespace` commands act on a whole instance, and each decides per instance:

- When you're signed in with `canvas login` or a [service account token](#service-accounts-for-cicd), and the instance is one Canvas Platform manages in your list of instances, the command goes through Canvas Platform.
- Signed in, any other Canvas instance is refused with the way to sign out: `canvas logout`, or unsetting `CANVAS_PLATFORM_TOKEN` when a service account token is in use.
- When you're not signed in, or for `localhost` and other hosts that are not Canvas instances, the command connects to the instance with its `credentials.ini` client.

To work with an instance Canvas Platform does not manage, sign out first. `credentials.ini` keeps working for those instances until December 14, 2026.

When Canvas Platform refuses a command for a managed instance, the CLI prints Canvas Platform's reason and exits. It doesn't retry with `credentials.ini`. To run the command against the instance with `credentials.ini` instead, sign out with `canvas logout`, or unset `CANVAS_PLATFORM_TOKEN` when a service account token is in use.

## Update Notifications

The Canvas CLI automatically checks [PyPI](https://pypi.org/project/canvas/) for newer versions. If an update is available, a notice is printed to standard error after the command output:

```shell
[notice] A newer version of canvas is available (0.112.0 → 0.113.0). Upgrade with: pip install --upgrade canvas
```

- The check runs at most once every 12 hours; the result is cached locally to avoid unnecessary network requests.
- Because the notice is printed to standard error, it will not interfere with piped or redirected command output.
- To disable update checks, set the environment variable `CANVAS_NO_UPDATE_CHECK=1`.

<!-- source: discussion #611 -->
## Checking the SDK/runtime version on an instance

`canvas --version` reports the version of the locally installed CLI. To find the SDK/runtime version actually running on a given Canvas instance — useful when verifying that an expected SDK change is live — import `version` from `canvas_sdk.handlers.base` inside a plugin running on that instance:

```python
from canvas_sdk.handlers.base import version
from logger import log

log.info(f"SDK version: {version}")
```

## Usage

```console
$ canvas [OPTIONS] COMMAND [ARGS]...
```

**Options**:

- `--version`
- `--help`: Show this message and exit.

## Commands

- `login`: Sign in to Canvas Platform through your browser
- `logout`: Sign out of Canvas Platform
- `whoami`: Show which Canvas Platform you are signed in to, and as whom
- `init`: Create a new plugin
- `deploy`: Publish a plugin to Canvas Platform and deploy it
- `clone`: Clone a plugin's repository from Canvas Platform
- `uninstall`: Uninstall a plugin
- `enable`: Enable a plugin
- `disable`: Disable a plugin
- `list`: List all plugins from a Canvas instance
- `validate`: Validate a plugin's manifest and that all handlers load in the sandbox
- `validate-manifest`: Validate the Canvas Manifest json file
- `logs`: Listen and print log streams from a Canvas instance
- `config list`: List plugin variables
- `config set`: Set plugin variables
- `config unset`: Clear plugin variables
- `install`: Install a plugin into a Canvas instance (deprecated; use `deploy`)

### `canvas login`

Sign in to Canvas Platform through your browser (OAuth authorization code with PKCE). The sign-in URL is also printed, for a machine without a browser. See [Signing in to Canvas Platform](#signing-in-to-canvas-platform).

**Usage**:

```console
$ canvas login [OPTIONS]
```

**Options**:

- `--platform TEXT`: Canvas Platform URL. Defaults to `$CANVAS_PLATFORM_URL`, the platform you last signed in to, or https://platform.canvasmedical.com
- `--help`: Show this message and exit.

### `canvas logout`

Revoke this machine's Canvas Platform session and delete its stored tokens. A [service account token](#service-accounts-for-cicd) in `CANVAS_PLATFORM_TOKEN` is left alone, and the command says that commands still act as that account.

**Usage**:

```console
$ canvas logout [OPTIONS]
```

**Options**:

- `--platform TEXT`: Canvas Platform URL
- `--help`: Show this message and exit.

### `canvas whoami`

Show the Canvas Platform the CLI uses and where that choice came from (`--platform`, `CANVAS_PLATFORM_URL`, your last `canvas login`, or the default), then the account it signs in as, whether the credential is a browser session or a [service account token](#service-accounts-for-cicd), and each organization's plugin prefix and what you can do there. When `CANVAS_PLATFORM_TOKEN` is set alongside a stored session, it says the token takes precedence.

`whoami` asks Canvas Platform, so a revoked or expired credential is reported rather than shown as signed in. It never prints a token, so it is safe to run in a CI job's log. It exits non-zero when you are not signed in, with the `canvas login` command to run.

**Usage**:

```console
$ canvas whoami [OPTIONS]
```

**Options**:

- `--platform TEXT`: Canvas Platform URL
- `--help`: Show this message and exit.

### `canvas init`

Create a new plugin. Signed in to Canvas Platform, the package is named `<org prefix>__<package>`, the manifest's `publisher` is set to the publishing organization, and the plugin is registered with Canvas Platform and given a git repository whose `origin` is Canvas Platform, ready for `canvas deploy`. Signed out, the package is named from the project name alone, and `init` creates it without registering it or giving it a git repository. Run `canvas login` and then `canvas init` for a registered plugin. Run [`canvas whoami`](#canvas-whoami) first if you are unsure which platform you are signed in to.

**Usage**:

```console
$ canvas init [OPTIONS] [PLUGIN_TYPE]
```

**Arguments**:

- `PLUGIN_TYPE`: `handler` (default) or `application`

**Options**:

- `--org TEXT`: Organization that publishes the plugin, when you can publish in several. Without it, `init` asks.
- `--help`: Show this message and exit.

### `canvas deploy`

Publish a plugin's code to Canvas Platform and deploy it to one or more instances. With `--plugin`, deploy one or more plugins already on Canvas Platform in one deployment instead, without a plugin folder or a push. They deploy at released versions, or with `--ref` at a branch or tag they share.

**Usage**:

```console
$ canvas deploy [OPTIONS] PLUGIN_DIR
$ canvas deploy --plugin [PUBLISHER/]NAME@VERSION [--plugin ...] [OPTIONS]
$ canvas deploy --plugin [PUBLISHER/]NAME [--plugin ...] --ref REF [OPTIONS]
```

**Arguments**:

- `PLUGIN_DIR`: Path to the plugin package, the folder that holds `CANVAS_MANIFEST.json`. Required unless you pass `--plugin`, and left out when you do.

**Options**:

- `--plugin TEXT`: A plugin already on Canvas Platform to deploy, written `[<publisher>/]<name>@<version>` for a released version, such as `canvas-medical/scribe_core@2.0.0`. The version is one exact version in its normal form. Without a publisher, Canvas Platform finds the plugin by name. Repeatable; every `--plugin` goes out in one deployment. With `--ref`, write each one as `[<publisher>/]<name>`, with no version, and every `--plugin` deploys at that ref. Takes no `PLUGIN_DIR`, `--no-push`, `--push-only`, `--snapshot`, or `--branch`. See [Deploying released plugins together](#deploying-released-plugins-together) and [Deploying several plugins at one ref](#deploying-several-plugins-at-one-ref).
- `--instance TEXT`: Instance slug to deploy to, repeatable. Without it, `deploy` targets the only instance you can deploy to, and otherwise lists the choices.
- `--ref TEXT`: Deploy a pushed branch, tag or full commit SHA as-is, without pushing. With `--plugin`, every named plugin deploys at this ref, and with more than one `--plugin` the ref is a branch or tag they share. Canvas Platform deploys a commit that isn't on `main`, such as one pushed with `--branch`, only to your organization's [test instances](/guides/designating-test-instances/). When any instance you name isn't one of them, nothing is deployed, and `deploy` exits non-zero with a message that names your organization's test instances, or says it has none.
- `--no-push`: Deploy the pushed `main` as-is, without pushing.
- `--push-only`: Push HEAD to `main`, or to the `--branch` branch, without deploying it to any instance, so the plugin's code and its [catalog listing](/sdk/canvas_manifest/#catalog) are updated on Canvas Platform. Takes no `--instance`, `--ref` or `--no-push`.
- `--branch TEXT`: Push HEAD to this branch on Canvas Platform instead of `main` and deploy that commit. Canvas Platform deploys a commit that isn't on `main` only to your organization's [test instances](/guides/designating-test-instances/). Refuses `main` and the plugin's default branch. Works with `--push-only` and `--snapshot`, and takes no `--ref` or `--no-push`.
- `--snapshot`: Push the committed contents of a plugin inside a larger repository, such as a monorepo, as one new commit on `main`, or on the `--branch` branch, leaving that repository's remotes and config alone. See [Deploying from a larger repository](#deploying-from-a-larger-repository). Takes no `--ref` or `--no-push`.
- `-y, --yes`: Commit uncommitted changes without prompting, with the default message. Does not approve consent requests.
- `--no-validate`: Push without first loading the plugin's handlers in the sandbox. A plugin the sandbox refuses still reaches the instance, where it fails to load.
- `--help`: Show this message and exit.

**Example**:

```console
$ canvas deploy paperwork-eviscerator/acme__paperwork_eviscerator --instance acme-staging
```

**Notes**:

**What `deploy` does**

1. Checks the manifest `name` is a valid plugin name, or a name one of your organizations publishes on Canvas Platform, and that the package folder has the same name.
2. Runs the same checks as [`canvas validate`](#canvas-validate): manifest validation, the static lint, and sandbox-load validation. If any check fails, `deploy` exits with code 1 before it registers, commits, pushes, or deploys anything. `--no-validate` skips these checks.
3. Refuses the package if git ignores any of its Python files (see **Plugin repository layout** below). Then registers the plugin with Canvas Platform under its publisher (see **Choosing the publisher** below).
4. Points the repository's `origin` at Canvas Platform, with `canvas` as git's credential helper for it.
5. Commits uncommitted changes after you confirm. Without a terminal to confirm at, it refuses uncommitted changes unless you pass `--yes`.
6. Pushes HEAD to `main`, or to the branch `--branch` names, deploys that commit to each instance, and waits for each instance's outcome. A commit on a `--branch` branch deploys only to your organization's [test instances](/guides/designating-test-instances/).

The command exits non-zero unless every instance succeeds, so it can gate a CI job.

With `--push-only`, `deploy` stops after the push and prints the command that installs the pushed commit on an instance:

```console
$ canvas deploy paperwork-eviscerator/acme__paperwork_eviscerator --push-only
Pushed acme__paperwork_eviscerator 5d768a166204 to main on Canvas Platform.
To install this commit on an instance: canvas deploy paperwork-eviscerator/acme__paperwork_eviscerator --ref 5d768a1662049c3e1f0b7a2d84e6c5b3f9a01d27
```

**Deploying a branch to a test instance**

To deploy plugin code not yet merged to `main` on a test instance, use `--branch`:

```console
$ canvas deploy paperwork-eviscerator/acme__paperwork_eviscerator --branch try-new-intake --instance acme-staging
```

`deploy` pushes HEAD to that branch on Canvas Platform, creating the branch if it doesn't exist, and deploys the pushed commit. Canvas Platform only allows deploys of a commit that isn't on `main` to your organization's test instances. When any instance you name isn't one of them, the branch push still happens, nothing is deployed, and `deploy` exits non-zero with a message that names your organization's test instances, or says it has none. To choose your test instances, see [Designating Test Instances](/guides/designating-test-instances/).

`deploy` pushes to the branch without force, so it can't replace a commit the branch already holds. After you amend or rebase commits you already pushed, deploy them under a new branch name. With `--snapshot`, each deploy adds a new commit on top of the branch, so you can keep deploying to the same branch after an amend or rebase. The checks in [Deploying from a larger repository](#deploying-from-a-larger-repository) still apply.

**Plugins built in Canvas Studio**

Canvas Studio keeps a plugin's work in progress on its `canvas-studio` branch on Canvas Platform. When a Studio project is opened, and before any deploy from it, Studio brings in new commits on `main` and `canvas-studio` that it has not synced yet, so changes you push from a `canvas clone` checkout become part of the project. In Test & Iterate, its next deploy waits for a Studio user to acknowledge the new commits. In Final Review or Published, the project keeps its stage: Studio updates its Testing Checklist to the new commits and redeploys them to the Studio test instance, asking a Studio user first unless that user's own open or Publish brought the commits in. A gated project that has been promoted does this only in Promoted, while its pull request is open or after it is merged, as described in [Working with a monorepo](/guides/working-with-a-monorepo/#with-canvas-studio-and-gated-release).

- **Gated release:** Studio's changes reach you as a pull request in your organization's repository, and your snapshot deploys on `main` are brought back into the project. See [Working with a monorepo](/guides/working-with-a-monorepo/#with-canvas-studio-and-gated-release).
- **Direct release:** Studio pushes plugin code to `main` when a Studio user publishes. To work on in-progress changes with Studio users, push to `canvas-studio` with `--branch canvas-studio`, which deploys only to your organization's [test instances](/guides/designating-test-instances/). A `canvas clone` checkout starts on `main`, and `deploy` pushes without force, so the push is rejected while `canvas-studio` holds commits that HEAD lacks. Run `git fetch` and `git checkout canvas-studio` first, then commit your changes and deploy.

To try a project's current work on another of your organization's test instances, deploy the branch without fetching or checking it out:

```console
$ canvas deploy paperwork-eviscerator/acme__paperwork_eviscerator --ref canvas-studio --instance acme-staging
```

Canvas Platform looks up `canvas-studio` in the plugin's repository, and nothing is pushed. See [Deploy a branch that's already on Canvas Platform](/guides/designating-test-instances/#deploy-a-branch-thats-already-on-canvas-platform).

**Choosing the publisher**

`canvas deploy` publishes the plugin as:

1. The manifest `publisher`, when it's set.
2. Otherwise, your organization whose prefix the plugin name carries, such as `acme` for `acme__intake`.
3. Otherwise, the only organization you can publish in.
4. Otherwise, the organization you pick at a terminal. A regular push writes `"publisher"` into `CANVAS_MANIFEST.json` and commits it with the push, so later deploys don't ask. With `--ref`, `--no-push` or `--snapshot`, deploy prints the line to add to the manifest instead.

Without a terminal, such as in CI, a deploy stops until the manifest names a publisher when you can publish in several organizations and the name carries none of their prefixes. Add the publisher's slug to `CANVAS_MANIFEST.json` and commit it:

```json
"publisher": "acme"
```

A service account belongs to one organization, so a pipeline that signs in with one publishes as that organization.

**Waiting for the outcome**

For a plugin Canvas Platform manages, `canvas deploy`, `canvas config set`, `canvas config unset` and `canvas uninstall` each create a deployment, wait for it to finish, and print each instance's outcome. They stop waiting after 300 seconds, print a message such as `Deploy of acme__intake is still running after 300s (deployment <id>).`, and exit non-zero. The CLI does not cancel the deployment when it stops waiting.

Canvas Platform sends a plugin only the stored values whose keys the deployed revision's manifest declares in [`variables`](/sdk/canvas_manifest/#variables). When it leaves stored values out, the CLI lists them under that instance's outcome:

```text
  acme__intake on acme-staging: succeeded
    Stored values left out because this revision does not declare them: OLD_FLAG
```

If the plugin still needs one of these values, declare its key in the manifest and deploy again.

**Plugins with dependencies, and bundles**

A plugin whose manifest names [`dependencies`](/sdk/canvas_manifest/#dependencies-and-bundles), including a [bundle](/sdk/canvas_manifest/#bundles), deploys like any other: `deploy` pushes it and creates one deployment that names it. Canvas Platform installs the dependencies in waves, so a plugin goes in after the plugins it depends on. A bundle itself is never sent to an instance; only the plugins it names are. When Canvas Platform reports a target's wave, the outcome shows it:

```text
  acme__intake_form on acme-staging (wave 0): succeeded
  acme__intake_summary on acme-staging (wave 1): succeeded
```

Every dependency must already be on Canvas Platform at a version its [pin](/sdk/canvas_manifest/#version-pins) accepts. Its publisher pushes each release with `canvas deploy <plugin dir> --push-only`, adding `--snapshot` for a plugin inside a larger repository.

#### Deploying released plugins together

`canvas deploy --plugin` deploys versions already on Canvas Platform, with no plugin folder and no push. Name each plugin with `--plugin`; they all go out in one deployment:

```console
$ canvas deploy --plugin canvas-medical/scribe@2.0.0 --plugin acme/intake@3.0.0 --instance acme-staging
```

Use it when plugins have to change at the same time. For example, when two plugins pin the same dependency, moving that dependency to a new major version means deploying a release of each plugin that pins the new major version, in the same deployment. Canvas Platform deploys the newest commit on the plugin's `main` that carries the version a `--plugin` names.

`--plugin` is also how you deploy a plugin another organization publishes. Name its publisher, such as `--plugin canvas-medical/scribe_core@2.0.0`.

When a deployment would leave the plugins on an instance pinning different versions of a dependency, Canvas Platform refuses it and names the plugins. If each plugin in the way has a release that fits, the refusal ends with the `canvas deploy --plugin ...` command that deploys them together, and `deploy` prints it as an error. For a deploy of one plugin at a terminal, `deploy` then asks `Deploy them together? [y/N]`. Answer `y` to send the same deployment again, with the plugin at the commit or version you named it at and the plugins in the way added at those releases. Under `--yes`, without a terminal, for a deploy that names several `--plugin`, or if you answer `n`, nothing is deployed; run the printed command to deploy them together.

#### Deploying several plugins at one ref

`canvas deploy --plugin` with `--ref` deploys several plugins at a branch or tag they share, such as `main`, in one deployment. Each plugin has its own repository on Canvas Platform, and a snapshot is a new commit there, so a commit SHA, including your monorepo's, names at most one plugin's commit. Use it when CI pushes many plugins, such as the plugins in a monorepo, and you want them in one deployment. Push each plugin with `--push-only`, then deploy them together:

```console
$ canvas deploy plugins/acme__intake --snapshot --push-only
$ canvas deploy plugins/acme__billing --snapshot --push-only
$ canvas deploy --plugin acme__intake --plugin acme__billing --ref main --instance acme-staging
```

With `--ref`, name each plugin as `[<publisher>/]<name>`, such as `canvas-medical/scribe_core`, with no version. Canvas Platform deploys each plugin's commit at that ref. A `--plugin` that names a version is refused before anything is sent; leave out `--ref` to deploy released versions instead.

Canvas Platform checks every plugin before it deploys any of them. When it can't deploy one, it refuses the whole deployment and nothing is deployed. A plugin with no branch or tag of that name is one example. Once it accepts the deployment, each plugin deploys on its own. A plugin that fails on an instance cancels the plugins on that instance that depend on it, and the other plugins stay deployed. `deploy` exits non-zero when any plugin fails.

To change variables in the same deployment, store them first with [`canvas config set --no-deploy`](#canvas-config-set). For each plugin already installed on the instance, the deploy carries the stored values forward for the keys its revision declares.

**Plugin repository layout**

Canvas Platform hosts one git repository per plugin, rooted at the directory that contains the package:

```text
paperwork-eviscerator/          # repository root
├── acme__paperwork_eviscerator/
│   ├── CANVAS_MANIFEST.json
│   ├── OVERVIEW.md             # the plugin's overview in the catalog
│   └── handlers/
├── pyproject.toml
└── tests/
```

`canvas init` creates this layout. If the package is not in a git repository yet, `deploy` offers to create one at its parent directory. A package nested deeper inside a larger repository is refused unless you pass `--snapshot`; see the next section.

Because `deploy` pushes a git commit, `.gitignore` decides what reaches Canvas Platform. Keep virtual environments, `node_modules` and local secrets out of the repository with it.

Validation reads the package on disk, so a Python file that git ignores passes validation but never reaches the instance. `deploy` refuses a package that holds one, with or without `--snapshot`, and names the files. Stop ignoring them in `.gitignore`, or move them out of the package, then deploy again. Python files under a folder whose name starts with a dot, such as `.venv`, or under `node_modules` are skipped, since validation skips them too.

#### Deploying from a larger repository

A plugin that lives inside a larger repository, such as a monorepo holding many plugins and other code, deploys with `--snapshot`. Pass the path to the package folder from anywhere in that repository:

```console
$ canvas deploy plugins/acme__intake --snapshot --instance acme-staging
```

With `--snapshot`, `deploy`:

1. Refuses uncommitted changes in the package rather than committing them, even with `--yes`. It also refuses a package holding a git submodule, a symbolic link, or a file stored through a git filter such as Git LFS or git-crypt, which would not reach an instance as their content.
   - It refuses a package holding a Python file that git ignores, as described in **Plugin repository layout** above, since that file is not committed. A file committed with `git add -f` is tracked, so it passes.
   - Other ignored files, such as JavaScript, CSS or templates, are left out of the snapshot without a warning. To ship files a build step writes, see [Ship generated files and shared code](/guides/working-with-a-monorepo/#ship-generated-files-and-shared-code).
2. Builds one new commit on top of Canvas Platform's `main` whose package folder is the package as committed at HEAD. Files on `main` beside the package folder are kept. If the package is unchanged, nothing is pushed and the commit already on `main` is deployed.
3. Pushes that commit from a temporary repository, so the larger repository's `origin`, git config and index are never changed. It then deploys the commit, or stops there with `--push-only`.

The commit is authored as the person or service account the CLI is signed in as, and its message names its source:

```text
Snapshot of plugins/acme__intake at 3f9a1c2e7b40

Monorepo-Commit: 3f9a1c2e7b40d8e1a6c5f4b3a2918e7d6c5b4a39
Monorepo-Path: plugins/acme__intake
```

`deploy` starts from the newest commit on `main`'s first-parent history that carries a `Monorepo-Commit` trailer or a `snapshot-baseline/` tag, as Canvas Studio tags the commit it starts `main` from. Lightweight and annotated tags both count. A tagged commit without a `Monorepo-Commit` trailer names no source commit, so `deploy` skips the rollback check described below. To mark a commit on `main` as the starting point yourself, tag it in a [`canvas clone`](#canvas-clone) checkout and push the tag:

```console
$ git tag snapshot-baseline/<sha> <sha>
$ git push origin snapshot-baseline/<sha>
```

`deploy --snapshot` stops instead of pushing in two cases:

- **HEAD lacks changes `main` was last deployed with.** When the checkout has the commit that `main` was last snapshotted from, `deploy` compares it with HEAD from their common ancestor. A package file that commit changed and HEAD did not would go back to its older content, so `deploy` lists those files and stops. Update the checkout and run it again. A branch that was deployed and then squash- or rebase-merged passes, because HEAD carries its changes under another commit. A shallow checkout usually lacks the deployed commit, so `deploy` says on standard error that it could not check, and continues.
- **`main` has changes the snapshot would replace.** When package files on `main` changed since the last snapshot, for example through an edit to the plugin's catalog listing in Canvas Platform, and the snapshot holds different versions of them, `deploy` lists the files. At a terminal it asks whether to replace them; without one it exits non-zero. To keep the changes, copy Canvas Platform's versions into the package (`canvas clone` checks them out), commit them, and run it again. When `main` has no snapshot and no `snapshot-baseline/` tag yet, every package file already on `main` counts as such a change.

With `--branch`, the snapshot commit goes to that branch. If the branch exists on Canvas Platform, the commit builds on the branch's tip, and both checks compare against the branch: a snapshot from a checkout that lacks what the branch was last deployed from stops, while edits made on `main` after the branch was pushed don't. A new branch builds on the plugin's default branch on Canvas Platform and is checked against it. If the package matches the default branch, the new branch points at the default branch's commit. When the second check stops on a branch, `canvas clone` the plugin and `git checkout` that branch to get Canvas Platform's versions of the files.

`deploy` also warns when HEAD is on no remote branch, since that code has not been pushed to the larger repository for review. The manifest `name` decides which Canvas Platform repository a snapshot goes to, so deploys from any checkout or pipeline land on the same `main`. [Working with a monorepo](/guides/working-with-a-monorepo/) walks through the setup.

**Consent for cross-plugin data access**

A plugin that reads another plugin's [custom data](/sdk/custom-data-sharing-data/) needs consent before it deploys. At a terminal, `deploy` shows each consent request and asks you to answer it. Under `--yes`, or without a terminal, it lists the requests with the deployment id and exits non-zero without answering them.

**Validation before push**

`deploy` validates the package whenever it pushes local code: by default, and with `--push-only`, `--branch` or `--snapshot`. With `--ref` or `--no-push`, it deploys a commit that is already on Canvas Platform, so it doesn't validate the local package.

When a handler has new CQM meta properties, manifest validation writes them into `CANVAS_MANIFEST.json`, as it does under `canvas install`. By default `deploy` commits that change with the rest. With `--snapshot`, the rewritten manifest is an uncommitted change, so commit it and run `deploy` again.

### `canvas clone`

Clone a plugin's repository from Canvas Platform with `origin` and the credential helper set, ready for `canvas deploy`.

**Usage**:

```console
$ canvas clone [OPTIONS] NAME [DIRECTORY]
```

**Arguments**:

- `NAME`: Plugin name, e.g. `acme__intake` [required]
- `DIRECTORY`: Where to clone it, a directory named after the plugin by default

**Options**:

- `--publisher TEXT`: Slug of the organization that publishes the plugin, when two publishers have plugins with the same name
- `--help`: Show this message and exit.

### `canvas install`

{% include alert.html type="warning" content="<b>Deprecated:</b> <code>canvas install</code> uploads a plugin straight onto an instance using <code>credentials.ini</code>. Support ends on <b>December 14, 2026</b>. Use <a href='#canvas-deploy'><code>canvas deploy</code></a>, and see <a href='/guides/upgrading-to-canvas-platform/'>Upgrading to Canvas Platform</a>." %}

Install a plugin into a Canvas instance. A [bundle](/sdk/canvas_manifest/#bundles) can't be installed this way; deploy it with [`canvas deploy`](#canvas-deploy).

**Usage**:

```console
$ canvas install [OPTIONS] PLUGIN_NAME
```

**Arguments**:

- `PLUGIN_NAME`: Path to plugin to install [required]

**Options**:

- `--variable TEXT`: Non-sensitive variables to set, e.g. Key=value
- `--secret TEXT`: Sensitive variables to set (treated as sensitive=true), e.g. Key=value
- `--enable / --disable`: Install the plugin in an enabled or disabled state. Defaults to `--enable`.
- `--host TEXT`: Canvas instance to connect to
- `--help`: Show this message and exit.

**Notes**:

**Where to run it**

<!-- source: discussion #1159 -->
- Run it from one directory **above** the plugin folder, the one that holds `CANVAS_MANIFEST.json`, and pass the folder name. If the manifest is at `extensions/encounter_list/CANVAS_MANIFEST.json`, run this from `extensions`:

  ```console
  $ canvas install encounter_list --host your-host
  ```
- Or run `canvas install .` from inside the plugin folder.
- The command is `canvas install`. There is no `canvas plugin install`.

**Plugin folder layout**

<!-- source: discussion #1527 -->
- Keep the manifest, the package's `__init__.py`, and the folders it references (such as `routes/` and `protocols/`) in the same directory. Class paths in the manifest, such as `my_plugin.routes.charting`, resolve from there.
- An extra level of nesting, with the manifest outside the inner package folder, makes those paths resolve one level too deep. The plugin loads, but its SimpleAPI endpoints return an empty 404, often with nothing in `canvas logs`. If that happens, check the folder structure and that every import in the referenced modules resolves.

**Validation before upload**

`canvas install` runs the same checks as [`canvas validate`](#canvas-validate) before it uploads anything:
- Manifest validation (schema, tags, handler resolution)
- [Static lint](#static-lint) (scans your source for sandbox-forbidden constructs and Custom Data mistakes, and every packaged file for credentials)
- Sandbox-load validation (imports every handler in the sandbox)

If the static lint reports an error, or a handler fails to load (for example, because of a disallowed import like `subprocess`), the install stops before the plugin is built or uploaded. Run `canvas validate` first for detailed per-handler results.

**What gets packaged**

The CLI packages every file in the plugin folder except:
- `__pycache__` directories
- `*.pyc` and `*.pyo` files
- `node_modules` directories
- Hidden files and directories (for example, `.git` and `.env`)
- Symlinks

To exclude more files, add a `.canvasignore` file:
- Put it in the directory you run `canvas install` from. The CLI reads it from the current working directory, not from the plugin folder.
- It uses [.gitignore](https://git-scm.com/docs/gitignore) syntax, and its patterns match paths relative to the plugin folder.

```md
# Exclude test files
test_*.py
```

The CLI prints a warning, but still installs, when a single file is over 1 MB, the package holds more than 100 files, or its total size is over 1 MB.

**Troubleshooting**

<!-- source: discussion #795 -->
- **The install fails with an HTTP 500:** the package usually has too many files, most often because a Python virtual environment was created inside the plugin folder. Rename the folder so it starts with a dot (for example, `.canvas-env`), since hidden folders aren't packaged, or list it in `.canvasignore`.

### `canvas uninstall`

Uninstall a plugin. A plugin Canvas Platform manages is removed by an uninstall deployment from each `--instance`, which is required. Any other plugin is removed from the instance directly once you're signed out (see [Which plugins go through Canvas Platform](#which-plugins-go-through-canvas-platform)), using `credentials.ini` (deprecated; see [Instance API credentials](#instance-api-credentials-credentialsini-deprecated)).

{% include alert.html type="warning" content="Uninstalling a plugin deletes its secrets and the <a href='/sdk/effect-banner-alerts/'>banner alerts</a> it added to patient charts and <a href='/sdk/effect-claims/#add-banner'>claims</a>. Disabling a plugin hides those banner alerts until it's enabled again." %}

The plugin's [custom data](/sdk/custom-data-namespace-lifecycle/) stays on the instance after an uninstall: its namespace, with every `CustomModel` table and `AttributeHub` in it, is kept, because another plugin may share the namespace. A plugin deployed with `canvas deploy` regains access to that data on its next deploy. A plugin installed with `canvas install` loses its namespace keys along with its other secrets, so save them before uninstalling; see [Uninstalling and Reinstalling a Plugin](/sdk/custom-data-namespace-lifecycle/#uninstalling-and-reinstalling-a-plugin). To delete the data itself, drop the namespace with [`canvas namespace drop`](/sdk/custom-data-namespace-lifecycle/#dropping-a-namespace).

**Usage**:

```console
$ canvas uninstall [OPTIONS] NAME
```

**Arguments**:

- `NAME`: Plugin name to uninstall [required]

**Options**:

- `--instance TEXT`: Instance slug to uninstall from, repeatable
- `--host TEXT`: Canvas instance to connect to, for a plugin Canvas Platform does not manage
- `--force`: Uninstall an enabled plugin from an instance directly
- `--help`: Show this message and exit.

### `canvas enable`

Enable a plugin. For a plugin Canvas Platform manages, an enable deployment switches it on at each `--instance`. Without `--instance`, the CLI targets the only instance the plugin is installed on that you can deploy to. For any other plugin, once you're signed out (see [Which plugins go through Canvas Platform](#which-plugins-go-through-canvas-platform)), the CLI enables it on the instance directly with `credentials.ini` (deprecated; see [Instance API credentials](#instance-api-credentials-credentialsini-deprecated)).

**Usage**:

```console
$ canvas enable [OPTIONS] PLUGIN_NAME
```

**Example**:

```console
$ canvas enable acme__my_plugin --instance acme-staging
```

**Arguments**:

- `PLUGIN_NAME`: Plugin name to enable [required]

**Options**:

- `--instance TEXT`: Instance slug to enable the plugin on, repeatable
- `--host TEXT`: Canvas instance to connect to, for a plugin Canvas Platform does not manage
- `--help`: Show this message and exit.

### `canvas disable`

Disable a plugin. For a plugin Canvas Platform manages, a disable deployment switches it off at each `--instance`. Without `--instance`, the CLI targets the only instance the plugin is installed on that you can deploy to. For any other plugin, once you're signed out (see [Which plugins go through Canvas Platform](#which-plugins-go-through-canvas-platform)), the CLI disables it on the instance directly with `credentials.ini` (deprecated; see [Instance API credentials](#instance-api-credentials-credentialsini-deprecated)).

**Usage**:

```console
$ canvas disable [OPTIONS] PLUGIN_NAME
```

**Example**:

```console
$ canvas disable acme__my_plugin --instance acme-staging
```

**Arguments**:

- `PLUGIN_NAME`: Plugin name to disable [required]

**Options**:

- `--instance TEXT`: Instance slug to disable the plugin on, repeatable
- `--host TEXT`: Canvas instance to connect to, for a plugin Canvas Platform does not manage
- `--help`: Show this message and exit.

### `canvas list`

List all plugins on a Canvas instance, with each plugin's version and whether it's enabled.

For an instance Canvas Platform manages (see [Which instances go through Canvas Platform](#which-instances-go-through-canvas-platform)), the list is Canvas Platform's most recent inventory of the instance, and the CLI prints the time Canvas Platform collected it to standard error. The inventory can be hours older than the instance's current state. Until Canvas Platform has collected an inventory of the instance, `canvas list` reports that it has none and exits with status 1. To read the list from the instance itself, sign out with `canvas logout`, or unset `CANVAS_PLATFORM_TOKEN`, and use `credentials.ini` (deprecated; see [Instance API credentials](#instance-api-credentials-credentialsini-deprecated)).

**Usage**:

```console
$ canvas list [OPTIONS]
```

**Options**:

- `--host TEXT`: Canvas instance to connect to
- `--help`: Show this message and exit.

### `canvas validate`

Validate a plugin's manifest and that all handlers load in the sandbox.

**Usage**:

```console
$ canvas validate [OPTIONS] PLUGIN_NAME
```

**Arguments**:

- `PLUGIN_NAME`: Path to plugin to validate [required]

**Options**:

- `--help`: Show this message and exit.

This command runs full pre-flight validation combining:

1. **Manifest validation** — Schema checks, tag validation, handler resolution, and unreferenced handler warnings (everything `validate-manifest` does).
2. **Static lint** — Scans the plugin's source before any code runs for sandbox-forbidden constructs, Custom Data mistakes, and code that runs but makes the plugin less secure, less reliable, or slower. It also scans every packaged file for credentials.
3. **Sandbox-load validation** — Imports every handler the way the plugin runner will, catching violations that would otherwise surface only at runtime on the instance.

#### Static lint

Before it loads any handlers, `canvas validate` scans every `.py` file in the plugin, skipping directories like `tests`, `build`, and `dist` *within* the plugin, for patterns that compile cleanly but fail, or silently misbehave, once your code runs on the instance. The credential rules read every packaged file instead (see **Credentials** below). Each finding is reported with a rule code in brackets. Warnings are printed but do not block validation; any error fails the command and exits with code 1.

```console
$ canvas validate my_plugin
  ⚠ my_plugin/handlers/protocol.py:42  [custom-model-id-vs-dbid]  Widget.objects.filter(id=…) — CustomModels use `dbid` as their primary key (only core SDK models have `id`). Use `dbid=…` instead.

These issues must be fixed before the plugin can be installed:
  ✗ my_plugin/handlers/protocol.py:18  [type-blocked]  `type()` takes one argument in the sandbox. Declare classes with `class … :` rather than `type(name, bases, dict)`.
```

**Sandbox constructs (errors).** These compile under RestrictedPython but are rejected when a handler runs on the instance, so a plain sandbox load can miss them. See [Sandboxing and Allowed Imports](/sdk/sandboxing-and-allowed-imports/#forbidden-constructs) for the full list and the allowed alternatives.

| Rule code | Flags |
| --- | --- |
| `type-blocked` | A `type()` call with anything other than a single argument, such as `type(name, bases, dict)`. The sandbox's `type` takes one argument, so declare classes with `class …:` instead. `type(x)` is not flagged. |
| `augmented-subscript` | Augmented assignment on a subscript, e.g. `d[k] += v` — rewrite as `d[k] = d[k] + v` |
| `augmented-attribute` | Augmented assignment on an attribute, e.g. `obj.attr += v` — rewrite as `obj.attr = obj.attr + v` |

`@dataclass(frozen=True)` and `@dataclass(slots=True)` load and run fine in the sandbox and are intentionally not flagged.

**Custom Data (errors).** Both leave tables silently uncreated, so queries fail at runtime. See [Custom Models](/sdk/custom-data-custom-models/) and the [Quick Start](/sdk/custom-data-quick-start/) for setup.

| Rule code | Flags |
| --- | --- |
| `custom-model-wrong-dir` | A `CustomModel` subclass defined outside `<plugin>/models/` — Canvas only loads models from that directory |
| `missing-custom-data-block` | CustomModels are present but the manifest has no `custom_data` block (an empty block counts as missing — it must be non-empty) |

**Custom Data (warnings).** These don't block validation but usually indicate a bug:

| Rule code | Flags |
| --- | --- |
| `custom-model-id-vs-dbid` | `.filter(id=…)` / `.get(id=…)` on a local CustomModel — CustomModels key on `dbid`, not `id`. Use `dbid=…` |
| `lazy-fk-string-ref` | A `ForeignKey`/`OneToOneField`/`ManyToManyField` with a string reference to a CustomModel defined in this plugin — import the class and pass it directly |

**Request handling (warnings).** This code runs without errors, so a sandbox load doesn't catch it, but it makes the plugin less secure or less reliable:

| Rule code | Flags |
| --- | --- |
| `secret-compared-with-eq` | `==` or `!=` between a plugin secret (`self.secrets[...]`, `self.secrets.get(...)`, or a local variable assigned from one) and a value from the request (a `credentials` field, a header, a query parameter, or a path parameter). Compare secrets in constant time instead: use [`APIKeyAuthMixin`](/sdk/handlers-simple-api-http/#authentication-mixins), or `hmac.compare_digest(a.encode(), b.encode())`. A secret compared with a constant isn't flagged. |
| `requests-no-timeout` | A `requests.get`, `post`, `put`, `patch`, `delete`, `head`, `options`, or `request` call with no `timeout=` argument and no `**kwargs`. Without a timeout, `requests` waits for a slow server indefinitely, and the handler waits with it. Pass `timeout=`, or use [`Http`](/sdk/utils/#making-requests-with-http), which always sets one. |

**Queries (warnings).** A query inside a loop returns correct results, but each item of the loop costs a database round trip, so the handler slows as the data grows:

| Rule code | Flags |
| --- | --- |
| `query-in-loop` | A database query inside a `for` loop or comprehension whose items come from a queryset (a `.objects` chain, or a local variable assigned from one) or from an HTTP response's `.json()`. It flags a `<Model>.objects` read and, in a loop over a queryset, a read through a relation of the loop variable, such as `patient.conditions.filter(...)`. Writes such as `create()`, `update()`, and `delete()` aren't flagged, and neither are `all()`, `count()`, and `exists()` on a relation the loop's queryset names in `prefetch_related(...)`. A `Prefetch(...)` with `to_attr=` stores its rows on that attribute, so reads through the relation itself are still flagged. Fetch the rows before the loop, with `prefetch_related(...)` or one `filter(<field>__in=[...])` read into a dict, and look them up inside it. On a relation that's already prefetched, other reads such as `first()` or `filter()` still run a query per item: read `.all()` and pick from it in Python instead. |

The rule checks one function at a time. It doesn't follow a query into a helper function that the loop calls, and it doesn't check a loop over a function parameter.

**Credentials (errors and warnings).** These rules read every text file in the plugin package, not just `.py` files: the files listed under [What gets packaged](#canvas-install), including files under `tests/`. `canvas validate` and `canvas install` read these files. `canvas deploy` reads the files it pushes instead: tracked files and new files git does not ignore, hidden ones included, in the package with `--snapshot` or in the whole repository otherwise. Keep each credential in a [plugin variable](/sdk/secrets/) marked `sensitive` and read it with `self.secrets[...]`. When a finding reports a real credential, move it to a variable and rotate it. An API key finding shows the key's first four characters and its length, so you can tell which key it is. The other credential findings show no part of the value.

| Rule code | Flags |
| --- | --- |
| `hardcoded-credential` (error) | An API key or token: an Anthropic key (`sk-ant-api`, `sk-ant-admin`), a Slack bot or user token (`xoxb-`, `xoxp-`), a Stripe live secret or restricted key (`sk_live_`, `rk_live_`), a GitHub token (`ghp_`, `gho_`, `ghu_`, `ghs_`, `ghr_`, `github_pat_`), or an OpenAI project key (`sk-proj-`). In a Markdown or reStructuredText file (`.md`, `.rst`), where examples live, it's a warning instead. |
| `hardcoded-credential` (error) | A service-account private key: a JSON `private_key` field holding a key body, the shape of a downloaded Google service-account file. Store the service-account JSON in a sensitive plugin variable and sign with [`jwt`](/sdk/sandboxing-and-allowed-imports/): `jwt.encode(claims, key, algorithm="RS256")`. In a `.md` or `.rst` file it's a warning instead. |
| `hardcoded-credential` (warning) | Any other private key header, such as `-----BEGIN PRIVATE KEY-----` or `-----BEGIN RSA PRIVATE KEY-----`, in any packaged file. A mutual-TLS client key stays a warning because plugins can load one only from a file today. |
| `possible-credential` (warning) | A quoted value of 20 or more characters assigned with `=` or `:` to a name containing `api_key`, `apikey`, `secret`, `token`, `password`, `passwd`, or `private_key`, when the value mixes lowercase letters, uppercase letters, and digits or is a run of 32 or more lowercase hex characters. URLs aren't flagged, and neither are `.md` and `.rst` files or files under a `test` or `tests` folder. |

#### Sandbox-load validation

After the static lint passes, sandbox-load validation executes each handler module in the plugin sandbox to catch:

- **Disallowed imports** — Modules like `subprocess`, `socket`, or `os` that are blocked by the sandbox.
- **RestrictedPython compile-time errors** — Syntax or constructs that RestrictedPython cannot compile.
- **Import errors** — Missing dependencies or broken imports.
- **Refused code in helper modules** — Functions in the modules your handlers import that contain code the sandbox refuses. Every handler fails with a `PluginInstallationError` listing each construct by module and line. See [Helper modules](/sdk/sandboxing-and-allowed-imports/#helper-modules).

For each handler, the output shows whether it loaded successfully:

```console
$ canvas validate my_plugin
Loading 2 handler(s) in the sandbox:
  ✓ my_plugin.handlers.events:MyHandler
  ✗ my_plugin.handlers.api:APIHandler
    ImportError: 'subprocess' is not an allowed import
1 of 2 handler(s) failed to load in the sandbox.
```

The command exits with code 1 if any handler fails validation.

When a handler fails because a module is missing, and the [`runner` extra](#installing-the-plugin-runners-packages) isn't installed, the output ends by naming the module. Install the extra with `pip install 'canvas[runner]'` and validate again, or deploy without these checks with `canvas deploy --no-validate`.

If your handlers read attributes that don't exist while they load, the output ends with a warning that lists them. In the sandbox those reads return `None` for now, and a future release will raise `AttributeError` instead (see [Attributes that don't exist](/sdk/sandboxing-and-allowed-imports/#attributes-that-dont-exist)). The warning doesn't fail validation:

```console
$ canvas validate my_plugin
Loading 1 handler(s) in the sandbox:
  ✓ my_plugin.handlers.events:MyHandler

Warning: these names do not exist. Each reads as None today and will raise an AttributeError in a future release:
  - Settings.retry_limit
```

#### Limitations

A passing `canvas validate` confirms that handlers import cleanly under the sandbox — it does not guarantee the plugin is fully sandbox-clean. RestrictedPython checks attribute and item access inside `compute()` at request time, not at import time, so violations during handler execution won't be caught by this command.

{% include alert.html type="info" content="<code>canvas deploy</code> runs these checks before it pushes, and <code>canvas install</code> before it uploads, so violations are caught on your machine before they reach an instance." %}

### `canvas validate-manifest`

Validate the Canvas Manifest json file.

**Usage**:

```console
$ canvas validate-manifest [OPTIONS] PLUGIN_NAME
```

**Arguments**:

- `PLUGIN_NAME`: Path to plugin to validate [required]

**Options**:

- `--help`: Show this message and exit.

**Validations performed**:

1. **Schema validation** — Checks that `CANVAS_MANIFEST.json` contains all required fields and valid values.
2. **Handler resolution** — Verifies that every handler class declared in the manifest (`protocols`, `applications`, and `handlers`) resolves to a file the plugin runner can find at runtime.

#### Handler resolution and directory layout

The plugin runner loads handlers by mapping dotted module paths to files relative to the plugin's install directory. For a plugin named `my_plugin` with a handler class `my_plugin.handlers.events:MyHandler`, the runner expects `handlers/events.py` inside the plugin directory — the directory containing `CANVAS_MANIFEST.json`.

A common mistake is placing `CANVAS_MANIFEST.json` in a parent directory above the plugin package. This passes schema validation and works locally, but fails at runtime with `ModuleNotFoundError` — the handler files are nested one level too deep.

**Correct layout:**

```text
my_plugin/
├── CANVAS_MANIFEST.json   # ← manifest inside the package
├── handlers/
│   └── events.py
└── ...
```

**Incorrect layout:**

```text
project/
├── CANVAS_MANIFEST.json   # ← manifest above the package (wrong!)
└── my_plugin/
    └── handlers/
        └── events.py
```

If `validate-manifest` detects handlers that won't resolve, it reports which classes are affected and the file paths the runner expects:

```console
Error: these handler classes won't be found by the plugin runner with the current directory layout:
  - my_plugin.handlers.events:MyHandler
    runner expects: my_plugin/handlers/events.py

CANVAS_MANIFEST.json must live inside the plugin's package directory (the directory whose name matches the manifest "name"), alongside the handler packages — not in a parent directory above them.
```

{% include alert.html type="info" content="<code>canvas validate</code> runs the full pre-flight check: manifest validation, the static lint, and sandbox-load validation, with detailed per-handler output." %}

### `canvas logs`

Subscribes to a log stream and prints to your console. Optionally fetches historical logs first.

`canvas logs` chooses its credential per instance:

- **An instance Canvas Platform manages**, when you're signed in with `canvas login` or a [service account token](#service-accounts-for-cicd): the CLI reads the logs with a 15-minute log token from Canvas Platform. It gets a new token before the current one expires and before each live-follow reconnect, so a long history read or a live follow keeps running.
- **Any other Canvas instance, while you're signed in**: `canvas logs` refuses it with the way to sign out (`canvas logout`, or unsetting `CANVAS_PLATFORM_TOKEN`).
- **Any instance when you're not signed in, or `localhost`**: the CLI uses the instance's `credentials.ini` client (deprecated; see [Instance API credentials](#instance-api-credentials-credentialsini-deprecated)). For a Canvas instance, it also prints a deprecation notice.

When Canvas Platform can't issue a log token for a managed instance, for example because the instance runs an older Canvas release, `canvas logs` prints the reason and exits, as described in [Which instances go through Canvas Platform](#which-instances-go-through-canvas-platform).

When the log stream doesn't start, `canvas logs` exits with status 1, whichever credential it used, so a script can tell a failed stream from one that ran. When Console, the Canvas log stream service, refuses the stream, the error quotes its answer, for example `Console refused the log stream for <instance>. Console answered: No instance named '<instance>' was found.` When the connection fails before the stream starts, the error gives the connection failure and asks you to run the command again. Stopping a live follow with Ctrl+C exits with status 0.

#### Reconnecting a live follow

A live follow keeps printing until you press Ctrl+C. When its connection drops after the stream has started, `canvas logs` reconnects on its own, so a script or terminal that follows an instance's log doesn't need its own restart logic.

- **Detecting a dead connection:** the CLI pings the log stream every 30 seconds, so a connection that stops answering ends within about 40 seconds and then reconnects.
- **Waiting between attempts:** before each reconnect, `canvas logs` prints `[notice] Reconnecting to the log stream in <seconds>s.` to stderr. The wait starts near 1 second and doubles after each attempt, up to 60 seconds. After a stream that stayed open for at least 60 seconds, the wait starts over near 1 second.
- **Retrying failures:** when a reconnect fails because Console is restarting or unreachable, or Canvas Platform can't be reached or answers with a server error (5xx) when the CLI asks it for a new log token, `canvas logs` keeps retrying. When Console refuses the token on a reconnect, `canvas logs` quotes Console's answer and exits with status 1.
- **Using `credentials.ini`:** the CLI reconnects with the same `credentials.ini` token. When Console ends the stream because that token is no longer active, `canvas logs` stops following and exits.

The live stream can't replay the lines Console sent while the CLI was disconnected, so `canvas logs` fetches them from history. About 10 seconds after the stream resumes, it prints a notice to stderr, then prints the missed lines to stdout, oldest first and formatted like history output, with the live follow's `--plugin` filters applied:

```console
[notice] Printing the 3 lines sent while the log stream was down, 2026-11-24T03:12:03+00:00 to 2026-11-24T03:12:46+00:00.
```

The window starts 5 seconds before the dropped stream last heard from Console and ends 5 seconds after the stream resumed. The margins cover the moment the new stream takes to start delivering lines and any clock difference between your machine and the instance, so the block can repeat a few lines the live follow already printed. Live lines that arrive meanwhile print after the block, not inside it.

When the history fetch fails, `canvas logs` keeps following and prints a notice with a `canvas logs --no-follow` command that prints the missed lines:

```console
[notice] The log stream dropped after 2026-11-24T03:12:03+00:00 and resumed at 2026-11-24T03:12:41+00:00. To print the lines sent in between, run: canvas logs --host my-instance --start 2026-11-24T03:12:03+00:00 --end 2026-11-24T03:12:46+00:00 --no-follow --all
```

Every notice the reconnect prints starts with `[notice]`, so a script that reads `canvas logs` output can skip those lines.

**Usage**:

```console
$ canvas logs [OPTIONS]
```

**Options**:

- `--host TEXT`:           Canvas instance to connect to
- `--help`:                Show this message and exit.
-  `--since TEXT`:         Lookback window (e.g. '24h', '2h30m'). Mutually exclusive with --start/--end.
-  `--start TEXT`:         Start time (ISO/RFC3339) or 'now'.
-  `--end TEXT`:           End time (ISO/RFC3339) or 'now'. Defaults to now if start is provided.
-  `--no-follow`:          Historical only; do not stream live logs.
-  `--level TEXT`:         Repeatable. --level ERROR --level WARN
-  `--source TEXT`:        Filter by source/service.
-  `--plugin TEXT`:        Repeatable. --plugin foo --plugin bar. Filters history and the live stream.
-  `--handler TEXT`:       Repeatable. Qualified handler name (e.g. my_plugin.handlers.Foo).
-  `--page-size INTEGER`:  Fetch size per page (historical).  \[default: 200]
-  `--limit INTEGER`:      Max historical logs to print.
-  `--all`:                Fetch all pages until exhausted (historical).
-  `--interactive`:        After each page, prompt to load more.
-  `--cursor TEXT`:        Resume token from a previous run.
-  `--help`:               Show this message and exit.


### `canvas config list`

List a plugin's variables and whether each one is set. Each variable is rendered as `[set]` or `[not set]`, with a `(sensitive)` annotation for sensitive variables. Values themselves are never displayed — to read a non-sensitive value, use the Django Admin UI (gated by managing-user permissions).

For a plugin Canvas Platform manages, the CLI reads the variables from Canvas Platform for each `--instance`. Without `--instance`, it uses the only instance the plugin is installed on; when the plugin is installed on more than one instance, name one with `--instance`. For any other plugin, once you're signed out (see [Which plugins go through Canvas Platform](#which-plugins-go-through-canvas-platform)), the CLI reads the variables from the instance directly with `credentials.ini` (deprecated; see [Instance API credentials](#instance-api-credentials-credentialsini-deprecated)).

**Usage**:

```console
$ canvas config list [OPTIONS] PLUGIN_NAME
```

**Example output**:

```console
$ canvas config list acme__my_plugin --instance acme-staging
  API_TOKEN = [set]  (sensitive)
  WEBHOOK_URL = [set]
  DEBUG_MODE = [not set]
```

When you pass more than one `--instance`, the CLI prints each instance's slug above its variables.

**Arguments**:

 - `PLUGIN_NAME`:  Plugin name to list variables for

**Options**:

- `--instance TEXT`: Instance slug to read the variables from, repeatable
- `--host TEXT`: Canvas instance to connect to, for a plugin Canvas Platform does not manage
- `--help`: Show this message and exit.


### `canvas config set`

Set (or update) one or more plugin variables. Pass one or more `KEY=value` pairs as positional arguments.

For a plugin Canvas Platform manages, the values are stored in Canvas Platform and a configure deployment brings them to the running plugin on each `--instance`. Without `--instance`, the only instance the plugin is installed on that you can configure is targeted. Values are kept per instance, and a later `canvas deploy` carries them forward for the keys that revision declares; see [Waiting for the outcome](#canvas-deploy).

With `--no-deploy`, the values are stored in Canvas Platform and no configure deployment starts, so they reach the running plugin on its next deploy. Use it to change variables for several plugins and bring the changes out in one deployment, as in [Deploying several plugins at one ref](#deploying-several-plugins-at-one-ref). `--no-deploy` works only for a plugin Canvas Platform manages.

For a plugin Canvas Platform does not manage, once you're signed out (see [Which plugins go through Canvas Platform](#which-plugins-go-through-canvas-platform)), the values are written to the instance directly with `credentials.ini` (deprecated; see [Instance API credentials](#instance-api-credentials-credentialsini-deprecated)).

**Usage**:

```console
$ canvas config set [OPTIONS] PLUGIN [KEY=VALUE]...
```

**Examples**:

Set a single variable:

```console
$ canvas config set acme__my_plugin API_TOKEN=your_api_token_value --instance acme-staging
```

Set multiple variables in one call:

```console
$ canvas config set acme__my_plugin API_TOKEN=abc123 LOG_LEVEL=info --instance acme-staging
```

Set a variable whose value is a list with one entry per line — for example a redirect allowlist (see the [Redirect effect](/sdk/effect-redirect/)). The value is newline-delimited (not comma-separated), so use your shell's newline quoting to preserve the line breaks. In bash/zsh, ANSI-C quoting (`$'…'`) turns `\n` into a real newline:

```console
$ canvas config set acme__my_plugin $'REDIRECT_ALLOWLIST_INTERNAL=/panel\n/patient' --instance acme-staging
```

**Arguments**:

 - `PLUGIN`:  Plugin name to set variables for
 - `KEY=VALUE...`: Variables to set, keeping each one's declared sensitivity

**Options**:

- `--instance TEXT`: Instance slug to configure, repeatable
- `--secret KEY=VALUE`: Set a sensitive value for a key no revision of the manifest declares, repeatable
- `--variable KEY=VALUE`: Set a non-sensitive value for a key no revision of the manifest declares, repeatable
- `--host TEXT`: Canvas instance to connect to, for a plugin Canvas Platform does not manage
- `--no-deploy`: Store the values in Canvas Platform without starting a configure deployment. They apply on the plugin's next deploy. Only for a plugin Canvas Platform manages
- `--help`: Show this message and exit.

> Each value takes the sensitivity the plugin's `CANVAS_MANIFEST.json` declares for it (`variables: [{name, sensitive}]`), and a name in the legacy `secrets` list is sensitive. A value already stored as sensitive stays sensitive. To make one readable, see [Migrating from the legacy `secrets` array](/sdk/secrets/#migrating-from-the-legacy-secrets-array).

### `canvas config unset`

Clear one or more plugin variables. For a plugin Canvas Platform manages, the values are cleared in Canvas Platform and a configure deployment removes them from the running plugin. For any other plugin, once you're signed out (see [Which plugins go through Canvas Platform](#which-plugins-go-through-canvas-platform)), each value is set to empty on the instance directly with `credentials.ini` (deprecated; see [Instance API credentials](#instance-api-credentials-credentialsini-deprecated)).

**Usage**:

```console
$ canvas config unset [OPTIONS] PLUGIN KEY...
```

**Arguments**:

 - `PLUGIN`: Plugin name to clear variables for
 - `KEY...`: Variable keys to clear, e.g. `API_KEY`

**Options**:

- `--instance TEXT`: Instance slug to configure, repeatable
- `--host TEXT`: Canvas instance to connect to, for a plugin Canvas Platform does not manage
- `--help`: Show this message and exit.
