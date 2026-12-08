# kppsite: kpp.net's site generator

A kpp program that writes kpp.net's website as static files: stage 1 of kpp's
[docs/library-registry.md](https://github.com/kovarex/kpp/blob/master/docs/library-registry.md),
"The website and the library provider in kpp". It runs on Windows today; NFS's Apache serves what it
writes. It uses the official libraries, which come with kpp (its `libraries\`, where `use("json")` finds
them): [markdown](https://github.com/kovarex/kpp/blob/master/libraries/markdown/README.md),
[html](https://github.com/kovarex/kpp/blob/master/libraries/html/README.md),
[json](https://github.com/kovarex/kpp/blob/master/libraries/json/README.md) and
[url](https://github.com/kovarex/kpp/blob/master/libraries/url/README.md).

`--repository` is a clone of [kpp](https://github.com/kovarex/kpp) (C:\kpp here): its documents and
libraries become the site's pages.

```
cd site
kpp --release
build\release\kppsite.exe --repository C:\kpp --out C:\kpp-sandbox\site --commit 86c29dc --registry <copy of kpp.net/registry>
```

It writes into `--out`:

| Path | What |
|---|---|
| `index.html` | the front page: the repository's `readme.md` (in any letter case) as a page, as GitHub shows it under kpp's files, then the list of documents and the libraries |
| `docs/**.html`, `libraries/<name>/README.html` | every `.md` under the `--pages` directories (`docs` and `libraries` when none is given), as a page |
| `libraries/index.html` | every library: the repository's `libraries/` and the registry's index, with its latest release and its README's first paragraph; a search box filters the table in the browser |
| `libraries/<name>.html` | a library's releases (newest first, with the archive, tree hash and yank reason) and its README |
| `libraries/search.json` | the list as JSON (`name`, `version`, `summary`), for a search that needs more than the table |
| `style.css`, `libraries/search.js` | the one stylesheet, and the table filter |

**For kpp.net,** `--registry-cgi`: there the list of the libraries (`libraries/index.html`, `search.json`) and the
page of each library in kpp.net's store are registry.cgi's, made from the store when they are asked for
([../registry/README.md](../registry/README.md), "Library pages"). kppsite writes instead `libraries/kpp.json`, the
repository's libraries, which come with kpp, for registry.cgi's list (`{"libraries": [{"name", "summary", "page"}]}`,
the summary its README's first paragraph, the page relative to `libraries/`), and a page for each of them,
`libraries/<name>.html`, that says it comes with kpp, then its README. `--registry-cgi` takes no `--registry`.

**Links.** Markdown links between documents become links between their pages (`design.md#x` to
`design.html#x`), and a link to the readme goes to the front page (`../readme.md#planned` to
`../index.html#planned`). A link to a file that is not a page goes to its source on `--source-url`
(GitHub's mirror by default; `blob/master/` for a file, `tree/master/` for a directory). A link to
a file that does not exist, a link that is not a URL, and a link to an anchor that the target page
has no heading for are **warnings** (printed, counted; the page keeps the link as written). Errors
(a missing directory, a repository with no readme.md at its root, an index file that is not JSON, one
whose name differs from its file's) stop the run with exit code 1. Headings get GitHub's ids, so
anchors written for GitHub work.

**The registry.** `--registry DIR` is a copy of the store's directory (kpp's
[kppnet/registry/layout.md](https://github.com/kovarex/kpp/blob/master/kppnet/registry/layout.md)):
kppsite reads `DIR/index/<name>.json`.
Archive links point at `--registry-url` (https://kpp.net/registry/). The site's library pages live
under `libraries/`, apart from `registry/`, the store kpp downloads from. Without `--registry`
every library shows as not published.

**On kpp.net:** CI runs kppsite over kpp's repository at the kpp release it builds with, with
`--registry-cgi`, and packs the pages with registry.cgi and registry/public/ (the .htaccess that sends
the library list and the store's libraries' pages to registry.cgi) into kpp.net's release, which
kpp-deploy.sh installs (../RUNBOOK.md, step 7).

**Not done here:** dates (the standard library has no date formatting yet; it is asked of thread C),
a page per release.

## Tests

`kpp --test` in this directory: relative links, titles, summaries, the release table, a whole run
over `fixture/repository` (a readme.md and a document that link to each other: the front page, its
links, and the warning for a heading the readme does not have), and a run with `--registry-cgi`
(kpp.json, the pages of kpp's own libraries, no list).
CI ([../.github/workflows/ci.yml](../.github/workflows/ci.yml)) also builds kppsite and runs it over
kpp's repository with `fixture/registry` (two libraries, one release yanked) as the registry, and checks
that it writes the fixture's pages, on Linux and on Windows; and it runs the tests on FreeBSD 14.3.

Measured: the repository's 48 Markdown files and 7 libraries in 0.23 s, debug build, one run.
