# budgero-deploy

Builds a [Budgero](https://github.com/tombadilo-bombadilo/budgero) self-host image from the latest upstream release with a few feature branches of the fork [bockwursthans/budgero](https://github.com/bockwursthans/budgero) merged in, tests it, and publishes it to `ghcr.io/bockwursthans/budgero`.

The image is public, so a server can pull it without credentials. This repository never gets access to a server.

## How it works

The workflow [`.github/workflows/build.yml`](.github/workflows/build.yml) runs every night and on demand (Actions → build → Run workflow).

1. [`scripts/compose-source.sh`](scripts/compose-source.sh) checks out the upstream base (by default the latest release) and merges every feature branch from `deploy.json` on top. If a branch doesn't merge cleanly, the run fails and nothing is published.
2. If an image for exactly this base and these branch heads already exists, the run stops. Set `force` to rebuild anyway.
3. Everything upstream CI checks runs: install, build, type-check, lint, i18n check, the core, runtime and app tests, and `go test`.
4. A self-host binary is built and the end-to-end tests from [bockwursthans/budgero-e2e](https://github.com/bockwursthans/budgero-e2e) run against it.
5. Only then is the image built from upstream's `selfhost.Dockerfile` and pushed.

Once every feature branch is part of the upstream base (merged and released), the run builds nothing and says so in its summary: switch to the official image and disable the workflow.

## Configuration

`deploy.json`:

| Key | Meaning |
| --- | --- |
| `upstream` | Repository the base comes from |
| `base` | `latest-release`, or any tag, branch or commit of `upstream` |
| `fork` | Repository the feature branches come from |
| `features` | Branches merged onto the base, in this order |
| `generated` | Generated files (`path`) and the command that regenerates them; a merge conflict only in these files is not an error, the file is regenerated after the install |
| `e2e` | Repository with the end-to-end tests |
| `image` | Image to publish |
| `channel` | Moving tag a server follows |

## Tags

- `deploy` (the channel) always points at the newest image that passed every check.
- `<base>-<key>`, for example `v1.22.1-3f2a9c01b7de`, pins one build. `key` is derived from the base commit and the feature branch heads, so it changes exactly when one of them moves. Use it to roll back.

The image labels record the base, the merged branches with their commits, and the source commit.

## Operations

- GitHub disables scheduled workflows after 60 days without activity in the repository. Re-enable it under Actions, or push a commit.
- The package is published by this repository's workflow, so it is linked to it and inherits its public visibility. Anyone can pull it without logging in.
- A failing run sends GitHub's usual notification mail. If the end-to-end tests fail, the run keeps their results as the `e2e-results` artifact.

## License

AGPL-3.0, like Budgero. See [LICENSE](LICENSE).
