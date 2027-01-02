# trmnlp

[![CI](https://github.com/usetrmnl/trmnlp/actions/workflows/ci.yaml/badge.svg)](https://github.com/usetrmnl/trmnlp/actions/workflows/ci.yaml)
[![Gem Version](https://img.shields.io/gem/v/trmnl_preview)](https://rubygems.org/gems/trmnl_preview)

A basic self-hosted web server to ease the development and sharing of [TRMNL](https://trmnl.com/) plugins.

[Liquid](https://shopify.github.io/liquid/) templates are rendered leveraging the [TRMNL Design System](https://trmnl.com/framework). They may be generated as HTML (faster, and a good approximation of the final result) or as PNG images (slower, but more accurate).

The server watches the filesystem for changes to the Liquid templates, seamlessly updating the preview without the need to refresh.

![Screenshot](docs/preview.png)

## Quick Start

With [Docker](https://docs.docker.com/get-docker/) installed:

```sh
mkdir -p ~/.local/bin         # install
docker run --rm --entrypoint cat trmnl/trmnlp /app/templates/init/bin/trmnlp > ~/.local/bin/trmnlp
chmod +x ~/.local/bin/trmnlp
trmnlp init my_plugin         # scaffold a project
cd my_plugin
trmnlp serve                  # preview at http://localhost:4567
```

Have Ruby 4.0 or newer? `gem install trmnl_preview` starts faster — see [Installing via RubyGems](#installing-via-rubygems).

### The preview

View all four layouts together or choose a layout and click **Compare HTML and PNG** to see the two renders side by side. Use the device menu to try another screen or palette. **Variables** lets you search plugin data and TRMNL variables. **Custom fields** edits the values in your local `.trmnlp.yml`. **Devices** draws the layouts on every TRMNL device. The preview marks a layout that cuts its text or draws a missing value, and **problems** lists what it found. An address such as `http://localhost:4567/quadrant` opens one layout.

## Project Structure

This is the structure of a plugin project:

```
.
├── .github
│   └── workflows
│       └── trmnl.yml
├── .gitignore
├── .trmnlp.yml
├── bin
│   └── trmnlp
└── src
    ├── full.liquid
    ├── half_horizontal.liquid
    ├── half_vertical.liquid
    ├── quadrant.liquid
    ├── shared.liquid
    └── settings.yml
```

| File | Purpose |
|---|---|
| `.github/workflows/trmnl.yml` | GitHub Actions workflow — lints every PR, deploys to TRMNL on `main` |
| `.gitignore` | Keeps `trmnlp build` output out of version control |
| `.trmnlp.yml` | Local dev-server config — not uploaded to TRMNL |
| `src/full.liquid` | Markup for the full screen |
| `src/half_horizontal.liquid` | Top or bottom half of a stacked mashup |
| `src/half_vertical.liquid` | Left or right half of a side-by-side mashup |
| `src/quadrant.liquid` | One quarter of a 2x2 mashup |
| `src/shared.liquid` | Reusable markup included by the other templates |
| `src/settings.yml` | Plugin configuration — uploaded to TRMNL |

## Creating a New Plugin

You can start building a plugin locally, then `push` it to the TRMNL server for display on your device.

```sh
trmnlp init [my_plugin]  # generate
cd [my_plugin]
trmnlp serve             # develop locally
trmnlp login             # authenticate
trmnlp push              # upload
```

## Modifying an Existing Plugin

If you have built a plugin with the web-based editor, you can `clone` it, work on it locally, and `push` changes back to the server.

```sh
trmnlp login                   # authenticate
trmnlp clone [my_plugin] [id]  # first download
cd [my_plugin]
trmnlp serve                   # develop locally
trmnlp push                    # upload
```

## Commands

| Command | Description |
|---|---|
| `trmnlp init NAME` | Start a new plugin project |
| `trmnlp serve` | Start a local dev server |
| `trmnlp build` | Generate static HTML files, or PNGs with `--png` |
| `trmnlp lint` | Check plugin code against TRMNL best practices |
| `trmnlp test` | Run the plugin's tests in `tests/` |
| `trmnlp login` | Authenticate with TRMNL server |
| `trmnlp list` | List private plugins from TRMNL server |
| `trmnlp clone NAME ID` | Copy a plugin project from TRMNL server |
| `trmnlp pull` | Download latest plugin settings from TRMNL server |
| `trmnlp push` | Upload latest plugin settings to TRMNL server |
| `trmnlp version` | Show version |

`trmnlp lint` exits non-zero when it finds issues, so you can gate CI on it. Run `trmnlp help` for all flags.

Every command also checks RubyGems for a newer stable `trmnl_preview` release
and, when one is available, suggests `gem update trmnl_preview`, or
`bundle update trmnl_preview` when run through Bundler. An exact Gemfile pin must
be changed before Bundler can update it. Notices go to stderr, keeping lint JSON
output and exit status unchanged. The answer is cached for a day, so most runs
make no request; `trmnlp version` always asks RubyGems. `--quiet` or
`TRMNLP_NO_UPDATE_NOTIFIER=1` skips the check. Connection and read timeouts are
two seconds each; current versions and an unavailable registry stay silent. The
check never installs an update or changes your Gemfile or lockfile. Inside Docker there is no
check: the `bin/trmnlp` script pulls a newer image once a day instead.

Lint findings include a stable snake_case rule ID, severity and source locations.
Locations use project-relative paths and one-based line/column numbers, followed
by a source excerpt (up to 240 characters). Aggregate checks show their contributing
locations; checks for a missing chart setting show the related Highcharts usage.
Unused project custom-field values are omitted from excerpts because they can
contain credentials.

For CI integrations, use `trmnlp lint --format json`. It writes one JSON object
with `version: 1`, `passed` and an `issues` array. Each issue has `rule_id`,
`severity`, `message`, `locations` and, when available, `learn_more`. Each location
has `path`, `line`, `column` and `snippet`. A clean report has `passed: true` and
`issues: []`. All existing checks retain severity `error` and the same exit status:
zero when clean, nonzero when findings exist. `--quiet` suppresses either format.

The inline-style check counts CSS declarations in actual HTML `style` attributes,
with a limit of six across the view templates and Shared. All property names count,
including custom properties. HTML/Liquid comments, script strings, text,
`data-*` attributes and `<style>` blocks are excluded from this inline check.
Liquid in declaration values is counted without rendering the plugin, every branch included.

Filters from `custom_filters` in `.trmnlp.yml` exist only in trmnlp. TRMNL does not load them
and outputs the value unfiltered, so `no_custom_filters` reports each place the markup uses one.
Filters that trmnl-liquid also provides are not reported.
A filter that neither Liquid nor trmnl-liquid defines, such as a typo or one from another
Liquid (Jekyll, LiquidJS), is also output unfiltered on TRMNL, so `no_unknown_filters` reports it.

To accept a rule's findings, list its rule ID under `ignored_lint_rules` in `.trmnlp.yml`.
`trmnlp lint` then skips that check in both formats, so the CLI and CI agree. An unknown
rule ID is an error that lists the known ones, so a typo does not pass quietly.

## Building Static Files

`trmnlp build` renders every view to a static file under `_build/` — handy for exporting a snapshot or feeding the output into another pipeline. Run it from inside a plugin project:

```sh
trmnlp build        # writes _build/full.html, _build/half_horizontal.html, ...
trmnlp build --png  # also writes a PNG for each view
```

`--png` renders each view through the same screenshot pipeline `serve` uses. By default a PNG is 800×480 at the bit depth declared by the markup's `screen--Nbit` class (1-bit if none). Override any of those:

```sh
trmnlp build --png --color-depth 2
```

| Flag | Purpose |
|---|---|
| `--png` | Render a PNG per view alongside the HTML |
| `--width` | PNG width in pixels (default 800) |
| `--height` | PNG height in pixels (default 480) |
| `--color-depth` | PNG bit depth — 1-8 — overriding the markup |

`--width`, `--height`, and `--color-depth` apply only with `--png`. PNG rendering needs Firefox and ImageMagick installed; plain `trmnlp build` needs neither.

## Authentication

The `trmnlp login` command saves your API key to `~/.config/trmnlp/config.yml`.

If an environment variable is more convenient (for example in a CI/CD pipeline), you can set `$TRMNL_API_KEY` instead.

## Continuous Integration

`trmnlp init` and `trmnlp clone` scaffold a `.github/workflows/trmnl.yml`
workflow and initialize a Git repository, so a fresh project is ready to push
to GitHub. The workflow runs in GitHub Actions without `trmnlp login` — set the
`TRMNL_API_KEY` environment variable and it's used in place of the saved
config. Add it as a repository secret to activate the workflow; it looks like
this:

```yaml
name: TRMNL
on:
  pull_request:
  push:
    branches: [main]

jobs:
  lint:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v6
      - uses: ruby/setup-ruby@v1
        with:
          ruby-version: "4.0"
      - run: gem install trmnl_preview
      - run: trmnlp lint

  push:
    needs: lint
    if: github.ref == 'refs/heads/main'
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v6
      - uses: ruby/setup-ruby@v1
        with:
          ruby-version: "4.0"
      - run: gem install trmnl_preview
      - run: trmnlp push --force
        env:
          TRMNL_API_KEY: ${{ secrets.TRMNL_API_KEY }}
```

The `lint` job gates every pull request — `trmnlp lint` exits non-zero on
issues, so a failing check blocks the merge. The `push` job uploads to TRMNL
only on `main`.

> **Make sure `src/settings.yml` has an `id`.** `trmnlp push` updates the
> plugin with that id; without one it creates a *new* plugin on every run.
> Projects made with `trmnlp clone` or `trmnlp pull` already have it.

## Running trmnlp

The `bin/trmnlp` script is provided as a convenience. It will use the local Ruby gem if available, falling back to the `trmnl/trmnlp` Docker image.

You can modify the `bin/trmnlp` script to set up environment variables (plugin secrets, etc.) before running the server.

**Docker or gem?** The Docker image has everything trmnlp needs, including Firefox and the tools `trmnlp test` uses. The gem starts a little faster, but needs Ruby 4.0 and those tools installed yourself.

### Installing via Docker

To type `trmnlp` as with the gem, copy the script from the image onto your `PATH`:

```sh
mkdir -p ~/.local/bin
docker run --rm --entrypoint cat trmnl/trmnlp /app/templates/init/bin/trmnlp > ~/.local/bin/trmnlp
chmod +x ~/.local/bin/trmnlp
```

It runs each command in the image and pulls a newer image once a day. The steps that run the image
come from the image too, so the script itself does not go out of date. To stay on one release, set
`IMAGE` in the script to a tag such as `trmnl/trmnlp:v0.22.0` (v0.22.0 or later). `trmnlp init` puts
the same script in each plugin as `bin/trmnlp`.

Or run the image yourself:

```sh
docker run \
    --pull always \
    --publish 4567:4567 \
    --volume "$(pwd):/plugin" \
    trmnl/trmnlp serve \
    --bind 0.0.0.0
```

`--pull always` checks the registry on every run and pulls a newer image if one exists, so you don't have to remember to `docker pull` after each release.

Inside a container, `serve` binds to `0.0.0.0` automatically (it detects `/.dockerenv`) so the preview is reachable from your host browser. Outside Docker it binds to `127.0.0.1`.

Swap `serve` for any other command (`lint`, `login`, `clone`, etc.) to run it in a one-off container.

#### Interactive Mode

For running multiple commands (login, clone, serve), you can start an interactive shell:

```sh
docker run -it \
    --pull always \
    --publish 4567:4567 \
    --volume "$HOME/.config/trmnlp:/root/.config/trmnlp" \
    --volume "$(pwd):/plugin" \
    --entrypoint /bin/bash \
    trmnl/trmnlp
```

Then run commands inside the container:

```sh
trmnlp login
trmnlp clone my_plugin 12345
cd my_plugin
trmnlp serve
```

The config volume (`$HOME/.config/trmnlp`) persists your API key between sessions.

#### Docker Compose

For a checked-in config — like [`examples/hn-stories/`](examples/hn-stories/) uses — a minimal `docker-compose.yml`:

```yaml
services:
  trmnlp:
    image: trmnl/trmnlp
    pull_policy: always
    command: ["serve"]
    ports:
      - "4567:4567"
    volumes:
      - .:/plugin
```

Then `docker compose up`.

#### Building Locally

To build the Docker image from source:

```sh
git clone https://github.com/usetrmnl/trmnlp.git
cd trmnlp
docker build -t trmnlp .
```

### Installing via RubyGems

Prerequisites:

- Ruby >= 4.0
- For PNG rendering and `trmnlp test`:
  - Firefox
  - ImageMagick 7
- For some `trmnlp test` features ([Testing](docs/testing.md)):
  - libfaketime, for a transform's clock with `now:`
  - zbar, for `have_qr_code`
- Node 24, Python or PHP, for a transform in that language

```sh
gem install trmnl_preview
trmnlp serve
```

### Installing via Nix

On NixOS or any system with Nix, from this repository's flake:

```sh
nix profile install github:usetrmnl/trmnlp
trmnlp serve
```

The gems and the ImageMagick, zbar and Firefox binaries the commands need come from the package; on macOS, `trmnlp test` uses your system Firefox. `nix develop` opens a shell with Ruby, Bundler and every gem in `Gemfile.lock` already installed, so `bundle exec` needs no install step.

## `.trmnlp.yml` Reference - Project Config

The `.trmnlp.yml` file lives in the root of the plugin project, and is for configuring the local dev server.

System environment variables are made available in the `{{ env }}` Liquid variable in this file only. This can be used to safely
supply plugin secrets, like API keys.

All fields are optional.

```yaml
---
# auto-reload when files change (`watch: false` to disable)
watch:
  - src
  - .trmnlp.yml

# values of custom fields (defined in src/settings.yml)
custom_fields:
  station: "{{ env.ICAO }}" # interpolate $IACO environment variable

# Time zone IANA identifier to inject into trmnl.user; see https://en.wikipedia.org/wiki/List_of_tz_database_time_zones
time_zone: America/New_York

# Serverless transforms run automatically when a src/transform.*
# file is present. Set to 'disabled' to turn off.
transform_runtime: enabled

# Optional remote transform daemon URL — when set, transforms POST
# here instead of running locally. Useful for production-fidelity
# testing against a real microVM daemon.
# serverless_daemon_url: https://transforms.your-team.example

# Optional explicit language for src/transform.* (otherwise inferred from extension)
# serverless_language: python

# override variables
variables:
  trmnl:
    user:
      name: Peter Quill
    plugin_settings:
      instance_name: Kevin Bacon Facts

# rule IDs whose findings `trmnlp lint` drops
ignored_lint_rules:
  - no_opacity

# plugin_merge strategy: the plugins this one reads, as "<keyname>_<id>" on TRMNL,
# each mapped to the trmnlp project whose last fetched data stands in for it
merged_plugins:
  private_plugin_42: ../weather

# a third-party plugin's markup endpoint; see Third-party plugins
third_party:
  plugin_markup_url: http://localhost:3000/markup

# replace literal asset URLs during serve, test, and build --png
asset_overrides:
  https://example.com/logo.svg: assets/logo.svg
  https://example.com/icons/: assets/icons
  https://example.com/app.js: https://mirror.example.com/app.js
```

`asset_overrides` keys are literal URLs. A key ending in `/` matches a URL prefix and maps to a local folder or a URL prefix ending in `/`; the longest matching key wins. Other keys map to a local file or another URL. Local paths are relative to the plugin directory. Wildcards, regular expressions and placeholders are not supported. A missing local file is an error. `build` keeps published URLs in HTML by default; `build --bundle-assets` copies overridden assets into `_build/assets/` and uses relative links. In a plugin test, `trmnl.render(asset_overrides: { 'https://example.com/app.js' => { body: 'window.ready = true', content_type: 'text/javascript' } })` adds an override for that test. The test mapping wins on the same key, and `content_type` defaults to the URL's file type. `trmnl.transform` accepts the same mapping.

`trmnlp serve` redraws when an overridden local file or folder changes, without adding it to `watch`. For an override that points at another URL, such as a bundler's dev server, the open preview asks again every second for the files it loaded and redraws when one changes; trmnlp keeps each file as long as that server's cache-control allows.

An `async_polling` plugin gets `{{ callback_url }}` in its polling url. It points at
`trmnlp serve`'s `/callback` route, where the API posts `merge_variables` after answering 202.

## OAuth2

This feature is in beta. Please report incorrect behaviour at https://github.com/usetrmnl/trmnlp/issues.

Some private plugins fetch data from a third-party API that requires the user to authorize access first (the OAuth2 authorization code flow). `trmnlp` can run that flow locally so you can preview the plugin with a real token. It injects the token into your polling request the same way the hosted service does, so a plugin that works locally behaves the same once deployed.

### 1. Configure the provider

Add the flat `oauth_*` keys to `src/settings.yml`. These are the provider definition, and they round-trip through `trmnlp push` and `pull` (the hosted service stores them on the plugin setting):

```yaml
oauth_enabled: "true"
oauth_authorize_url: https://github.com/login/oauth/authorize
oauth_token_url: https://github.com/login/oauth/access_token
oauth_scopes: "read:user user:email"
oauth_pkce_enabled: "true"      # optional, default false
# oauth_scope_separator: " "      # optional; some providers use ","
# oauth_refresh_url: https://...  # optional; defaults to oauth_token_url
# oauth_token_request_auth_method: header  # optional; "header" sends the client credentials as HTTP Basic, otherwise they go in the body
```

Your OAuth app credentials stay local and are never synced, so set them in your environment:

```sh
export TRMNL_OAUTH_CLIENT_ID=your-oauth-app-client-id
export TRMNL_OAUTH_CLIENT_SECRET=your-oauth-app-client-secret
```

PKCE-only providers do not need a client secret.

### 2. Register the redirect URI

In your OAuth app on the provider's site, register this redirect URI:

```
http://localhost:4567/oauth/callback
```

Match the port if you run `trmnlp serve` on a different one.

### 3. Connect

Run `trmnlp serve` and open the preview. When OAuth is configured but not yet connected, a **Connect account** banner appears. Click it to authorize in your browser. `trmnlp` stores the tokens in its cache directory (never in your project) and refreshes them automatically before they expire. Use the **Disconnect** link to reconnect after changing scopes.

### 4. Use the token

Reference the token in your `src/settings.yml` polling configuration with the same variables the hosted service exposes:

- `{{ oauth_access_token }}`
- `{{ oauth_token_type }}` (defaults to `Bearer`)
- `{{ oauth_client_id }}`

For example, as a polling header:

```
Authorization=Bearer {{ oauth_access_token }}
```

## Third-party plugins

A [third-party plugin](https://docs.trmnl.com/go/plugin-marketplace/introduction) serves its own markup ([how TRMNL asks for it](https://docs.trmnl.com/go/plugin-marketplace/plugin-screen-generation-flow)). Point trmnlp at the plugin's markup endpoint in `.trmnlp.yml`, and `serve`, `build` and `test` draw each view from it:

```yaml
third_party:
  plugin_markup_url: http://localhost:3000/markup
  access_token: "{{ env.PLUGIN_ACCESS_TOKEN }}" # optional, sent as Authorization: Bearer
  user_uuid: 1b2c3d4e-0000-4000-8000-000000000001 # optional, the uuid your plugin stored at install
```

For each view, trmnlp sends the request TRMNL sends: a form-encoded POST of `user_uuid` and the `trmnl` variables (`trmnl[user][...]`, `trmnl[device][width]` and so on) for the device being drawn. The plugin answers with JSON:

```json
{ "markup": "...", "markup_half_horizontal": "...", "markup_half_vertical": "...", "markup_quadrant": "...",
  "shared": "...", "merge_variables": { "team": "Porto" } }
```

Each view's markup renders after `shared` with `merge_variables` only, as on TRMNL, and a view the answer leaves out shows "… view not available.". Like one TRMNL refresh, one answer draws every view: `build` asks once per device, and `serve` asks once per page load and shows the `merge_variables` in its data panel. An answer that is not 2xx, not a JSON object, or has a markup that is not a string shows why on the screen. In a test, mock the url to change the merge variables:

```ruby
mocks = { 'http://localhost:3000/markup' => { json: { markup: '<span class="title">{{ team }}</span>', merge_variables: { team: 'Porto' } } } }
expect(trmnl.render(mocks:)).to have_text('Porto')
```

trmnlp posts to a localhost url, which TRMNL refuses, so a plugin running on your machine works without a tunnel. `trmnlp lint` checks the markup in `src/`, so it does not apply to a third-party plugin.

## Serverless Transforms

`trmnlp` can run a transform script (`python`, `ruby`, `php`, or `node`) against the polled API response before handing data to your Liquid templates — matching the hosted plugin service's behavior.

Drop a file at `src/transform.{py,rb,php,js}` and define a `run(input)` function — transforms are enabled by default, so it runs automatically. To turn them off, set `transform_runtime: disabled` in `.trmnlp.yml`.

> **Heads up:** because transforms run by default, a plugin you `clone` or `pull` from somewhere else will execute its `src/transform.*` code on your machine the first time you preview it — there is no opt-in prompt. Review a third-party plugin's transform script before serving it, or set `transform_runtime: disabled`.

The transform receives the polled response on stdin as JSON; whatever `run(input)` returns becomes the new merge data.

Example `src/transform.py`:

```python
def run(input):
    return {"items": [x["title"] for x in input["data"]]}
```

The trmnlp image bundles `python3`, `node`, `php`, and `ruby` — no sidecar daemon required.

### Language detection

The transform language comes from the **file extension**:

| File              | Language |
|-------------------|----------|
| `src/transform.py`  | `python` |
| `src/transform.rb`  | `ruby`   |
| `src/transform.js`  | `node`   |
| `src/transform.php` | `php`    |

`trmnlp push` uploads the file under its own name, and the hosted service records `serverless_language` from the extension automatically — you don't need to set it by hand. `trmnlp pull` / `trmnlp clone` bring the transform file back under the same name.

### Pointing at a remote daemon

For production-fidelity testing against a real microVM daemon, set `serverless_daemon_url:` in `.trmnlp.yml`:

```yaml
transform_runtime: enabled
serverless_daemon_url: https://transforms.your-team.example
```

Provide the daemon's bearer token via `$TRMNL_SERVERLESS_DAEMON_API_KEY` (env-first, mirroring how `$TRMNL_API_KEY` works for trmnl.com auth):

```sh
export TRMNL_SERVERLESS_DAEMON_API_KEY=...
trmnlp serve
```

Or commit a per-project value to `.trmnlp.yml` as `serverless_daemon_api_key:` — though the env var is preferred to keep the secret out of version control.

A complete worked example lives at [`examples/hn-stories/`](examples/hn-stories/) — a polling plugin that fetches the Hacker News top-stories list, enriches each story via additional HTTPS calls from inside the transform, and renders the result with TRMNL design-system markup across all four sizes. `cd examples/hn-stories && docker compose up` and you're running it.

## `src/settings.yml` Reference (Plugin Config)

The `settings.yml` file is part of the plugin definition, and is uploaded and downloaded by `trmnlp push` / `pull`.

`framework_version:` pins the [TRMNL Design System](https://trmnl.com/framework) version this plugin renders against — `latest` (the default) tracks the newest release, or set a specific version for reproducibility. It lives here rather than in `.trmnlp.yml` so the value round-trips with the hosted plugin service. The list of known versions is read from the [design system's published manifest](https://github.com/usetrmnl/trmnl-framework) once per run; if that request fails, the copy bundled in the gem is used. Because either list can lag a release, any well-formed version number is accepted — a version the manifest has not heard of still renders against that version's assets rather than failing — `trmnlp serve` and `build` note it with a warning, in case it was a typo.

`description:` is an optional one-line summary of the plugin, up to 35 characters. `trmnlp lint` reports anything longer, and `trmnlp list` shows it next to each plugin name.

`recipe_overview:` is optional free text for a published recipe, with no length limit. TRMNL shows it on the public recipe page with its line breaks kept, and its first 120 characters feed the page's link preview. An overview of at least 100 words lets the recipe appear in Google and other search engines; `trmnlp lint` reports one that is shorter. Put credits and links in an About This Plugin field instead. Leave the key out to keep the overview already on TRMNL; an empty value clears it.

A recipe needs a custom field with `field_type: author_bio` that gives users a way to reach the author: an `email_address`, a `github_url`, a `learn_more_url`, or an email address or link in its `description`. `trmnlp lint` reports a recipe without one. A Discord link or handle alone is not enough, because not every user has access to Discord.

See [TRMNL documentation](https://help.trmnl.com/en/articles/10542599-importing-and-exporting-private-plugins#h_581fb988f0) for details on this file's contents.



## Testing Plugins

`trmnlp test` runs the RSpec files in your plugin's `tests/` folder through the same pipeline `serve` and `build` use, with fake APIs and a fixed clock. `trmnlp init` starts a plugin with a test and a GitHub workflow that runs it. See [Testing Plugins](https://github.com/usetrmnl/trmnlp/blob/main/docs/testing.md) for the API, the matchers, snapshots and running tests in parallel.

## Development

To run trmnlp from a checkout of this repo — handy for trying unreleased changes or contributing:

```sh
git clone https://github.com/usetrmnl/trmnlp.git
cd trmnlp
bundle install
bundle exec bin/trmnlp serve
```

The repo pins its Ruby version in `.ruby-version` — a version manager will pick it up when you `cd` in. This `bin/trmnlp` runs the CLI straight from `lib/`; it's a different script from the gem-or-Docker `bin/trmnlp` that `trmnlp init` scaffolds into a plugin project.

## Tests

To test, run:

```sh
bin/rake
```

Specs run under SimpleCov; a coverage report is written to `coverage/`.

## Releasing

Releases are automated. The [`Release` workflow](.github/workflows/release.yaml)
fires whenever `lib/trmnlp/version.rb` changes on `main`, then tags the commit,
publishes the gem to RubyGems, and pushes the multi-arch Docker image. Each step
is idempotent, so the workflow is safe to re-run after a partial failure.

To cut a release:

1. Bump the version in `lib/trmnlp/version.rb`.
2. Run `bundle install` so `Gemfile.lock` picks up the new version.
3. Commit and merge to `main` — the workflow does the rest.

By convention, add a matching `CHANGELOG.md` entry in the same change.

## Related guides

- [Private Plugins](https://help.trmnl.com/en/articles/9510536-private-plugins): strategies, polling and webhooks
- [Liquid 101](https://help.trmnl.com/en/articles/10671186-liquid-101) and the [Framework Design Docs](https://help.trmnl.com/en/articles/12410486-framework-design-docs)
- [Custom plugin form builder](https://help.trmnl.com/en/articles/10513740-custom-plugin-form-builder): the form fields `src/settings.yml` declares
- [GitHub Sync](https://help.trmnl.com/en/articles/15977899-github-sync)
- [Recipe best practices](https://help.trmnl.com/en/articles/11395668-recipe-best-practices) and [Demo Data for Publishing Plugins](https://help.trmnl.com/en/articles/12772238-demo-data-for-publishing-plugins)
- [TRMNL CLI](https://help.trmnl.com/en/articles/17226209-trmnl-cli): the rest of your account from the terminal
- [MCP Server](https://help.trmnl.com/en/articles/17432548-mcp-server) and our [agent skills](https://github.com/usetrmnl/trmnl-agent-skills): build plugins with an AI agent

## Contributing

Bug reports and pull requests are welcome on GitHub at https://github.com/usetrmnl/trmnlp.

## License

The gem is available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).
