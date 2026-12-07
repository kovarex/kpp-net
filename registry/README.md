# registry: kpp.net's registry service

`registry.cgi` takes the releases that maintainers send with `kpp publish --registry https://kpp.net/registry/` and
writes them into the store, which https://kpp.net/registry/ serves as static files, laid out as kpp's
[kppnet/registry/layout.md](https://github.com/kovarex/kpp/blob/master/kppnet/registry/layout.md) says. It is a kpp
CGI program (the `http` library's `httpCgi`): NFS's Apache runs it for each request, as the web server's user. Builds
read the store's files directly; only publishing goes through the program.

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
writes the archive, its manifest and its signature under `archives/HH/HEX` (once), the library's `index/NAME.json`, a
new name's `names/NAME.json` and a line of `log/YYYY-MM.jsonl`. The answer is text: 200 and `published zlib 1.3.2#1
(sha256-tree:...) by kovarex, who owns the name now`, or 400, 403, 405, 409, 413 or 500 and `error: ` with the
reason, which kpp publish prints.

Not built yet: yanks, owner changes and removals (`kpp yank`, `kpp owner`), and the check of exported names
(`kpp --exports`).

## The admin's commands

They run over SSH, as the site's own user:

| Command | What it does |
|---|---|
| `registry.cgi init` | makes what is missing: the store's `index/`, `archives/` and `log/`, its `index/config.json` and `.htaccess` (layout.md's), and the accounts' `maintainers/` and `names/` |
| `registry.cgi maintainer NAME --email EMAIL --key "ssh-ed25519 AAAA..." [--admin]` | adds a maintainer, or a key to one: a maintainer has a key for each computer they publish from |
| `registry.cgi show NAME` | a maintainer and their keys' fingerprints, or a library's maintainers |

The store is `/home/public/registry`, which the web serves, and the accounts are `/home/protected/registry`, which
scripts reach and the web does not; `KPP_REGISTRY_STORE` and `KPP_REGISTRY_ACCOUNTS` name other directories. `init`
writes `https://kpp.net/registry/archives/` and `https://kpp.net/registry.cgi/publish` into config.json
(`KPP_REGISTRY_ARCHIVES_URL` and `KPP_REGISTRY_PUBLISH_URL` name others). registry.cgi runs as the web server's user and
the admin's commands as the site's, so both directories belong to the web server's group and are group-writable, and
registry.cgi writes with umask 002, so that what it writes stays the admin's to change ([RUNBOOK.md](../RUNBOOK.md),
step 7).

## Building and testing

- `kpp --test` here runs its 29 tests ([src/RegistryTests.kpp](src/RegistryTests.kpp)): SHA-512 and Ed25519 against
  RFC 8032's vectors and Python's (fixture/vectors.py prints them), the OpenSSH signatures of fixture/signatures/
  (fixture/make.sh makes them, with keys it deletes after), the zip reader against damaged archives, the release's
  fields, and whole publishes into a temporary store, which must be byte for byte the store that `kpp publish
  --store` wrote for the same releases (fixture/store/).
- `kpp --release` builds registry.cgi. kpp.net's is a static FreeBSD 14.3 program, `kpp --target freebsd --release`
  with kpp's Windows package, which carries FreeBSD's sysroot. CI builds it from every master that passes and
  publishes it as the release kpp-net-<run>, which kpp's kpp-deploy.sh installs on kpp.net
  ([RUNBOOK.md](../RUNBOOK.md), step 7).
- [e2e/run.sh](e2e/run.sh) `KPP ZLIB MINIZIP`, as root on Linux, runs registry.cgi under an Apache that is set up as
  NFS's: the CGI program runs as the web server's user and the admin's commands as another user of its group. kpp
  publish sends the zlib and minizip ports to it over HTTPS; then come the refusals, a program built from the
  registry, kpp update to a new revision, a build into an empty cache and one with the server stopped (12 s). It
  needs kpp 0.2.2260 or later, which publishes over HTTPS.
