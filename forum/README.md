# forum: kpp.net's forum

`forum.cgi` is the forum at https://kpp.net/forum/: categories of boards, topics of posts written in Markdown, and
moderators, as a much simplified phpBB. It is a kpp CGI program (the `http` library's `httpCgi`), which NFS's Apache
runs for each request as the web server's user, like registry.cgi beside it. Its data are in a MariaDB database (the
`mariadb` library); who is signed in comes from kpp.net's accounts, which registry.cgi keeps
([../registry/README.md](../registry/README.md), "Accounts").

## The pages

| Path | What |
|---|---|
| `/forum/` | the categories and their boards, each with its topics, posts and last post; a board with posts you have not read is marked |
| `/forum/b/ID` | a board's topics, 25 a page: sticky ones first, then by their last post; new posts marked |
| `/forum/b/ID/new` | a new topic: a title and the first post |
| `/forum/t/ID` | a topic's posts, 20 a page, in order; a reply form at the end; `/forum/t/ID/unread` goes to the first post you have not read |
| `/forum/t/ID/reply` | a reply; `?quote=POST` starts it with that post quoted |
| `/forum/p/ID` | a post, on its topic's page; `/edit`, `/report` and `/delete` under it |
| `/forum/u/NAME` | an account's posts |
| `/forum/search?q=WORDS` | MariaDB's full-text search of titles and posts, the best 50 |
| `/forum/feed.atom` | the latest 30 posts, as an Atom feed |
| `/forum/moderate` | for moderators: the posts that wait for approval, the open reports and the moderators' log |

Everyone reads; posting needs an account. A post is Markdown (CommonMark with tables) with a preview before it is
sent. A topic you post in is one you follow: a reply in it mails you once, and no more until you read the topic
again; its page has a button to stop following. "Mark everything read" on the index page does what it says; an
account that is new to the forum starts with everything read.

## Accounts

There is no sign-in of the forum's own. A browser signed in at https://kpp.net/registry.cgi/account (an emailed code,
no password) has the cookie `session` for the whole site, and the forum reads the session's file in the accounts'
`sessions/` (`name`, `expires`, `form`), and an account's email for its mails from `maintainers/NAME.json`. Its sign-in
links name the page they come from (`/registry.cgi/account?return=/forum/...`), where the account page sends the
browser back; signing out there signs out of the forum too. The forum keeps what it needs of an account in its own
table, `forum_user`: whether they are a moderator or banned, how many of their posts were approved, what they read.

## Who may do what

- **A new account's posts** wait for a moderator's approval, at most 3 at a time, until one of them is approved; from
  then on its posts appear at once. A post that waits shows to its writer and the moderators only.
- **Everyone signed in** posts at most every 15 seconds, edits their own posts while the topic is open (the post then
  says when it was edited), quotes, and reports a post to the moderators with a reason.
- **Moderators** lock, unlock, stick, unstick, move and delete topics, approve and delete posts, edit any post, ban
  and unban accounts (a banned account reads but no longer posts) and close reports; each of these is a line in the
  moderators' log. A locked topic takes replies from moderators only, and on a locked board (Announcements) only
  moderators start topics. Deleted topics and posts stay in the database, hidden.

## What keeps it safe

- **Posts** are Markdown in kpp's markdown library's safe mode: raw HTML is shown as text, and only relative, http,
  https and mailto links are links, with `rel="nofollow ugc"`. Every other value goes into the pages through the html
  library's templates, which escape it for where it is (text, attribute, URL).
- **Forms** are refused when the browser says they come from another site's page (`Origin`) and when they lack the
  session's form token, which registry.cgi made with the session.
- **Every page** has a Content Security Policy that allows no script at all (`default-src 'none'`), and
  `X-Frame-Options: DENY`, `X-Content-Type-Options: nosniff`, `Referrer-Policy: same-origin` and
  `Cache-Control: no-store`.
- **SQL** gets values through the mariadb library's quoting only, and ids only as numbers.
- **Mail** goes out with `sendmail -t -i -f forum@kpp.net`, at most 30 mails an hour for the whole forum: NFS's email
  bank refills one message a minute for all of kpp.net, registry.cgi's sign-in codes included. A mail that fails is a
  line in the error log; the post stands. A request body over 1,000,000 bytes is refused (413).

## The configuration

