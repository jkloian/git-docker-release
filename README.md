# git-docker-release

Ruby gem: interactive **git** tags (RC / production) and a **release** pipeline (assets, `docker build`, push to GHCR, `git push`) driven by `.release.yml` in each application repo.

## Install (consuming Rails app)

Add to your `Gemfile`:

```ruby
gem "git-docker-release", github: "jkloian/git-docker-release", tag: "v0.1.0"
```

Until the first tag exists, use a local path:

```ruby
gem "git-docker-release", path: File.expand_path("~/git/git-docker-release")
```

Run `bundle install`.

## CLI

From the app root (after `bundle install`):

```bash
bundle exec git-docker-release tag      # interactive tagging
bundle exec git-docker-release release  # non-interactive release (tag must exist on HEAD)
```

Optional thin wrappers in `bin/tag` and `bin/release` that call the above.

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
| `branches.rc` / `branches.production` | Branch names for RC vs production tags |
| `registry` | Default `ghcr.io` |
| `image` | Optional full image repo (no tag); else derived from `origin` |
| `base_image.repo` / `base_image.tag_file` | Docker build args |
| `env_file` | Dotenv file before release (e.g. `.env.release`) |
| `ci.command` / `ci.skip` | Freshness gate via `GitDockerRelease::CiHistory` |
| `assets.command` / `assets.env` | e.g. `ASSET_VERSION: "{{tag}}"` |
| `docker.extra_build_args` | e.g. `SKIP_VITE_BUILD=true` |
| `docker.prepare_command` | Shell command before `docker build` |
| `docker.prune_before_build` | Run `docker system prune` (default true) |
| `git.remote` / `git.push_branch` / `git.push_tag` | Push behaviour |

## Environment (release)

| Variable | Purpose |
|----------|---------|
| `GHCR_TOKEN` or `GITHUB_TOKEN` | Docker registry login |
| `GHCR_USERNAME` or `GITHUB_ACTOR` | Docker registry username |
| App-specific | e.g. AWS for asset upload (via `.env.release`) |

## Development

```bash
bundle install
bundle exec rspec
```

## License

MIT
