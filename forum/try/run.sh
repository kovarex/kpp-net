#!/bin/sh
# A test forum on your own computer, to try the forum before kpp.net has it: forum.cgi and registry.cgi under an
# Apache and a MariaDB server of their own, both run as you and listening on 127.0.0.1 only, so nothing of it is
# public. The site is set up as kpp.net's is (forum.cgi beside registry.cgi, kpp.net's accounts, the forum's
# configuration and database), with one difference: its mails (sign-in codes, reply notices) are not sent but kept,
# and the page /mail/ shows them.
#
# usage: forum/try/run.sh build [KPP]   builds forum.cgi and registry.cgi with KPP (kpp on the PATH by default)
#        forum/try/run.sh start         sets the site up the first time, starts MariaDB and Apache and installs what
#                                       build made; again after a build, the new one is what the site runs
#        forum/try/run.sh moderator NAME [--remove]   makes the account NAME a moderator, or no longer
#        forum/try/run.sh stop          stops MariaDB and Apache; the site's data stay for the next start
#        forum/try/run.sh reset         stops them and deletes the site's data
#   On Linux, as yourself (not root), with Apache 2.4 (Arch: apache; Debian, Ubuntu: apache2), MariaDB's server and
#   client (Arch: mariadb; Debian, Ubuntu: mariadb-server and mariadb-client), curl and python3. The site's data are in
#   FORUM_TRY_DIR (~/.local/share/kpp-forum-try); Apache listens on FORUM_TRY_PORT (8445), MariaDB on
#   FORUM_TRY_DATABASE_PORT (3317).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
forum=$(dirname "$here")
registry=$(dirname "$forum")/registry
site=$(dirname "$forum")/site
dir=${FORUM_TRY_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/kpp-forum-try}
port=${FORUM_TRY_PORT:-8445}
database_port=${FORUM_TRY_DATABASE_PORT:-3317}
url=http://localhost:$port
user=$(id -un)
export NO_PROXY="localhost,127.0.0.1${NO_PROXY:+,$NO_PROXY}"
export no_proxy="localhost,127.0.0.1${no_proxy:+,$no_proxy}"

usage()
{
  awk '/^# usage:/ { shown = 1 } shown && !/^#/ { exit } shown { print substr($0, 3) }' "$0" >&2
  exit 2
}

fail()
{
  echo "try: $*" >&2
  exit 1
}

say()
{
  echo "try: $*"
}

# first NAME...: the first of these programs that is installed, on the PATH or in /usr/sbin.
first()
{
  for name in "$@"; do
    for found in "$(command -v "$name" 2>/dev/null || true)" "/usr/sbin/$name"; do
      if [ -n "$found" ] && [ -x "$found" ]; then
        echo "$found"
        return 0
      fi
    done
  done
  return 1
}

# needs WHAT: what to install, for this system.
needs()
{
  if command -v pacman >/dev/null 2>&1; then
    fail "$1 is not installed. What the test forum needs: sudo pacman -S --needed apache mariadb curl python"
  elif command -v apt-get >/dev/null 2>&1; then
    fail "$1 is not installed. What the test forum needs: sudo apt-get install apache2 mariadb-server mariadb-client curl python3"
  fi
  fail "$1 is not installed. The test forum needs Apache 2.4, MariaDB's server and client, curl and python3."
}

tools()
{
  httpd=$(first httpd apache2) || needs Apache
  mariadbd=$(first mariadbd mysqld) || needs "MariaDB's server"
  install_db=$(first mariadb-install-db mysql_install_db) || needs "MariaDB's server"
  client=$(first mariadb mysql) || needs "MariaDB's client"
  command -v curl >/dev/null 2>&1 || needs curl
  command -v python3 >/dev/null 2>&1 || needs python3
}

# running FILE WORD: FILE names a process that is running and has WORD in its command line.
running()
{
  [ -f "$1" ] || return 1
  pid=$(cat "$1")
  [ -n "$pid" ] && [ -r "/proc/$pid/cmdline" ] && tr '\0' ' ' <"/proc/$pid/cmdline" | grep -q -F -- "$2"
}

apache_running() { running "$dir/apache/httpd.pid" "$dir/apache/httpd.conf"; }
mariadb_running() { running "$dir/mariadb/mariadb.pid" "$dir/mariadb/data"; }
sql() { "$client" --no-defaults --socket="$dir/mariadb/mariadb.sock" -u "$user" "$@"; }

