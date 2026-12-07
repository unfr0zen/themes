<div align="center">

<img src="assets/icon.png" alt="unfr0zen" width="128">

# unfr0zen themes

**Signed home screen themes for Nest Learning Thermostats running [unfr0zen](https://github.com/unfr0zen/unfr0zen), installed from Home Assistant over MQTT, Zigbee or Matter.**

[![Build](https://dl.circleci.com/status-badge/img/gh/unfr0zen/themes/tree/main.svg?style=shield)](https://dl.circleci.com/status-badge/redirect/gh/unfr0zen/themes/tree/main)
[![GitHub License](https://img.shields.io/github/license/unfr0zen/themes)](LICENSE)
[![Discord](https://img.shields.io/badge/Discord-join-5865F2?logo=discord&logoColor=white)](https://discord.gg/fBqjAFARYg)

**[Website](https://unfr0zen.com/) · [Integrations](https://unfr0zen.com/integrations/) · [Theme API](https://github.com/unfr0zen/unfr0zen/blob/main/crates/nestlocal/themes/README.md) · [Home Assistant integration](https://github.com/unfr0zen/homeassistant-unfr0zen)**

</div>

## How it works

Each folder under `themes/` is one theme: a `theme.lua`, its assets, a LICENSE
and a `metadata.json`. CircleCI checks every push and renders the theme with
the thermostat's own renderer. After a merge to `main` it packs each theme,
signs its manifest with the release key, and publishes the packages to GitHub
Container Registry and the catalogue to GitHub Pages.

## Contribute a theme

1. Fork this repository and create `themes/<id>/`, with a lowercase ID that no
   other theme uses.
2. Write `theme.lua` following the
   [theme API](https://github.com/unfr0zen/unfr0zen/blob/main/crates/nestlocal/themes/README.md).
   Keep the theme self-contained: it may use only its own files and the shared
   `common:` modules.
3. Add a LICENSE, and the license of every font or image you include. Use only
   assets you may redistribute.
4. Add `metadata.json` (see below).
5. Open a pull request. CircleCI renders the theme in each thermostat state and
   both temperature units; review those previews in the build's artifacts.

Submit source files and metadata only: the packages, signatures and catalogue are
generated after merge.

### metadata.json

```json
{
  "schema": 1,
  "id": "mydial",
  "name": "My dial",
  "version": "0.1.0",
  "api": 1,
  "author": {"name": "Ada Lovelace", "email": "ada@example.com", "url": "https://example.com/ada"},
  "contributors": [{"name": "Grace Hopper"}],
  "license": "MIT",
  "description": "One sentence shown in the marketplace."
}
```

- **`id`** matches the folder name.
- **`author`** and each entry of the optional **`contributors`** list name a
  person as npm does: `name`, with `email` and an `https` `url` optional.
- **`license`** is an SPDX expression covering the theme and its assets.
- **`translations`** (optional) gives the `name` and `description` in the Home
  Assistant card's other languages, keyed by `cs`, `da`, `de`, `es`, `fr`, `it`,
  `nb`, `nl`, `pl`, `pt-BR`, `sv` and `zh-Hans`; either field may be left out to
  keep the English one.

[`metadata.schema.json`](metadata.schema.json) has every field and its limits.

### Versions

`version` is `MAJOR.MINOR.PATCH`; a new theme starts at `0.1.0`. Raise it
whenever the theme's files change, and only then. CircleCI compares each theme
with the published catalogue and fails when:

- the files changed but the version is not higher than the released one;
- the version changed but the files did not.

Metadata alone needs no new version: it is not part of the signed package.

## Check a theme locally

With Python 3.13 and [Pillow](requirements.txt):

```sh
python -m pip install -r requirements.txt
python scripts/catalog.py validate
python scripts/catalog.py versions
```

`validate` checks metadata, files and assets; `versions` compares your themes
with the published catalogue. To render the previews as CircleCI does, install
Rust and clone unfr0zen with the revision pinned in
[`scripts/renderer-ref`](scripts/renderer-ref), then:

```sh
python scripts/catalog.py previews --renderer /path/to/unfr0zen
```

The previews land in `dist/previews`.

## License

The catalogue tooling is under the [MIT License](LICENSE). Each theme carries its
own license in its folder; bundled assets retain their respective licenses.
