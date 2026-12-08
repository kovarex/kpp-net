# registry: kpp.net's registry service

`registry.cgi` takes the releases that maintainers send with `kpp publish --registry https://kpp.net/registry/` and,
once the code it mails their publisher confirms each, writes them into the store, which https://kpp.net/registry/
serves as static files, laid out as kpp's
[kppnet/registry/layout.md](https://github.com/kovarex/kpp/blob/master/kppnet/registry/layout.md) says. It is a kpp
CGI program (the `http` library's `httpCgi`): NFS's Apache runs it for each request, as the web server's user. Builds
read the store's files directly; only publishing, the accounts and the library pages go through the program.

## A publish

`kpp publish` sends one `multipart/form-data` POST to https://kpp.net/registry.cgi/publish, which the store's
`index/config.json` names: `release`, the release's fields as JSON; `archive`, its zip; `signature`, the OpenSSH
signature of its name, version, revision and tree hash (layout.md, "Publishing"). Before it writes anything,
registry.cgi checks:

- **the signature:** an SSHSIG over the release's text in the namespace `kpp-release`, by an Ed25519 key. kpp checks
  it itself, since a CGI program of kpp's starts no ssh-keygen: SHA-512 ([src/Sha512.kpp](src/Sha512.kpp)), Ed25519
  after TweetNaCl with RFC 8032's checks (a canonical point and an S below the group's order,
  [src/Ed25519.kpp](src/Ed25519.kpp)) and OpenSSH's format ([src/SshSignature.kpp](src/SshSignature.kpp));
- **who signed it:** the key is a maintainer's (the accounts' `maintainers/NAME.json`), and the maintainer maintains
  the library (`names/LIBRARY.json`). A new name is its first publisher's, unless no library may take it: kpp's, the
  standard library's, the configuration's, the game's and the words of the language;
- **the release's fields,** as kpp publish writes them ([src/RegistryRelease.kpp](src/RegistryRelease.kpp)): a
  registry name, a version of three numbers and a revision, the tree hash, an SPDX licence, https:// URLs, the
  dependencies, options and targets, a port's upstream and converter;
- **the archive** ([src/RegistryZip.kpp](src/RegistryZip.kpp)): a zip of stored files, as kpp publish writes it, at
  most 65,535 of them and 64 MiB, each one's CRC right and its local header what the central directory says; no
  symbolic links or encryption; paths in UTF-8 that stay inside the directory on every platform (no `/` at the
  start, no `.` or `..` part, no `\`, `:` or control character) and no two that differ only in letter case; a
  build.kpp and a licence file at its top, no name that starts with a dot, no build/, libraries/, build.kpp.user or
  build.lock, no prebuilt binary; and its files hash to the release's tree;
- **the order:** the release comes after the library's last one, and a new revision keeps every option of its
  version's last revision, unless the release says `breaking`.

Then, under the accounts' `lock` (a directory; one that a killed request left is taken over after ten minutes), it
keeps the release back in the accounts' `pending/NAME/` and mails a code to the account whose key signed it
("Confirming a release"). The answer is text: 200 and `kpp.net keeps zlib 1.3.2#2 (sha256-tree:...) back until kovarex
confirms it with the code kpp.net mailed to kovarex's address: type it on
https://kpp.net/registry.cgi/account/confirm?name=zlib within 7 days`, with the header `Kpp-Publish: pending`, or 400,
403, 405, 409, 413, 429 or 500 and `error: ` with the reason, which kpp publish prints.

Once confirmed, the release goes into the store, checked again (the library's maintainers, its order and the key
may have changed while it waited): the archive, its manifest and its signature under `archives/HH/HEX` (once), the
library's `index/NAME.json`, a new name's `names/NAME.json` and a line of `log/YYYY-MM.jsonl`, and the answer is
`published zlib 1.3.2#2 (sha256-tree:...) by kovarex`, with `, who owns the name now` for a new name.

Not built yet: yanks, owner changes and removals (`kpp yank`, `kpp owner`), the check of exported names
(`kpp --exports`), and kpp publish asking for the code itself.

## Confirming a release

A key alone publishes nothing: a release waits until the code kpp.net mails to the account whose key signed it
confirms it, and a library's first release also waits for an admin to approve its name.

- **The code:** 8 digits, mailed when the release arrives, with its name, version, tree hash and the key and
  computer that signed it. `POST .../publish/confirm` with `name` and `code` (kpp publish's request, once it asks for
  the code) or the page the mail links to, https://kpp.net/registry.cgi/account/confirm?name=NAME, takes it; the code
  alone proves the mail, so the page needs no sign-in. Signed in, the account page lists the account's releases that
  wait, each with a field for its code, and removes one. Five wrong codes remove the release, and one not confirmed
  within 7 days is removed; kpp publish sends it again. kpp.net mails an account at most 30 codes for releases an
  hour, and sends at most 60 mails an hour in all, sign-in codes included (`limits.json`).
- **One release of a library waits at a time:** its publisher's next one replaces it (the earlier code stops
  working), and another maintainer's is refused until it is published or removed.
