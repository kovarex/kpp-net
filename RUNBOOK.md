# kpp.net runbook (NearlyFreeSpeech.NET)

These steps are for a person at a keyboard. Steps marked **(kovarex)** need his NFS account,
GitHub account or keys. Nothing here has been run, and no Claude thread may run these steps.

Order matters: GitHub stays the place everyone pushes to until step 5. Placeholders are in angle
brackets: `<host>` is the SSH host NFS's panel shows for the site, as in
`ssh.<host>.nearlyfreespeech.net`, and step 7 has your email and your public key.
The design is in kpp's
[docs/library-registry.md](https://github.com/kovarex/kpp/blob/master/docs/library-registry.md), "Hosting on kpp.net".

**No thread connects to kpp.net** (SSH, uploads, CI publishing) until kovarex says go.

## Next, for kovarex
1. **The SSH host and the system**:
   - Log in with `ssh kpp_kovarex@ssh.<host>.nearlyfreespeech.net` and tell the coordinator the
     host name.
   - Run step 2's line, which starts with `uname -a` for the FreeBSD version.
   - Check that CGI works on the Generic server type. Put this as `/home/public/cgi-test.cgi`,
     run `chmod 755 /home/public/cgi-test.cgi`, open https://kpp.net/cgi-test.cgi (it should show
     the `uname` line), then delete it:
     ```sh
     #!/bin/sh
     printf 'Content-Type: text/plain\r\n\r\n'
     uname -a
     ```
2. **The library registry**: step 7 below. kpp's deploy script fetched once, registry.cgi installed
   with it from kpp-net's latest release, its two directories set up, you added as its admin with
   your key, then zlib's and minizip's first releases published with that key, and kpp.net's SPF
   record for the accounts' mail. Publishing needs kpp 0.2.2260 or later, which publishes over HTTPS
   (`kpp --help` shows `kpp publish (--registry URL | --store DIR)`).
3. **CI's key for publishing**: step 8 below. It sets the secret `KPP_NET_SSH_KEY` and the
   variables `KPP_NET_SSH` (`kpp_kovarex@ssh.<host>.nearlyfreespeech.net`) and
   `KPP_NET_KNOWN_HOSTS`. CI publishes kpp's packages and the SDL3 mirror from then on.
4. **The site's pages** come with registry.cgi in kpp-net's release (kppsite's pages of kpp's
   repository), so step 7's `sh /home/protected/kpp-deploy.sh` puts them into `/home/public/`, beside
   `registry/`.
5. **The forum**: step 9 below, after step 7. A MariaDB database for it, its configuration, and the
   same kpp-deploy.sh with the forum's values installs forum.cgi at https://kpp.net/forum/.

Then steps 3 to 6 (repositories, mirror, the switch of pushes, backups), when the coordinator
schedules them.

## 1. The site (kovarex) — done 2026-11-01
- The site `kpp` exists, with server type **Apache 2.4 Generic** (static files, CGI, and daemons
  with proxies; no PHP).
- Its aliases are `kpp.net` and `www.kpp.net`.
- The SSH login is `kpp_kovarex`.
- https://kpp.net serves over TLS (2026-12-07: HTTP/2, 403 while the web root is empty). Still to
  check: that your Ed25519 key is in the member keychain (Profile > SSH keys).

## 2. What the realm has (kovarex, over SSH)
```sh
uname -a; freebsd-version; which git clang cc rsync sqlite3; git --version; clang --version
```
Write the output into kpp's docs/library-registry.md ("What NFS offers"): the FreeBSD version, and
whether git and clang are there. Send NFS support the questions in [README.md](README.md),
item 4, and record the answers in the same place.

## 3. Bare repositories on kpp.net (kovarex, over SSH)
```sh
mkdir -p /home/private/git
cd /home/private/git
git init --bare --initial-branch=master kpp.git
```
`libraries/<name>.git` comes only when a library leaves `kpp.git` (kpp's docs/library-registry.md,
"Git"). factorio-in-kpp is **not** put
on kpp.net: it stays private on GitHub (kovarex, 2026-11-01).

From PC-PRACOVNA, fill it from the current GitHub repository (all branches and tags):
```sh
git -C C:/kpp push --mirror kpp_kovarex@ssh.<host>.nearlyfreespeech.net:/home/private/git/kpp.git
```
`/home/private` is not served on the web. Run `git ls-remote` against it and check that master is
the same commit as on GitHub.

