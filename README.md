# git-docker-release

Ruby gem: interactive **git** tags (RC / production) and a unified **release** command that either runs the legacy Docker build/push pipeline or a Kamal deploy — chosen by an explicit `deployer` in `.release.yml`.

## Install (consuming Rails app)

Add to your `Gemfile`:

```ruby
gem "git-docker-release", github: "jkloian/git-docker-release", tag: "v0.2.3"
```

Until the first tag exists, use a local path:

```ruby
gem "git-docker-release", path: File.expand_path("~/git/git-docker-release")
```

Run `bundle install`.

## CLI

From the app root (after `bundle install`):

```bash
bundle exec git-docker-release tag            # interactive tagging
bundle exec git-docker-release release        # docker or kamal path (see deployer)
bundle exec git-docker-release install-hooks  # install .kamal/hooks/pre-connect guard
bundle exec git-docker-release kamal-guard    # used by the hook (needs KAMAL_DESTINATION)
```

Optional thin wrappers in `bin/tag` and `bin/release` that call the above.

### Required: `deployer`

`.release.yml` **must** set:

```yaml
deployer: docker   # legacy assets + docker build/push
# or
deployer: kamal    # enforce branch/tag, sync APP_VERSION, kamal deploy
```

Release fails immediately if `deployer` is missing or not `docker`/`kamal`. There is no auto-detect.

Policy and guard failures print a single line (`Error: …`) and exit 1 — no Ruby backtrace. Unexpected bugs still show a normal stack dump.

## `bin/ci` and CI history

After `config/boot`, require and record runs so release can skip redundant CI:

```ruby
require "git_docker_release/ci_history"
# in rescue/ensure around your CI runner:
GitDockerRelease::CiHistory.append_run!(status: "success", duration_seconds: ...)
```

History file: `.ci_history.json` at the git repo root (or set `CI_HISTORY_PATH`).

## Configuration (`.release.yml`)

See defaults in [`lib/git_docker_release/config.rb`](lib/git_docker_release/config.rb). Common keys:

| Key | Purpose |
|-----|---------|
| `deployer` | **Required.** `docker` or `kamal` |
| `branches.rc` / `branches.production` | Branch names for RC vs production tags |
| `registry` | Default `ghcr.io` (docker path) |
| `image` | Optional full image repo (no tag); else derived from `origin` |
| `base_image.repo` / `base_image.tag_file` | Docker build args (docker path) |
| `env_file` | Dotenv file before release (e.g. `.env.release`) |
| `ci.command` / `ci.skip` | Freshness gate via `GitDockerRelease::CiHistory` |
| `assets.command` / `assets.env` | Docker path only (e.g. `ASSET_VERSION: "{{tag}}"`) |
| `docker.*` | Docker path build options |
| `kamal.destinations.rc` / `.production` | Kamal `-d` mapping (default `staging` / `production`) |
| `kamal.sync_app_version` | Update `env.clear.APP_VERSION` in `config/deploy.<dest>.yml` from HEAD tag (default true) |
| `kamal.command` | Default `bundle exec kamal` |
| `git.remote` / `git.push_branch` / `git.push_tag` | Push behaviour after successful release |

### Example: legacy Docker

```yaml
deployer: docker
branches:
  rc: staging
  production: master
assets:
  command: bin/build-and-upload-assets
  env:
    ASSET_VERSION: "{{tag}}"
```

### Example: Kamal

```yaml
deployer: kamal
branches:
  rc: staging
  production: master
ci:
  skip: false
kamal:
  destinations:
    rc: staging
    production: production
  sync_app_version: true
```

## Kamal release behaviour

1. Enforce: only configured RC/production branches; HEAD must have a matching tag (`vX.Y.ZrcN` or `vX.Y.Z`).
2. Map branch → Kamal destination (`staging` → `-d staging`, `master` → `-d production` by default).
3. Optionally run CI if history is stale.
4. Sync `APP_VERSION` in `config/deploy.<destination>.yml` to the HEAD tag (file must already define `env.clear.APP_VERSION`). The bump is **not** auto-committed — commit it when convenient.
5. Run `bundle exec kamal deploy -d <destination> --version <tag>`.
6. Optionally `git push` branch and tag.

Does **not** run the legacy docker build/push or `assets.command`. Use Kamal builder + app hooks (e.g. `pre-deploy` asset upload) for that.

### Secondary guard (recommended)

```bash
bundle exec git-docker-release install-hooks
```

Installs `.kamal/hooks/pre-connect` so raw `bin/kamal deploy -d …` still enforces branch/tag/destination. Other Kamal commands (`app exec`, `logs`, etc.) are not gated — `kamal-guard` no-ops unless `KAMAL_COMMAND=deploy`. Use `--force` to replace a custom hook. Bumping the gem updates behavior without reinstalling the hook.

## Environment (docker release)

| Variable | Purpose |
|----------|---------|
| `GHCR_TOKEN` or `GITHUB_TOKEN` | Docker registry login |
| `GHCR_USERNAME` or `GITHUB_ACTOR` | Docker registry username |
| App-specific | e.g. AWS for asset upload (via `.env.release`) |

## Migration notes

1. Bump the gem to a release that includes Kamal support.
2. Add `deployer: docker` or `deployer: kamal` to `.release.yml` (required — release will fail without it).
3. For Kamal apps: ensure `config/deploy.<destination>.yml` already has `env.clear.APP_VERSION`, then run `install-hooks`.
4. Keep using `bin/tag` then `bin/release`.

## Development

```bash
bundle install
bundle exec rspec
```

## License

MIT