- **A new name:** the first release of a library waits for an admin too (an admin's own new name needs no other).
  Confirmed by its publisher, it is mailed to the admins; an admin approves or refuses it on the account page or
  over SSH (`registry.cgi approve NAME`, `refuse NAME`), and its publisher is mailed what became of it. Approved
  before the code comes, it is published by the code.
- **When it goes into the store,** the key that signed it must still be its publisher's (removing a key from the
  account page ends what it signed), the publisher must still maintain the library, and the release must still come
  after the library's last one; a release that fails these is removed.

The accounts' log has a line for each release sent, confirmed, approved, published and removed (and why).

## Accounts

A maintainer is an account: a name, an email address that kpp.net keeps private and sends sign-in codes to, and the
public keys of the computers they publish from (the accounts' `maintainers/NAME.json`, each key with its computer's name
and when it came). There are no passwords: a code emailed to the address signs in, and an address no account has makes
one, under a name its owner chooses, which kpp.net shows for them on the forum and on the libraries they publish.

- **On the site,** https://kpp.net/registry.cgi/account: the address, then the code, then, for a new address, the
  name. Signed in, the page lists the account's keys and libraries, removes a key and signs out. A session lasts 30
  days: its cookie `session` (`Path=/; HttpOnly; Secure; SameSite=Lax`) holds 32 random bytes that only the browser
  keeps, and the accounts' `sessions/HASH.json` (HASH: the hex SHA-256 of the cookie's value) holds `name`, `expires`
  (seconds since 1970) and `form`, the token that the page's forms carry. kpp.net's other programs, the forum, read the
  same file. `?return=/PATH` goes back to that page of kpp.net once signed in: one leading `/`, not `//` or `/\`,
  printable ASCII.
- **In kpp login** (kpp's side is not built yet): `POST .../login/code` with `email` sends a code; `POST
  .../login/key` with `email`, `code`, `key` (the computer's public key line), `computer` (its name) and, for a new
  address, `name` adds the key to the account, and kpp publish signs with it from then on.

A code is 8 digits from the system's secure generator, mailed with `sendmail -t -i -f registry@kpp.net` (on NFS, a
site's mail goes out only through its sendmail) and kept as its SHA-256 in `codes/`: it works once, for 15 minutes, five
wrong tries end it, and a new one replaces it. kpp.net sends an address at most 5 codes an hour, 30 seconds apart, a
network address 10 and everyone together 60 (`limits.json`). The pages refuse a form posted from another site's page
(its `Origin`) and a key's removal or a sign-out without the session's form token. The accounts' `log/YYYY-MM.jsonl`,
which the web does not serve, has a line for each new account, key added and key removed.

## Library pages

https://kpp.net/libraries/ lists every library, and each library of the store has a page there, which registry.cgi
makes from the store when it is asked for, so that no page is behind the store. The site's
[public/libraries/.htaccess](public/libraries/.htaccess), which kpp.net's release installs, sends those paths to it
(mod_rewrite), and registry.cgi reads the path asked for from `REQUEST_URI`; https://kpp.net/registry.cgi/libraries/...
answers the same.

- **The list,** `/libraries/` and `/libraries/index.html`: kpp's own libraries, which come with kpp and which kppsite
  lists in the site's `libraries/kpp.json` ([../site/README.md](../site/README.md), `--registry-cgi`), and the
  store's, by name, each with its newest release that is not yanked and its summary; a search box filters it.
  `/libraries/search.json` is the list as JSON: each library's `name`, `version`, `summary` and `page`.
- **A library's page,** `/libraries/NAME.html`, from its index file: what its newest release that is not yanked says
  (the summary, the `project.use` line, the licence, homepage, repository, authors, upstream, platforms, the libraries
  it uses and its scope), its maintainers (the accounts' `names/`), every release, newest first (when, by whom, the
  lowest kpp, the archive and its size, the tree hash, why it was yanked), that release's options, and the README at
  the root of its archive. The README is its publisher's Markdown, written with the markdown library's `safe` (raw
  HTML as the text it is, links only to http, https and mailto URLs and relative ones) and its links
  `rel="nofollow"`; a relative link goes to that file in the release's repository, `REPOSITORY/blob/HEAD/PATH`
  (GitHub's form), and without a repository nowhere.
- kpp's own libraries' pages are kppsite's files there, `libraries/NAME.html`, which the .htaccess leaves alone
  (`registry.cgi/libraries/NAME.html` sends a browser to one). Any other name is a page that says there is none (404).
- The pages may be kept for a minute (`Cache-Control: public, max-age=60`, as the index's), and they run no script but
  the site's own (`Content-Security-Policy`).
- A library of kpp.net takes no name of kpp's own (kpp.json's): its publish is refused (403).

Measured with e2e/run.sh's Apache and registry.cgi's release build, 5 requests each over HTTPS from the same machine:
the list 5 to 8 ms, zlib's page 10 to 15 ms (it reads the 671 KB archive for the README), minizip's 8 to 9 ms, and a
file of the store, served by Apache alone, 4 ms.

## The admin's commands

They run over SSH, as the site's own user:

| Command | What it does |
|---|---|
| `registry.cgi init` | makes what is missing: the store's `index/`, `archives/` and `log/`, its `index/config.json` and `.htaccess` (layout.md's), and the accounts' `maintainers/` and `names/` |
| `registry.cgi maintainer NAME --email EMAIL [--key "ssh-ed25519 AAAA..."] [--admin]` | adds a maintainer, or a key to one: a maintainer has a key for each computer they publish from; one without a key signs in with a code to the email, and kpp login adds their computers' keys |
| `registry.cgi show NAME` | a maintainer and their keys' fingerprints, or a library's maintainers |
| `registry.cgi pending` | the releases that wait, each with what it waits for: its publisher's code, an admin's approval of its new name |
| `registry.cgi approve NAME` | approves the new name a release waits with: published now if its publisher confirmed it, else once they do; mails its publisher |
| `registry.cgi refuse NAME` | removes the release a new name waits with, and mails its publisher |

The store is `/home/public/registry`, which the web serves, and the accounts are `/home/protected/registry`, which
scripts reach and the web does not; `KPP_REGISTRY_STORE` and `KPP_REGISTRY_ACCOUNTS` name other directories, and
`KPP_REGISTRY_LIBRARIES` another than `/home/public/libraries`, where the library pages read kpp.json. `init`
writes `https://kpp.net/registry/archives/` and `https://kpp.net/registry.cgi/publish` into config.json
(`KPP_REGISTRY_ARCHIVES_URL` and `KPP_REGISTRY_PUBLISH_URL` name others). The account pages take forms from
`https://kpp.net` (`KPP_REGISTRY_SITE`) and mail with `/usr/bin/sendmail` (`KPP_REGISTRY_SENDMAIL`) from
`registry@kpp.net` (`KPP_REGISTRY_MAIL_FROM`). registry.cgi runs as the web server's user and
the admin's commands as the site's, so both directories belong to the web server's group and are group-writable, and
registry.cgi writes with umask 002, so that what it writes stays the admin's to change ([RUNBOOK.md](../RUNBOOK.md),
step 7). NFS's storage gives a new file its maker's group, where FreeBSD's own file systems give it its directory's, so
registry.cgi gives each directory and file it makes the group of the directory it is in, where it is in that group, as
both users are in the web server's (chown, src/RegistryFiles.kpp);
e2e/run.sh sets its directories up without Linux's setgid bit, as NFS's are.