## 4. Mirroring to GitHub (kovarex)
**Option A, if NFS allows outbound SSH from the site** (README.md, question 2):
1. On kpp.net: `ssh-keygen -t ed25519 -f /home/private/.ssh/github-mirror -N ""`. Add the
   `.pub` as a **deploy key with write access** on each GitHub repository (Settings > Deploy keys).
2. Install [git/post-receive](git/post-receive) as `hooks/post-receive` (made executable) in each
   bare repository, and set each repository's mirror URL:
   `git --git-dir=/home/private/git/kpp.git config kpp.mirror git@github.com:kovarex/kpp.git`.
3. Test it: push a throwaway branch to kpp.net, see it appear on GitHub, then delete it on
   kpp.net and see it disappear there.
4. On GitHub, each repository > Settings > Rules > New branch ruleset, targeting all branches:
   "Restrict updates" and "Restrict deletions", with the deploy key as the only bypass actor. From
   then on, nobody can push or merge on GitHub; everything goes through kpp.net.

**Option B, otherwise:** each clone gets two push URLs, kpp.net first:
```sh
git -C C:/kpp remote set-url --push origin kpp_kovarex@ssh.<host>.nearlyfreespeech.net:/home/private/git/kpp.git
git -C C:/kpp remote set-url --add --push origin git@github.com:kovarex/kpp.git
```
Then `git push` updates both. The fetch URL stays on GitHub, where pull requests arrive. There is no
ruleset; the merge button is left alone by convention.