forum.cgi reads `/home/protected/forum-config.json` (or the file `KPP_FORUM_CONFIG` names), which holds the database's
password: the site's user owns it, the group `web` reads it, nobody else (mode 640). What it leaves out keeps the
value below.

```json
{
  "database": {"host": "<the process's DSN>", "port": 3306, "user": "forum", "password": "<its password>", "name": "forum"},
  "accounts": "/home/protected/registry",
  "site": "https://kpp.net",
  "base": "/forum",
  "signIn": "/registry.cgi/account",
  "sendmail": "/usr/bin/sendmail",
  "mailFrom": "forum@kpp.net",
  "mailsPerHour": 30,
  "secondsBetweenPosts": 15
}
```

The database user has all privileges on the forum's database, and authenticates with `mysql_native_password`, the
one way the mariadb library has (MariaDB's default for a user made with a password). The tables are
[migrations/](migrations/), which kpp's kpp-deploy.sh applies with `--migrate`, as the user its own defaults file
names (the same one, on kpp.net): a change to the database is a new file there, numbered after the last, never an
edit of one that ran.

## The admin's commands

They run over SSH, as the site's own user, with the same configuration:

| Command | What it does |
|---|---|
| `forum.cgi check` | connects to the database, counts the boards, and looks for kpp.net's sessions and sendmail; ends with `check: ALL PASSED` |
| `forum.cgi boards` | the categories' boards, with their ids |
| `forum.cgi moderator NAME [--remove]` | makes the account a moderator, or no longer |
| `forum.cgi category NAME [--position N]` | a new category |
| `forum.cgi board CATEGORY NAME DESCRIPTION [--position N] [--locked]` | a new board in the category (its id); a locked one's topics are started by moderators only |

The first migration makes the categories kpp and Other, with the boards Announcements (locked), General, Help,
Libraries, Ideas and Off topic.

## Building and testing

- `kpp --test` here runs its 31 tests ([src/ForumTests.kpp](src/ForumTests.kpp)): titles, Markdown, mail headers
  (RFC 2047 for anything not ASCII), sessions and the configuration without a database; then, when
  `MARIADB_TEST_PORT` names a MariaDB server on 127.0.0.1, the pages, each test in a database of its own
  (`<MARIADB_TEST_DATABASE>_<test>`, made afresh from migrations/, then dropped): posting, approval, mails, preview,
  forms from other sites, pace, editing, moderation, reports, unread marks, search, the feed, pages of topics,
  quotes, scripts in posts and the admin's commands. The user (`MARIADB_TEST_USER`, `MARIADB_TEST_PASSWORD`) makes
  and drops those databases: `GRANT ALL ON ``forum\_test\_%``.* TO ...` for `MARIADB_TEST_DATABASE=forum_test`. Without
  the variable, the page tests say they were skipped.
- `kpp --release` builds forum.cgi. kpp.net's is a static FreeBSD 14.3 program, `kpp --target freebsd --release` with
  kpp's Windows package, which carries FreeBSD's sysroot. CI builds it from every master that passes and publishes it
  beside registry.cgi in the release kpp-net-<run>, as kpp-net-forum.tar.gz, which kpp's kpp-deploy.sh installs on
  kpp.net ([../RUNBOOK.md](../RUNBOOK.md), step 9).
- [try/run.sh](try/run.sh) puts the forum on your own computer, to try it before kpp.net has it: forum.cgi and
  registry.cgi under an Apache and a MariaDB server of their own, run as you and listening on 127.0.0.1 only.
  `try/run.sh build [KPP]` builds them, `try/run.sh start` sets the site up the first time and prints its address
  (http://localhost:8445/forum/); its mails are kept, not sent, and its page /mail/ shows them, so any email address
  signs in. `try/run.sh moderator NAME` makes an account a moderator, `stop` stops it and `reset` deletes its data. It
  needs Apache 2.4, MariaDB's server and client, curl and python3 (Arch: `pacman -S apache mariadb curl python`).
- [e2e/run.sh](e2e/run.sh) `KPP`, as root on Linux, with the `MARIADB_TEST_*` variables, runs forum.cgi and
  registry.cgi under an Apache that is set up as NFS's (the CGI programs run as the web server's user, the admin's
  commands as another user of its group, the configuration of mode 640): three accounts sign in on registry.cgi's
  pages with codes from a stand-in sendmail, start a topic, reply, wait for approval, get a mail, lock, sign out,
  search and read the feed (6 s).