## Building and testing

- `kpp --test` here runs its 49 tests ([src/RegistryTests.kpp](src/RegistryTests.kpp)): SHA-512 and Ed25519 against
  RFC 8032's vectors and Python's (fixture/vectors.py prints them), the OpenSSH signatures of fixture/signatures/
  (fixture/make.sh makes them, with keys it deletes after), the zip reader against damaged archives, the release's
  fields, and whole publishes into a temporary store, confirmed with their codes and approved, which must be byte for
  byte the store that `kpp publish --store` wrote for the same releases (fixture/store/), and what a release that
  waits goes through (codes, admins, the pages, what ends it, the mail's limits), the library pages of such a store
  and a README written safely; and the accounts
  ([src/RegistryAccountTests.kpp](src/RegistryAccountTests.kpp)): kpp login's requests and the account pages, with the
  mail kept in an outbox and a clock that the tests move.
- `kpp --release` builds registry.cgi, with kpp 0.2.2294 or later (build.kpp's `minimumKpp`: the markdown library's
  `safe`). kpp.net's is a static FreeBSD 14.3 program, `kpp --target freebsd --release`
  with kpp's Windows package, which carries FreeBSD's sysroot. CI builds it from every master that passes and
  publishes it as the release kpp-net-<run>, which kpp's kpp-deploy.sh installs on kpp.net
  ([RUNBOOK.md](../RUNBOOK.md), step 7).
- [e2e/run.sh](e2e/run.sh) `KPP ZLIB MINIZIP`, as root on Linux, runs registry.cgi under an Apache that is set up as
  NFS's: the CGI program runs as the web server's user and the admin's commands as another user of its group. kpp
  publish sends the zlib and minizip ports to it over HTTPS, each confirmed with the code its mail holds, minizip a
  new name that the admin approves with `registry.cgi approve`; then come the refusals, the library pages through the
  site's .htaccess (kppsite's files beside them stay files), a program built from the registry, kpp update to a new
  revision, a build into an empty cache and one with the server stopped (11 s). It needs kpp 0.2.2294 or later, as the
  build does.