# replace FROM TO: TO becomes a copy of FROM as a whole, so a request that runs the old one keeps it.
replace()
{
  cp "$1" "$2.new"
  mv -f "$2.new" "$2"
}

# module NAME: Apache's LoadModule line for mod_NAME, unless the server has it built in.
module()
{
  if printf '%s\n' "$builtin" | grep -q -x -E "[[:space:]]*mod_$1\.c"; then
    return 0
  fi
  [ -f "$modules/mod_$1.so" ] || fail "Apache has no mod_$1 ($modules/mod_$1.so)"
  echo "LoadModule $1_module $modules/mod_$1.so"
}

build()
{
  kpp=${1:-$(command -v kpp || true)}
  [ -n "$kpp" ] || fail "kpp is not on the PATH: forum/try/run.sh build KPP"
  (cd "$forum" && "$kpp" --no-server --release) || fail "forum.cgi's build failed"
  (cd "$registry" && "$kpp" --no-server --release) || fail "registry.cgi's build failed"
  say "built forum.cgi and registry.cgi; forum/try/run.sh start puts them on the test site"
}

# The site's files: what build made, the forum's own files, kpp.net's stylesheet (from kppsite's source), a front
# page, the stand-in sendmail and the page that shows what it kept.
files()
{
  [ -x "$forum/build/release/forum" ] || fail "forum.cgi is not built yet: forum/try/run.sh build [KPP]"
  [ -x "$registry/build/release/registry" ] || fail "registry.cgi is not built yet: forum/try/run.sh build [KPP]"
  mkdir -p "$dir/public/forum" "$dir/public/mail" "$dir/protected" "$dir/mail" "$dir/mariadb" "$dir/apache"
  touch "$dir/.kpp-forum-try"
  replace "$forum/build/release/forum" "$dir/public/forum.cgi"
  replace "$registry/build/release/registry" "$dir/public/registry.cgi"
  cp "$forum/public/forum/forum.css" "$forum/public/forum/.htaccess" "$dir/public/forum/"
  awk '/^const char\* siteStyle = R"\(/ { shown = 1; sub(/^const char\* siteStyle = R"\(/, "") }
       shown && index($0, ")\";") { sub(/\)";.*$/, ""); print; exit }
       shown { print }' "$site/src/Site.kpp" >"$dir/public/style.css"
  [ -s "$dir/public/style.css" ] || say "kppsite's stylesheet was not found in site/src/Site.kpp: the pages go unstyled"
  cat >"$dir/public/index.html" <<'EOF'
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>kpp.net's forum, on this computer</title>
<link rel="stylesheet" href="/style.css">
</head>
<body>
<h1>kpp.net's forum, on this computer</h1>
<ul>
<li><a href="/forum/">The forum</a></li>
<li><a href="/registry.cgi/account">Your account</a>: sign in with any email address, sign out</li>
<li><a href="/mail/">The mails</a> the site would have sent: sign-in codes, reply notices</li>
</ul>
<p>forum/try/run.sh in kpp-net set this up. It listens on this computer only.</p>
</body>
</html>
EOF
  cat >"$dir/sendmail" <<EOF
#!/bin/sh
# The test forum's sendmail (forum/try/run.sh): it keeps each mail in $dir/mail, which /mail/ shows.
exec cat >"$dir/mail/\$(date +%Y%m%d-%H%M%S)-\$\$.txt"
EOF
  chmod 755 "$dir/sendmail"
  cat >"$dir/public/mail/index.cgi" <<'EOF'
#!/bin/sh
# The test forum's mails, the newest first (forum/try/run.sh): what the site would have sent.
printf 'Content-Type: text/plain; charset=utf-8\r\nCache-Control: no-store\r\n\r\n'
cd "$(dirname "$SCRIPT_FILENAME")/../../mail" || exit 0
shown=0
for mail in $(ls -r); do
  [ $shown -lt 20 ] || break
  shown=$((shown + 1))
  echo "======== $mail"
  cat "$mail"
  echo
done
[ $shown -gt 0 ] || echo "No mails yet. A sign-in code or a reply's notice shows here."
EOF
  chmod 755 "$dir/public/mail/index.cgi"
}

database()
{
  if [ ! -d "$dir/mariadb/data" ]; then
    say "a MariaDB server of its own, in $dir/mariadb"
    "$install_db" --no-defaults --datadir="$dir/mariadb/data" --basedir="$(dirname "$(dirname "$mariadbd")")" \
      --auth-root-authentication-method=socket --auth-root-socket-user="$user" --skip-test-db \
      >"$dir/mariadb/install.log" 2>&1 || fail "mariadb-install-db failed: $(tail -n 20 "$dir/mariadb/install.log")"
  fi
  if ! mariadb_running; then
    setsid "$mariadbd" --no-defaults --datadir="$dir/mariadb/data" --socket="$dir/mariadb/mariadb.sock" \
      --pid-file="$dir/mariadb/mariadb.pid" --log-error="$dir/mariadb/error.log" --bind-address=127.0.0.1 \
      --port="$database_port" --skip-name-resolve </dev/null >/dev/null 2>&1 &
    for i in $(seq 150); do
      if sql -e "SELECT 1" >/dev/null 2>&1; then
        break
      fi
      sleep 0.2
    done
  fi
  sql -e "SELECT 1" >/dev/null 2>&1 || fail "MariaDB did not start: $(tail -n 20 "$dir/mariadb/error.log" 2>/dev/null)"
  if [ ! -f "$dir/database-password" ]; then
    (umask 077 && od -A n -t x1 -N 16 /dev/urandom | tr -d ' \n' >"$dir/database-password")
    sql <<EOF
CREATE DATABASE forum CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER 'forum'@'127.0.0.1' IDENTIFIED VIA mysql_native_password USING PASSWORD('$(cat "$dir/database-password")');
GRANT ALL ON forum.* TO 'forum'@'127.0.0.1';
EOF
  fi
  touch "$dir/migrations-applied"
  for migration in "$forum"/migrations/*.sql; do
    name=$(basename "$migration")
    if ! grep -q -x -F "$name" "$dir/migrations-applied"; then
      sql forum <"$migration" || fail "the migration $name failed"
      echo "$name" >>"$dir/migrations-applied"
      say "applied the migration $name"
    fi
  done
}

accounts()
{
  if [ ! -d "$dir/protected/registry" ]; then
    mkdir "$dir/public/registry" "$dir/protected/registry"
    KPP_REGISTRY_STORE="$dir/public/registry" KPP_REGISTRY_ACCOUNTS="$dir/protected/registry" \
      "$dir/public/registry.cgi" init >"$dir/init.log" 2>&1 || fail "registry.cgi init failed: $(cat "$dir/init.log")"
  fi
  python3 -I - "$dir" "$url" "$database_port" <<'EOF'
import json, os, sys
dir, site, port = sys.argv[1:]
password = open(os.path.join(dir, "database-password")).read().strip()
os.umask(0o077)
with open(os.path.join(dir, "protected", "forum-config.json"), "w") as out:
    json.dump({"database": {"host": "127.0.0.1", "port": int(port), "user": "forum", "password": password, "name": "forum"},
               "accounts": os.path.join(dir, "protected", "registry"), "site": site,
               "sendmail": os.path.join(dir, "sendmail"), "mailFrom": "forum@kpp.net"}, out, indent=2)
EOF
}

web()
{
  builtin=$("$httpd" -l)
  modules=
  for candidate in /usr/lib/httpd/modules /usr/lib64/httpd/modules /usr/lib/apache2/modules; do
    if [ -z "$modules" ] && [ -f "$candidate/mod_cgid.so" ]; then
      modules=$candidate
    fi
  done
  [ -n "$modules" ] || fail "Apache's modules (mod_cgid.so) are in none of /usr/lib/httpd/modules, /usr/lib/apache2/modules"
  loads=$(
    printf '%s\n' "$builtin" | grep -q -x -E '[[:space:]]*(event|prefork|worker)\.c' || module mpm_event
    for name in unixd log_config authz_core mime dir cgid env rewrite; do
      module "$name"
    done
  )
  types=
  for candidate in /etc/httpd/conf/mime.types /etc/mime.types /etc/apache2/mime.types; do
    if [ -z "$types" ] && [ -f "$candidate" ]; then
      types="TypesConfig $candidate"
    fi
  done
  cat >"$dir/apache/httpd.conf" <<EOF
# The test forum's Apache (forum/try/run.sh writes this file at each start).
ServerRoot "$dir/apache"
ServerName localhost
Listen 127.0.0.1:$port
PidFile "$dir/apache/httpd.pid"
DefaultRuntimeDir "$dir/apache"
ScriptSock "$dir/apache/cgid.sock"
ErrorLog "$dir/apache/error.log"
LogFormat "%t %r %>s %b" short
CustomLog "$dir/apache/access.log" short
$loads
$types
AddType text/css .css
DocumentRoot "$dir/public"
<Directory />
  AllowOverride None
  Require all denied
</Directory>
<Directory "$dir/public">
  Options ExecCGI FollowSymLinks
  AddHandler cgi-script .cgi
  DirectoryIndex index.html index.cgi
  AllowOverride All
  Require all granted
</Directory>
SetEnv KPP_FORUM_CONFIG "$dir/protected/forum-config.json"
SetEnv KPP_REGISTRY_STORE "$dir/public/registry"
SetEnv KPP_REGISTRY_ACCOUNTS "$dir/protected/registry"
SetEnv KPP_REGISTRY_SITE $url
SetEnv KPP_REGISTRY_SENDMAIL "$dir/sendmail"
EOF
  if apache_running; then
    "$httpd" -f "$dir/apache/httpd.conf" -k graceful
  else
    "$httpd" -f "$dir/apache/httpd.conf" -k start || fail "Apache did not start: $(tail -n 20 "$dir/apache/error.log" 2>/dev/null)"
  fi
  for i in $(seq 50); do
    if curl -s -o /dev/null "$url/forum/forum.css"; then
      break
    fi
    sleep 0.2
  done
}

start()
{
  [ "$(id -u)" != 0 ] || fail "run it as yourself, not as root: Apache and MariaDB run as the user who starts them"
  tools
  files
  database
  accounts
  KPP_FORUM_CONFIG="$dir/protected/forum-config.json" "$dir/public/forum.cgi" check >"$dir/check.log" 2>&1 ||
    fail "forum.cgi check failed: $(cat "$dir/check.log")"
  web
  answer=$(curl -s -o /dev/null -w '%{http_code}' "$url/forum/" || true)
  [ "$answer" = 200 ] || fail "$url/forum/ answered $answer: $(tail -n 20 "$dir/apache/error.log" 2>/dev/null)"
  say "the forum is at $url/forum/ (localhost, not 127.0.0.1: its forms check where they come from)"
  say "sign in with any email address: the code is on $url/mail/, nothing is sent"
  say "make your account a moderator: forum/try/run.sh moderator NAME"
  say "stop it: forum/try/run.sh stop; its data stay in $dir"
}

stop()
{
  if apache_running; then
    kill "$(cat "$dir/apache/httpd.pid")"
  fi
  if mariadb_running; then
    kill "$(cat "$dir/mariadb/mariadb.pid")"
  fi
  for i in $(seq 150); do
    if ! apache_running && ! mariadb_running; then
      say "stopped"
      return 0
    fi
    sleep 0.2
  done
  fail "Apache or MariaDB did not stop in 30 s"
}

[ $# -ge 1 ] || usage
command=$1
shift
case $command in
  build)
    [ $# -le 1 ] || usage
    build "$@"
    ;;
  start)
    [ $# -eq 0 ] || usage
    start
    ;;
  moderator)
    [ $# -ge 1 ] || usage
    [ -f "$dir/protected/forum-config.json" ] || fail "the test site is not set up yet: forum/try/run.sh start"
    KPP_FORUM_CONFIG="$dir/protected/forum-config.json" "$dir/public/forum.cgi" moderator "$@"
    ;;
  stop)
    [ $# -eq 0 ] || usage
    stop
    ;;
  reset)
    [ $# -eq 0 ] || usage
    if [ ! -d "$dir" ]; then
      say "there is no test site in $dir"
      exit 0
    fi
    [ -f "$dir/.kpp-forum-try" ] || fail "$dir is not a test forum's (it has no .kpp-forum-try): delete it yourself"
    stop
    rm -rf "$dir"
    say "deleted $dir"
    ;;
  *)
    usage
    ;;
esac
