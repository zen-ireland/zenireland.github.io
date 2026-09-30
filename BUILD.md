# Building and deploying the site

The site is built and deployed to GitHub Pages by the workflow in
`.github/workflows/jekyll.yml`, which runs on every push to `master` (and can
be triggered by hand from the Actions tab).

## Why a prebuilt builder image

The workflow used to do everything from scratch on each run:

1. install Node
2. `npm install` and build the TinaCMS admin UI
3. install Ruby
4. `bundle install`
5. `jekyll build`

That was slow. The Actions cache didn't help much: pushes to this repo are
infrequent, and GitHub evicts caches that haven't been used for 7 days, so
most runs started with a cold cache.

Now the slow, rarely-changing parts (Ruby, the gems, Node, the npm packages
and the built TinaCMS admin) are baked into a Docker image,
`ghcr.io/zen-ireland/zen-github-builder`, which is built locally and pushed
to the GitHub Container Registry. The workflow runs its job inside that image,
so each deploy only has to:

1. check out the repo
2. `bundle install` (a no-op, since the gems are already in the image)
3. `bundle exec jekyll build` with `JEKYLL_ENV=production`
4. copy the prebuilt TinaCMS admin from `/root/build/admin` into `_site/admin`
5. upload `_site` and deploy it to Pages

A deploy now takes under a minute.

## What's in the image

The `github-builder` target in the `Dockerfile` is built from these stages:

| Stage          | Base                       | What it does                                                       |
|----------------|----------------------------|--------------------------------------------------------------------|
| `ruby-builder` | `ruby:*-alpine`            | Installs build tools and runs `bundle install` from `Gemfile.lock` |
| `node-builder` | `node:*-alpine`            | Runs `npm install` from `package-lock.json`                        |
| `tina-builder` | `node-builder`             | Runs `tinacms build`, producing `admin/`                           |
| `github-builder` | `ruby-builder`           | Adds `git` and `tar`, copies `admin/` from `tina-builder` into `/root/build/admin` |

The `ruby-builder` gems live in the image's system gem path, which is why
`bundle install` in the checked-out repo has nothing to do.

`git` and `tar` are there because GitHub's actions (`checkout`,
`upload-pages-artifact`) need them inside the container.

## When to rebuild the image

The image doesn't pick up changes from the repo on its own. Rebuild and push
it after changing any of:

- `Gemfile` / `Gemfile.lock` (new or updated gems)
- `package.json` / `package-lock.json` (e.g. a TinaCMS upgrade)
- anything under `tina/` (the TinaCMS schema/config: the admin UI is built
  into the image, so schema changes won't reach the live `/admin` until you do)
- the Ruby or Node base image versions in the `Dockerfile`

Changes to posts, pages, layouts, CSS and images **don't** need a rebuild;
they're picked up by the `jekyll build` in the workflow.

If the gems in the image and `Gemfile.lock` get out of sync, the workflow's
`bundle install` step will install the difference, so the build still works,
just more slowly, until the image is rebuilt.

## Rebuilding and pushing the image

### One-time setup

Create a `.env` file in the repo root (it's in `.gitignore`, and `just` loads
it automatically):

```sh
TINA_TOKEN=...                          # TinaCMS read-only token, from tina.io
NEXT_PUBLIC_TINA_CLIENT_ID=...          # TinaCMS client ID, from tina.io
GITHUB_CONTAINER_REGISTRY_ACCESS_TOKEN=... # GitHub personal access token (classic) with write:packages
```

The file is passed to the build as a BuildKit secret
(`--secret id=env,src=.env`) and is only mounted during the `tinacms build`
step, so the tokens don't end up in any image layer.

You'll also need Docker (with BuildKit, which is the default) and
[`just`](https://github.com/casey/just).

### Build, log in, push

```sh
just docker-build          # build the github-builder target
just github-gcr-login      # log in to ghcr.io with the token from .env
just github-registry-push  # push ghcr.io/zen-ireland/zen-github-builder:latest
```

What those do:

- **`just docker-build`**: runs
  `docker build --platform linux/amd64 --target github-builder --secret id=env,src=.env .`
  and tags the result as both `zen-github-builder` and
  `ghcr.io/zen-ireland/zen-github-builder`. It takes an optional target,
  progress style and platform:
  `just docker-build <target> <auto|plain|tty> <platform>`.
- **`just docker-build-verbose`**: the same, with `--progress plain`, so
  you can see the full output of each step. Useful when the Tina build fails.
- **`just github-gcr-login`**: pipes `$GITHUB_CONTAINER_REGISTRY_ACCESS_TOKEN`
  into `docker login ghcr.io`. You only need to do this once per machine
  (until the token expires).
- **`just github-registry-push`**: pushes the `:latest` tag. The next
  workflow run will pull it.

Then push a commit, or re-run the workflow from the Actions tab, to deploy
with the new image.

### Package visibility

The workflow pulls the image without logging in, so the
`zen-github-builder` package on ghcr.io must be **public**. The
`org.opencontainers.image.source` label in the `Dockerfile` links the package
to this repo so it shows up on the repo page.

### Building on Apple Silicon

GitHub's `ubuntu-latest` runners are `linux/amd64`, so `just docker-build`
builds for `linux/amd64` by default, even on an ARM Mac, where it runs under
emulation and is noticeably slower. **Don't** push an image built with
`linux/arm64`: the workflow won't be able to run it.

## Building locally without Docker

For working on the site itself you don't need the image:

```sh
just bundle-install        # bundle install
just jekyll-build          # bundle exec jekyll build  -> _site/
just jekyll-build-watch    # rebuild on changes
just web-server            # serve with lighttpd using lighttpd.conf

just npm-ci                # npm ci --omit=optional
just tina-dev              # TinaCMS dev server + jekyll serve (admin at /admin)
just tina-build            # build the TinaCMS admin into admin/
```

## Previewing the production build locally

The `http-server` target builds the whole site into an nginx image. It copies
the repo into the image (filtered by `.dockerignore`) and runs
`JEKYLL_ENV=production jekyll build`, the same way the workflow builds from
its checkout, then adds the TinaCMS admin.

```sh
just docker-build http-server auto linux/arm64   # native build on an ARM Mac
just docker-run                                  # serves on http://localhost:8080
```

`just docker-run <target>` runs any `zen-<target>` image, with `http-server` as
the default. Nothing built for local preview needs to be pushed.

## Other Dockerfile targets

`github-builder-run` runs `jekyll build` inside the builder image. It's handy
for checking that a rebuilt builder image can still build the site. The deploy
workflow doesn't use it.