## 5. Switch the pushes (kovarex and the coordinator)
1. The coordinator pauses all pushes for the switch, which takes about ten minutes.
2. Option A: in every clone of kpp (C:\kpp; factorio-in-kpp's clones stay as they are), run
   `git remote set-url --push origin <kpp.net URL>`. Worktrees share their clone's remote.
   Option B: the two commands in step 4 for each clone.
3. If the threads push with their own key, which needs NFS's answer to question 1, add that key to
   the keychain too.
4. One test push from a thread. Check that it lands on kpp.net and on GitHub.
5. The coordinator lifts the pause. CI keeps running on GitHub Actions, triggered by the mirror's
   pushes.

## 6. Backups (kovarex)
1. On PC-PRACOVNA: run `ssh-keygen -t ed25519 -f %USERPROFILE%\.ssh\kppnet-backup` and add the
   `.pub` to the keychain.
2. Create a scheduled task, daily at 05:00:
   `powershell -NoProfile -ExecutionPolicy Bypass -File C:\kpp-net\backup\pull-backup.ps1 -SshTarget kpp_kovarex@ssh.<host>.nearlyfreespeech.net -Destination D:\backup\kpp.net`
   (C:\kpp-net is a clone of this repository.) Point the destination at a disk that is itself
   backed up. A second copy elsewhere (Wube's NAS, cloud storage) is cheap insurance.
3. Run it once by hand and check that it ends with "backup ... done".

## 7. The library registry (kovarex)
`registry.cgi` takes the releases that `kpp publish` sends and writes them into the store, which
https://kpp.net/registry/ serves as static files ([registry/README.md](registry/README.md)). This
step needs step 1's checks (SSH works, CGI runs), https://kpp.net served over TLS (NFS manages a
site's TLS by itself since 2024; otherwise the site panel's "Enable Automatic TLS"), and, on the
computer you publish from, kpp 0.2.2260 or later, which publishes over HTTPS (`kpp --version` names
the version; `kpp --help` shows `kpp publish (--registry URL | --store DIR)`).

Nothing is built on kpp.net: kpp does not run on FreeBSD, it only builds for it. kpp-net's CI builds
registry.cgi for FreeBSD 14.3 from every master that passes, packs it with the site's pages (kppsite's,
of kpp's repository at the release CI builds with), installs that in a FreeBSD VM with kpp's deploy
script, and publishes it as the GitHub release `kpp-net-<run>` (`kpp-net-site.tar.gz`).
kpp's [tools/deploy/kpp-deploy.sh](https://github.com/kovarex/kpp/blob/master/tools/deploy/kpp-deploy.sh),
run by hand on kpp.net, installs it, as on gorating.com (kpp's docs/build.md, "Deploying a kpp web
app").

1. **The deploy script**, once, over SSH (`ssh kpp_kovarex@ssh.<host>.nearlyfreespeech.net`):
   ```sh
   freebsd-version
   fetch -o /home/protected/kpp-deploy.sh https://raw.githubusercontent.com/kovarex/kpp/master/tools/deploy/kpp-deploy.sh
   fetch -o /home/protected/kpp-deploy.conf https://raw.githubusercontent.com/kovarex/kpp-net/master/deploy/kpp-deploy.conf
   sh /home/protected/kpp-deploy.sh --status
   ```
   - `freebsd-version` must say 14 or later, since registry.cgi is built for 14.3. With 13, stop
     here and tell the coordinator.
   - [deploy/kpp-deploy.conf](deploy/kpp-deploy.conf) is kpp.net's values, which kpp-deploy.sh
     reads from beside itself: kpp-net's releases, `/home/public/registry.cgi`, no database and no
     configuration file.
   - `--status` must say `installed: none` and `migrations: none (kpp-net has no database)`.
     Anything else means an older kpp-deploy.sh: fetch it again.
2. **Install registry.cgi**:
   ```sh
   sh /home/protected/kpp-deploy.sh
   ```
   It downloads kpp-net's latest release and its SHA-256 from GitHub, checks it, puts
   `/home/public/registry.cgi` in place with mode 755, runs it once as the web server would
   (`/registry.cgi` must answer 200), and ends with `deploy: done: kpp-net-<run>`. A failure says
   what to do and leaves the site as it was.
3. **Set it up**, once:
   ```sh
   mkdir /home/public/registry /home/protected/registry
   chgrp web /home/public/registry /home/protected/registry
   chmod 775 /home/public/registry /home/protected/registry
   /home/public/registry.cgi init
   /home/public/registry.cgi maintainer kovarex --email <your email> --key "<your public key>" --admin
   /home/public/registry.cgi show kovarex
   ```
   - registry.cgi runs as NFS's user `web`, so the two directories belong to the group `web`, which
     you are in, and are group-writable, as
     [NFS's FAQ](https://faq.nearlyfreespeech.net/section/programming/writingfiles) has it for what
     the web server writes; registry.cgi writes with umask 002, so that what it writes stays yours to
     change. NFS's storage gives a new file its maker's group, not its directory's, so registry.cgi
     gives each directory and file it makes, `init`'s included, the group of the directory it is in.
     `/home/public/registry` is the store,
     which the web serves; `/home/protected/registry` holds the accounts (the maintainers, who
     maintains each name, the lock), which the web does not serve.
   - `init` makes the store's `index/`, `archives/` and `log/`, its `index/config.json` (which names
     https://kpp.net/registry.cgi/publish) and its `.htaccess` (kpp's
     [kppnet/registry/layout.md](https://github.com/kovarex/kpp/blob/master/kppnet/registry/layout.md)),
     and the accounts' `maintainers/` and `names/`.
   - `<your public key>` is the whole line of `~/.ssh/id_ed25519.pub` on the computer you publish
     from (`%USERPROFILE%\.ssh\id_ed25519.pub` on Windows; `ssh-keygen -t ed25519` makes the pair if
     there is none), since kpp publish signs with `~/.ssh/id_ed25519` (or `--key FILE`). For another
     computer you publish from,
     `/home/public/registry.cgi maintainer kovarex --key "<its public key>"` adds its key. Your email
     stays in the accounts, which are not served. `--admin` marks kpp.net's admin, who approves a new
     library's name (step 7.7), and whom yanks and owner changes will need.
4. **Check what the web serves**:
   - https://kpp.net/registry.cgi says "kpp.net's registry: kpp publish sends ...".
   - `curl -sI https://kpp.net/registry/index/config.json` answers 200 with
     `Cache-Control: public, max-age=60`. A 500 means NFS's Apache refuses the `.htaccess`'s `<If>`
     or `Header` lines: tell the coordinator.
   - https://kpp.net/registry/archives/ answers 403 (no listing).
5. **The first releases**, on the computer whose key step 3 added: zlib's and minizip's first
   revisions, whose trees the game's build.lock names. In a folder of your choice:
   ```
   git clone https://github.com/kovarex/kpp-zlib
   git clone https://github.com/kovarex/kpp-minizip
   cd kpp-zlib
   git checkout 4234738
   kpp publish --registry https://kpp.net/registry/
   git checkout master
   cd ../kpp-minizip
   git checkout 879bba9
   kpp publish --registry https://kpp.net/registry/
   git checkout master
   ```
   kpp publish builds the library and runs its tests before it signs and sends anything (a failure
   there sends nothing: tell the coordinator). Each ends with
   `kpp: https://kpp.net/registry/: kpp.net keeps zlib 1.3.2#1 (sha256-tree:00aefe13...) back until kovarex confirms it ...`:
   kpp.net mails you a code for it, and the page the mail links to
   (https://kpp.net/registry.cgi/account/confirm?name=zlib) publishes it with the code:
   `published zlib 1.3.2#1 (sha256-tree:00aefe13...) by kovarex, who owns the name now`. Confirm
   zlib before you publish minizip, whose zlib comes from kpp.net. https://kpp.net/registry/index/zlib.json
   then lists the release, and the month's log (https://kpp.net/registry/log/YYYY-MM.jsonl) has a
   line for each. Tell the coordinator when both are published.
6. **The accounts' mail.** registry.cgi mails sign-in codes from `registry@kpp.net` through NFS's
   `/usr/bin/sendmail`, the one way a site's mail goes out
   ([NFS's FAQ](https://faq.nearlyfreespeech.net/section/email/sendemail#sendemail)). So that they
   arrive, and not in spam folders, kpp.net's SPF record (its TXT record that starts with `v=spf1`,
   where kpp.net's DNS is kept) names NFS's servers for mail from member sites: add
   `include:sites.nearlyfreespeech.net` beside what your own mail's host has there, as in
   `v=spf1 include:<your mail host's> include:sites.nearlyfreespeech.net ~all`
   ([NFS's FAQ](https://faq.nearlyfreespeech.net/section/email/spfsender#spfsender); not
   `include:nearlyfreespeech.net`). Then sign in at https://kpp.net/registry.cgi/account with your
   email: the code comes from registry@kpp.net, and the page lists your keys. Bounces go to
   registry@kpp.net, so an alias of it at your mail's host shows them.
7. **New names, from then on.** A maintainer's release waits until the code kpp.net mails them
   confirms it, and a library's first release by a maintainer who is no admin also waits for an
   admin to approve its name. kpp.net mails you when one does, once its publisher confirmed it.
   Approve or refuse it on https://kpp.net/registry.cgi/account (signed in), or over SSH, in
   `/home/public`: `./registry.cgi pending` lists what waits, `./registry.cgi approve NAME` publishes
   it, `./registry.cgi refuse NAME` removes it; either way its publisher is mailed.

## 8. CI's access to kpp.net (kovarex)
kpp's CI writes kpp's packages to `registry/kpp/` with kpp's
`tools/release/publish.ps1`, over OpenSSH (its ci.yml; its docs/build.md, "Continuous integration").
Without these settings it skips kpp.net and says so.
1. On PC-PRACOVNA, make a key for CI only, without a passphrase:
   `ssh-keygen -t ed25519 -f kppnet-ci -N "" -C ci@kpp.net`.
2. Add `kppnet-ci.pub` to NFS's member keychain.
3. Read the server's host key line:
   `ssh-keyscan -t ed25519 ssh.<host>.nearlyfreespeech.net`.
   Check its fingerprint (`ssh-keygen -lf`) against what your own first `ssh` login showed.
4. On GitHub, kovarex/kpp > Settings > Secrets and variables > Actions, set:
   - the **secret** `KPP_NET_SSH_KEY`: the whole text of `kppnet-ci` (the private key);
   - the **variable** `KPP_NET_SSH`: `kpp_kovarex@ssh.<host>.nearlyfreespeech.net`;
   - the **variable** `KPP_NET_KNOWN_HOSTS`: the line from step 3.

   Then delete the local copy of `kppnet-ci`.
5. Check: run ci on master by hand (Actions > ci > Run workflow). Its log says it published to
   kpp.net, and https://kpp.net/registry/kpp/latest.json names the run's version. (CI no longer
   mirrors the SDL3 zip: actions/cache keeps it, 2026-11-08.)

## 9. The forum (kovarex)
`forum.cgi` is the forum at https://kpp.net/forum/ ([forum/README.md](forum/README.md)): its data in a
MariaDB database, its accounts kpp.net's, which registry.cgi keeps, so step 7 comes first. kpp-net's
release carries it beside registry.cgi, as `kpp-net-forum.tar.gz`, and the same kpp-deploy.sh installs
it with the forum's values, [deploy/kpp-deploy-forum.conf](deploy/kpp-deploy-forum.conf).

1. **A database.** In NFS's member panel, a MariaDB process (Databases): one you have, such as
   gorating's, serves the forum too, since a process serves all its member's sites; a new one costs
   $0.01 a day beyond the first. Its page names its DSN, the host name the sites connect to. Over SSH,
   `mysql -h <DSN> -u <the process's admin user> -p`, then:
   ```sql
   CREATE DATABASE forum CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
   CREATE USER 'forum'@'%' IDENTIFIED BY '<a new password>';
   GRANT ALL ON forum.* TO 'forum'@'%';
   ```
   A user made with a password authenticates with `mysql_native_password`, the one way kpp's mariadb
   library has.
2. **The configuration**, with an editor (`nano`), so that the password stays out of the shell's
   history. `/home/protected/forum-config.json`, which forum.cgi reads:
   ```json
   {"database": {"host": "<DSN>", "user": "forum", "password": "<the password>", "name": "forum"}}
   ```
   and `/home/protected/deploy-forum/my.cnf`, with which kpp-deploy.sh applies the database's
   migrations (`mkdir /home/protected/deploy-forum` first):
   ```
   [client]
   host=<DSN>
   user=forum
   password=<the password>
   [mysql]
   database=forum
   ```
   Then:
   ```sh
   chgrp web /home/protected/forum-config.json
   chmod 640 /home/protected/forum-config.json
   chmod 600 /home/protected/deploy-forum/my.cnf
   ```
   forum.cgi runs as the user `web`, so the group `web` reads its configuration, and nobody else.
   The rest of the configuration is kpp.net's by default (forum/README.md, "The configuration").
3. **Install it**:
   ```sh
   fetch -o /home/protected/kpp-deploy-forum.conf https://raw.githubusercontent.com/kovarex/kpp-net/master/deploy/kpp-deploy-forum.conf
   DEPLOY_CONF=/home/protected/kpp-deploy-forum.conf sh /home/protected/kpp-deploy.sh --mark-applied
   DEPLOY_CONF=/home/protected/kpp-deploy-forum.conf sh /home/protected/kpp-deploy.sh --migrate
   ```
   - `--mark-applied` alone makes the table in which kpp-deploy.sh records the migrations it ran, and
     says `recorded` nothing.
   - `--migrate` downloads kpp-net's latest release's `kpp-net-forum.tar.gz`, checks its SHA-256,
     makes the forum's tables (`migration 0001-forum.sql applied`), puts `/home/public/forum.cgi` and
     `/home/public/forum/` (its stylesheet and the `.htaccess` that sends every other path under
     /forum/ to forum.cgi) in place, runs `/forum/` as the web server would (`smoke test /forum/:
     200`) and ends with `deploy: done: kpp-net-<run>`.
4. **Check it and make yourself a moderator**:
   ```sh
   /home/public/forum.cgi check
   /home/public/forum.cgi moderator kovarex
   ```
   `check` ends with `check: ALL PASSED`; a `FAIL` line says what is missing. Then open
   https://kpp.net/forum/, sign in from its link (the account of step 7), and start the first topic
   in Announcements, which only moderators can.
5. **The forum's mail** comes from `forum@kpp.net` through NFS's sendmail: step 7.6's SPF record
   covers it. Bounces go to forum@kpp.net, so an alias of it at your mail's host shows them.

A new version of the forum: `DEPLOY_CONF=/home/protected/kpp-deploy-forum.conf sh
/home/protected/kpp-deploy.sh` (with `--migrate` when it says a migration waits; back up the database
first), as for registry.cgi below.

## Running it
- **A new version:** every master of this repository that passes CI becomes the release
  `kpp-net-<run>`. Over SSH, `sh /home/protected/kpp-deploy.sh` installs the latest one, and
  `sh /home/protected/kpp-deploy.sh kpp-net-<run>` an older one. It renames the new registry.cgi over
  the old one in one step, so no request runs a half-copied program, and puts the old one back by
  itself when the new one fails its smoke test. `--status` names the installed release, and
  `--rollback` puts the one before it back. A deploy never touches the store or the accounts.
- **A new kpp-deploy.sh:** when kpp's tools/deploy changes, fetch it again as in step 7.
- **Without GitHub:** `sh /home/protected/kpp-deploy.sh --from FILE` installs a package built
  elsewhere, with `FILE.sha256` beside it, as ci.yml's package job makes it.
- **Realm upgrades:** NFS's "late" setting upgrades about every six months. Before switching, run
  the site's kpp programs (stage 2 on) against the upcoming realm, unless they are statically
  linked.
- **Leaving NFS:** the repositories are plain bare git repositories (and every clone has them), and
  the registry and site are files. Copy them to the new host with rsync, then move the DNS.
