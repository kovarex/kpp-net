# kpp-net: kpp.net on NearlyFreeSpeech.NET

kpp.net is [kpp](https://github.com/kovarex/kpp)'s web page and its library registry: a regular site (what kpp
is, its documents, a page for each library) and the endpoint of the libraries' API, which `kpp publish` sends
signed releases to and `kpp update` reads (kovarex, 2026-12-07: "not only the endpoint for the libraries
updating API but also a regular web page"). This repository holds what runs it: kppsite, the site generator in
kpp ([site/](site/README.md)), the registry's service, `registry.cgi`, which takes the releases `kpp publish`
sends ([registry/](registry/README.md); later a kpp HTTP daemon may serve the site too), the forum, `forum.cgi`
([forum/](forum/README.md)), the runbook for the hosting ([RUNBOOK.md](RUNBOOK.md)), the hook that mirrors
kpp.net's repositories to GitHub and the daily backup pull.

It was kpp's `kppnet/` directory until 2026-12-07 and moved here with its history: `git log` shows the commits
that changed these files there, whose messages name them as `kppnet/...` and say what else they changed in kpp.

The registry's store format stays in kpp, beside the client that reads and writes it (`kpp publish --store`,
`--registry`, `kpp update`):
[kppnet/registry/layout.md](https://github.com/kovarex/kpp/blob/master/kppnet/registry/layout.md) and its
reference tree hash, tree_hash.py. A change to the format starts there.

kovarex's decisions (2026-10-31):
- kpp.net is his, at NearlyFreeSpeech.NET (NFS), and it hosts the site.
- The canonical git repositories live on kpp.net, and GitHub is the mirror where pull requests and
  issues happen.
- The website and the library registry are written in kpp.
- (2026-12-03) kpp.net takes released packages of libraries from their maintainers, who sign them
  with their SSH keys (`registry.cgi`); a library needs no repository, and the game's converted
  libraries start as public repositories of his, one per library
  ([kpp's docs/library-registry.md](https://github.com/kovarex/kpp/blob/master/docs/library-registry.md),
  "The libraries the game uses, on kpp.net").
- (2026-12-07) kpp.net's service is a repository of its own, this one.

The design, with what NFS offers, is in
[kpp's docs/library-registry.md](https://github.com/kovarex/kpp/blob/master/docs/library-registry.md),
"Hosting on kpp.net". **Nothing here has been run against kpp.net.**

| Path | What |
|---|---|
| [RUNBOOK.md](RUNBOOK.md) | the steps, in order, with who does each |
| [deploy/kpp-deploy.conf](deploy/kpp-deploy.conf) | kpp.net's values for kpp's kpp-deploy.sh, which installs kpp-net's latest release on kpp.net: CI builds every master that passes into one |
| [deploy/kpp-deploy-forum.conf](deploy/kpp-deploy-forum.conf) | the forum's values for the same script, which installs the release's forum.cgi and its database's migrations |
| [git/post-receive](git/post-receive) | the hook on kpp.net that pushes every update to GitHub (if NFS allows outbound connections) |
| [backup/pull-backup.ps1](backup/pull-backup.ps1) | the daily pull of kpp.net's repositories and registry files to PC-PRACOVNA (NFS allows automated SSH for one backup a day) |
| [site/](site/README.md) | kppsite, the site generator in kpp: kpp's readme as the front page, docs and library pages as static files (stage 1) |
| [registry/](registry/README.md) | `registry.cgi`, the registry's service in kpp: maintainers' signed releases checked, confirmed with the code mailed to their publisher (a new name approved by an admin) and written into the store (stage 2); the accounts; and the admin's commands |
| [forum/](forum/README.md) | `forum.cgi`, kpp.net's forum in kpp: boards, topics and posts in Markdown, moderators, mails to followers, in MariaDB; kpp.net's accounts sign in |
| [registry/tree_hash.py](registry/tree_hash.py) | a copy of kpp's reference tree hash, with which the backup checks every archive; CI fails when it is not kpp's |

An earlier version of this directory held a self-hosted Forgejo kit for a rented VM. It was
dropped when the hosting moved to NFS (git history: fadded0..d232b14).

## Building and testing

kppsite, registry.cgi and forum.cgi build with kpp's latest release, which brings the official libraries they
use (json, markdown, html, url, http, sha256, base64, mariadb): `kpp --test` in [site/](site/README.md), in
[registry/](registry/README.md) and in [forum/](forum/README.md) runs their tests (the forum's pages with a
MariaDB server, forum/README.md). CI ([.github/workflows/ci.yml](.github/workflows/ci.yml))
runs on every push to master, every pull request and every night, with kpp's latest release (or the one a
run by hand names): on Linux and on Windows, the projects' tests (the forum's pages on Linux, against
MariaDB) and a run of kppsite over kpp's repository with the fixture registry, which must write the
fixture's library pages; their tests built for FreeBSD 14.3, NFS's system, then run in a FreeBSD VM, and
registry.cgi and forum.cgi built for it (the artifacts registry-cgi-freebsd and forum-cgi-freebsd), whose
packages the VM installs with kpp's deploy script, the forum's against MariaDB; on Linux,
registry/e2e/run.sh, registry.cgi under Apache with the zlib and minizip ports published to it over HTTPS
(kpp 0.2.2260 or later), and forum/e2e/run.sh, forum.cgi beside it with accounts that sign in on
registry.cgi's pages; kpp's code style; and the check that registry/tree_hash.py is kpp's. The nightly run
is what notices a kpp release that breaks them.

## What kovarex provides or does by hand
No thread can do these: they need his NFS account, his keys or his answers.
1. **The NFS site** for kpp.net: **created 2026-11-01**.
   - Name `kpp`, server type Apache 2.4 Generic (static files, CGI, daemons and proxies; no PHP).
   - Aliases `kpp.net` and `www.kpp.net`.
   - SSH login `kpp_kovarex@ssh.<host>.nearlyfreespeech.net`; the host is the one his panel shows.

   What he does next is the checklist at the top of [RUNBOOK.md](RUNBOOK.md), "Next, for kovarex".
2. **SSH keys**: his Ed25519 public key in the NFS member keychain. A separate key for the threads'
   pushes, if NFS allows those (question 1 below), one for the daily backup pull, and CI's key with
   the GitHub settings `KPP_NET_SSH_KEY` (secret), `KPP_NET_SSH` and `KPP_NET_KNOWN_HOSTS`
   (variables) (RUNBOOK.md step 8).
3. **The GitHub side**:
   - the mirror's deploy key with write access, for the hook;
   - a ruleset on each mirrored repository that lets only that deploy key update branches;
   - GitHub's wiki and projects turned off, with a description pointing to kpp.net.
4. **Questions for NFS support**, which only the account holder can ask:
   1. Agent sessions push to git many times a day with SSH keys. Is that allowed under the
      automated-access policy (backups at most daily, uploads under one file per five minutes)?
   2. May a site's git hook, or a daemon, open outbound SSH or HTTPS connections, to push the
      mirror to GitHub?
   3. What is the FreeBSD version of the current realm? Are `git` and `clang` on the SSH hosts?
   4. Is there a memory limit for a daemon?
   5. Is SQLite's file locking safe on the site's storage?
5. **Monthly cost**: about $5 to $9: membership up to $5, the site $1.50, and storage at $1 a GiB.
   Bandwidth is not billed at present.

## Licence

Apache License 2.0 with LLVM Exceptions, as kpp: [LICENSE](LICENSE).
