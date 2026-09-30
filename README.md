# Zen In Ireland

Source for [www.zenireland.com](https://www.zenireland.com/), the website of
Zen In Ireland / Earth+Sky Zen.

It's a [Jekyll](https://jekyllrb.com/) static site. Posts (events, schedules,
teachings) are edited through [TinaCMS](https://tina.io/) at `/admin`, and
the site is deployed to GitHub Pages on every push to `master`.

## Layout

| Path                                    | What                                                        |
|-----------------------------------------|-------------------------------------------------------------|
| `*.html`, `events/`                     | Site pages                                                  |
| `_posts/`                               | Posts, named `YYYY-MM-DD-title.md`                          |
| `_layouts/`                             | Page and post layouts                                       |
| `_plugins/`                             | Custom Liquid filters                                       |
| `img/`, `stylesheets/`, `js/`           | Images, CSS, JavaScript                                     |
| `tina/`                                 | TinaCMS schema and config                                   |
| `old_site/`                             | Pages kept from the previous design                         |
| `Dockerfile`                            | Builder image used by CI, and a self-contained nginx image  |
| `.github/workflows/jekyll.yml`          | Build and deploy to GitHub Pages                            |

## Working on the site

You need Ruby, Node and [`just`](https://github.com/casey/just). Run
`just --list` to see all recipes.

```sh
just bundle-install       # install gems
just jekyll-build         # build into _site/
just jekyll-build-watch   # rebuild on changes
just web-server           # serve _site/ with lighttpd on :8080

just npm-ci               # install Node packages
just tina-dev             # TinaCMS dev server + jekyll serve, with the editor at /admin
```

TinaCMS needs `TINA_TOKEN` and `NEXT_PUBLIC_TINA_CLIENT_ID` in a `.env` file
in the repo root. `just` loads it automatically.

To preview the site exactly as it's built for production, in nginx:

```sh
just docker-build http-server auto linux/arm64   # or linux/amd64 on an Intel machine
just docker-run                                  # http://localhost:8080
```

## Deploying

Push to `master`. The workflow builds the site inside a prebuilt Docker image
that already has the gems and the TinaCMS admin installed, so deploys take
under a minute.

That image has to be rebuilt and pushed by hand after changing gems, npm
packages or anything in `tina/`. See **[BUILD.md](BUILD.md)** for why it
works this way, when to rebuild, and the commands to run.
