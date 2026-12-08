#!/bin/sh
# forum.cgi end to end, under an Apache set up as kpp.net's site on NearlyFreeSpeech.NET is (../README.md, "Setting
# it up"): forum.cgi in public/ beside registry.cgi, public/forum/ with the stylesheet and the .htaccess that sends
# every other path under /forum/ to forum.cgi, the configuration in protected/ (mode 640, group web) and kpp.net's
# accounts in protected/registry/ (registry.cgi init makes them), the CGIs run as the web server's user and the admin's
# commands as another user in that user's group. Three people sign in on registry.cgi's pages from the forum's sign-in
# link, with a code a stand-in sendmail keeps, and start a topic, reply, follow and moderate; the reply's mail goes to
# a second stand-in sendmail, the forum's.
#
# usage: e2e/run.sh KPP
#   As root on Linux (it adds the user kppadmin), with Debian's or Ubuntu's apache2, openssl, curl and a MariaDB client
#   (mariadb or mysql). KPP builds forum.cgi and registry.cgi. The database server is MARIADB_TEST_PORT's on
#   127.0.0.1, as the tests use it (MARIADB_TEST_USER, MARIADB_TEST_PASSWORD; the user makes the database
#   ${MARIADB_TEST_DATABASE}_e2e, forum_test_e2e by default). Apache listens on PORT (8444); KEEP=1 keeps the work
#   directory.
set -eu
if [ $# -ne 1 ] || [ -z "${MARIADB_TEST_PORT:-}" ]; then
  sed -n '10,15p' "$0" >&2
  exit 2
fi
kpp=$(realpath "$1")
here=$(cd "$(dirname "$0")" && pwd)
forum=$(dirname "$here")
registry=$(dirname "$forum")/registry
port=${PORT:-8444}
url=https://localhost:$port
web=www-data   # the web server's user (NFS: web)
admin=kppadmin # the site's own user, which runs the admin's commands (NFS: the SSH login)
work=$(mktemp -d /tmp/kpp-forum-e2e.XXXXXX)
chmod 755 "$work"
home=$work/home # NFS's /home
apache=$work/apache
mkdir "$apache" "$work/tls"
database=${MARIADB_TEST_DATABASE:-forum_test}_e2e
client=$(command -v mariadb || command -v mysql)
sql() { "$client" -h 127.0.0.1 -P "$MARIADB_TEST_PORT" -u "$MARIADB_TEST_USER" "-p$MARIADB_TEST_PASSWORD" "$@"; }

finish()
{
  status=$?
  if [ -f "$apache/httpd.pid" ]; then
    kill "$(cat "$apache/httpd.pid")" 2>/dev/null || true
  fi
  if [ $status -ne 0 ] && [ -f "$apache/error.log" ]; then
    echo "e2e: Apache's error log ends:" >&2
    tail -n 20 "$apache/error.log" >&2
  fi
  if [ "${KEEP:-}" = 1 ]; then
    echo "e2e: the work directory is $work"
  else
    rm -rf "$work"
  fi
}
trap finish EXIT

fail()
{
  echo "e2e: FAILED: $*" >&2
  exit 1
}

step()
{
  echo "e2e: $*"
}

# get STATUS PATH [CURL ARGUMENTS]: a request for $url/PATH answers STATUS; its body in $work/body, its headers in
# $work/headers.
get()
{
  want=$1
  path=$2
  shift 2
  got=$(curl -s -D "$work/headers" -o "$work/body" -w '%{http_code}' "$@" "$url/$path") || fail "curl $url/$path: exit $?"
  [ "$got" = "$want" ] || fail "$url/$path answered $got, not $want: $(head -c 600 "$work/body")"
}

# has TEXT FILE: FILE has TEXT.
has()
{
  grep -q -F -- "$1" "$2" || fail "$2 has no \"$1\": $(head -c 800 "$2")"
}

# location PATH: the last response redirected to PATH.
location()
{
  tr -d '\r' <"$work/headers" | grep -q -i -x -F "location: $1" || fail "no redirect to $1: $(cat "$work/headers")"
}

# signin NAME: NAME signs in as a browser does, from the sign-in link of the forum's new topic page: registry.cgi mails
# a code to NAME@example.invalid, which makes the account NAME and signs in, and the browser goes back to the forum.
# Their cookies in $work/NAME.cookies, their session's form token (from a page of the forum) in $work/NAME.form.
signin()
{
  back=/forum/b/2/new
  get 200 "registry.cgi/account?return=%2Fforum%2Fb%2F2%2Fnew"
  has "<input type=\"hidden\" name=\"return\" value=\"$back\">" "$work/body"
  get 200 registry.cgi/account/code -H "Origin: $url" --data-urlencode "email=$1@example.invalid" \
    --data-urlencode "return=$back"
  mail=$work/registry-mail/$(($(ls "$work/registry-mail" | wc -l) - 1)).txt
  has "To: $1@example.invalid" "$mail"
  code=$(sed -n 's/^Subject: kpp\.net code: \([0-9]\{4\}\) \([0-9]\{4\}\)$/\1\2/p' "$mail")
  [ -n "$code" ] || fail "the mail has no code: $(cat "$mail")"
  get 200 registry.cgi/account/verify -H "Origin: $url" --data-urlencode "email=$1@example.invalid" \
    --data-urlencode "code=$code" --data-urlencode "return=$back"
  has "<h1>A new account</h1>" "$work/body"
  get 303 registry.cgi/account/verify -H "Origin: $url" -c "$work/$1.cookies" --data-urlencode "email=$1@example.invalid" \
    --data-urlencode "code=$code" --data-urlencode "return=$back" --data-urlencode "name=$1"
  location "$back"
  get 200 "${back#/}" -b "$work/$1.cookies"
  has "<a href=\"/forum/u/$1\">$1</a>" "$work/body"
  sed -n 's/.*name="form" value="\([0-9a-f]\{64\}\)".*/\1/p' "$work/body" | head -n 1 >"$work/$1.form"
  [ -s "$work/$1.form" ] || fail "the forum's page has no form token: $(head -c 800 "$work/body")"
}

# post NAME STATUS PATH [CURL ARGUMENTS]: a form of NAME's, from a page of the site (--data-urlencode FIELD=VALUE...).
post()
{
  who=$1
  want=$2
  path=$3
  shift 3
  get "$want" "$path" -H "Origin: $url" -b "$work/$who.cookies" --data-urlencode "form=$(cat "$work/$who.form")" "$@"
}

step "the users and the site's directories, as NFS's"
if ! id "$admin" >/dev/null 2>&1; then
  useradd --no-create-home --shell /bin/sh "$admin"
fi
usermod -a -G "$web" "$admin"
mkdir -p "$home/public" "$home/protected"
chown "$admin:$admin" "$home/public" "$home/protected"
(cd "$forum" && "$kpp" --no-server --release >"$work/out" 2>&1) || fail "forum.cgi's build: $(cat "$work/out")"
(cd "$registry" && "$kpp" --no-server --release >"$work/out" 2>&1) || fail "registry.cgi's build: $(cat "$work/out")"
install -o "$admin" -g "$admin" -m 755 "$forum/build/release/forum" "$home/public/forum.cgi"
install -o "$admin" -g "$admin" -m 755 "$registry/build/release/registry" "$home/public/registry.cgi"
install -o "$admin" -g "$admin" -d "$home/public/forum"
install -o "$admin" -g "$admin" -m 644 "$forum/public/forum/forum.css" "$forum/public/forum/.htaccess" "$home/public/forum/"

step "kpp.net's accounts, as RUNBOOK.md sets registry.cgi up"
as_registry() { runuser -u "$admin" -- env KPP_REGISTRY_STORE="$home/public/registry" KPP_REGISTRY_ACCOUNTS="$home/protected/registry" "$@"; }
as_registry mkdir "$home/public/registry" "$home/protected/registry"
as_registry chgrp "$web" "$home/public/registry" "$home/protected/registry"
as_registry chmod 775 "$home/public/registry" "$home/protected/registry"
as_registry "$home/public/registry.cgi" init >"$work/out" || fail "registry.cgi init: $(cat "$work/out")"
# The stand-in sendmails, registry.cgi's and the forum's: each keeps its mails as N.txt in a directory of its own.
for who in registry forum; do
  mkdir "$work/$who-mail"
  chown "$web:$web" "$work/$who-mail"
  cat >"$work/$who-sendmail" <<EOF
#!/bin/sh
{ echo "arguments: \$*"; cat; } >"$work/$who-mail/\$(ls "$work/$who-mail" | wc -l).txt"
EOF
  chmod 755 "$work/$who-sendmail"
done

step "the database $database and the configuration"
sql -e "DROP DATABASE IF EXISTS $database; CREATE DATABASE $database CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci"
for migration in "$forum"/migrations/*.sql; do
  sql "$database" <"$migration" || fail "the migration $migration"
done
python3 -I - "$home/protected/forum-config.json" "$url" "$home/protected/registry" "$work/forum-sendmail" "$database" <<'EOF'
import json, os, sys
path, site, accounts, sendmail, database = sys.argv[1:]
json.dump({"database": {"host": "127.0.0.1", "port": int(os.environ["MARIADB_TEST_PORT"]), "user": os.environ["MARIADB_TEST_USER"],
                        "password": os.environ["MARIADB_TEST_PASSWORD"], "name": database},
           "accounts": accounts, "site": site, "sendmail": sendmail, "mailFrom": "forum@example.invalid"}, open(path, "w"))
EOF
chown "$admin:$web" "$home/protected/forum-config.json"
chmod 640 "$home/protected/forum-config.json"

step "the admin's commands"
as_admin() { runuser -u "$admin" -- env KPP_FORUM_CONFIG="$home/protected/forum-config.json" "$@"; }
as_admin "$home/public/forum.cgi" check >"$work/out" || fail "forum.cgi check: $(cat "$work/out")"
has "check: ALL PASSED" "$work/out"
as_admin "$home/public/forum.cgi" moderator mod >"$work/out"
has "mod is a moderator" "$work/out"
as_admin "$home/public/forum.cgi" boards >"$work/out"
has "board 2 in category 1 (kpp): General" "$work/out"

step "Apache on $url"
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -days 2 -subj /CN=localhost \
  -addext subjectAltName=DNS:localhost -keyout "$work/tls/key.pem" -out "$work/tls/cert.pem" 2>/dev/null
export CURL_CA_BUNDLE="$work/tls/cert.pem"
export NO_PROXY="localhost${NO_PROXY:+,$NO_PROXY}"
export no_proxy="localhost${no_proxy:+,$no_proxy}"
modules=/usr/lib/apache2/modules
cat >"$apache/httpd.conf" <<EOF
ServerRoot $apache
ServerName localhost
Listen 127.0.0.1:$port
PidFile $apache/httpd.pid
DefaultRuntimeDir $apache
ScriptSock $apache/cgid.sock
ErrorLog $apache/error.log
LogFormat "%r %>s %b" short
CustomLog $apache/access.log short
User $web
Group $web
LoadModule mpm_event_module $modules/mod_mpm_event.so
LoadModule authz_core_module $modules/mod_authz_core.so
LoadModule mime_module $modules/mod_mime.so
LoadModule dir_module $modules/mod_dir.so
LoadModule cgid_module $modules/mod_cgid.so
LoadModule env_module $modules/mod_env.so
LoadModule rewrite_module $modules/mod_rewrite.so
LoadModule ssl_module $modules/mod_ssl.so
TypesConfig /etc/mime.types
SSLEngine on
SSLCertificateFile $work/tls/cert.pem
SSLCertificateKeyFile $work/tls/key.pem
DocumentRoot $home/public
<Directory />
  AllowOverride None
  Require all denied
</Directory>
<Directory $home/public>
  Options Indexes ExecCGI FollowSymLinks
  AddHandler cgi-script .cgi
  AllowOverride All
  Require all granted
</Directory>
SetEnv KPP_FORUM_CONFIG $home/protected/forum-config.json
SetEnv KPP_REGISTRY_STORE $home/public/registry
SetEnv KPP_REGISTRY_ACCOUNTS $home/protected/registry
SetEnv KPP_REGISTRY_SITE $url
SetEnv KPP_REGISTRY_SENDMAIL $work/registry-sendmail
EOF
apache2 -f "$apache/httpd.conf" -k start
for i in $(seq 50); do
  if curl -s -o /dev/null "$url/forum/forum.css"; then
    break
  fi
  sleep 0.2
done

step "what visitors see"
get 200 forum/
has "<h1>kpp.net forum</h1>" "$work/body"
has '<a class="board" href="/forum/b/2">General</a>' "$work/body"
has '<a href="/registry.cgi/account?return=%2Fforum%2F">Sign in</a>' "$work/body"
grep -q -i "^content-security-policy: default-src 'none'" "$work/headers" || fail "no CSP: $(cat "$work/headers")"
get 301 forum
get 200 forum/forum.css
has ".forumbar" "$work/body"
grep -q -i '^content-type: text/css' "$work/headers" || fail "forum.css's headers: $(cat "$work/headers")"
get 200 forum/b/3
has "No topics yet." "$work/body"
get 404 forum/t/1
has "There is no such topic." "$work/body"
get 404 forum/nothing/here
get 303 forum/b/2/new
location "/registry.cgi/account?return=%2Fforum%2Fb%2F2%2Fnew"

step "alice, bob and mod sign in on registry.cgi's pages"
signin alice
signin bob
signin mod
mails=$(ls "$work/registry-mail" | wc -l)
[ "$mails" = 3 ] || fail "registry.cgi sent $mails mails, not 3"

step "alice and bob post, mod moderates"
sql "$database" -e "UPDATE forum_user SET approved_posts = 1 WHERE name = 'alice'"
post alice 303 forum/b/2/new --data-urlencode "title=Hello from Apache" --data-urlencode "body=The **first** post <b>here</b>."
location "/forum/t/1"
get 200 forum/t/1
has "<h1>Hello from Apache</h1>" "$work/body"
has "<p>The <strong>first</strong> post &lt;b&gt;here&lt;/b&gt;.</p>" "$work/body"
get 403 forum/b/2/new -H "Origin: https://elsewhere.invalid" -b "$work/alice.cookies" \
  --data-urlencode "form=$(cat "$work/alice.form")" --data-urlencode "title=x" --data-urlencode "body=y"
has "That form came from another site." "$work/body"
get 403 forum/b/2/new -b "$work/alice.cookies" --data-urlencode "form=$(cat "$work/bob.form")" --data-urlencode "title=x" \
  --data-urlencode "body=y"
has "That form is from an older page" "$work/body"
post bob 303 forum/t/1/reply --data-urlencode "body=A reply from a new account."
location "/forum/p/2"
get 404 forum/p/2
get 200 forum/moderate -b "$work/mod.cookies"
has "A reply from a new account." "$work/body"
has "Moderation (1)" "$work/body"
post mod 303 forum/p/2/moderate --data-urlencode "do=approve"
get 303 forum/p/2
location "/forum/t/1#p2"
mails=$(ls "$work/forum-mail" | wc -l)
[ "$mails" = 1 ] || fail "the forum sent $mails mails, not 1: $(cat "$work"/forum-mail/* 2>/dev/null)"
mail=$work/forum-mail/0.txt
has "arguments: -t -i -f forum@example.invalid" "$mail"
has "To: alice@example.invalid" "$mail"
has "Subject: Re: Hello from Apache" "$mail"
has "bob replied in \"Hello from Apache\" on kpp.net's forum:" "$mail"
has "$url/forum/p/2" "$mail"
post alice 403 forum/t/1/moderate --data-urlencode "do=lock"
has "Only the forum&#39;s moderators do that." "$work/body"
post mod 303 forum/t/1/moderate --data-urlencode "do=lock"
post bob 403 forum/t/1/reply --data-urlencode "body=Locked out."
has "This topic is locked" "$work/body"

step "signing out on registry.cgi's account page signs out of the forum"
get 303 registry.cgi/account/sign-out -H "Origin: $url" -b "$work/bob.cookies" -c "$work/bob.cookies" \
  --data-urlencode "form=$(cat "$work/bob.form")"
get 200 forum/ -b "$work/bob.cookies"
has '<a href="/registry.cgi/account?return=%2Fforum%2F">Sign in</a>' "$work/body"
post bob 403 forum/t/1/follow --data-urlencode "do=unfollow"
has "Your kpp.net session ended" "$work/body"

step "search, feed and limits"
get 200 "forum/search?q=reply"
has "Hello from Apache" "$work/body"
get 200 forum/feed.atom
grep -q -i '^content-type: application/atom+xml' "$work/headers" || fail "the feed's headers: $(cat "$work/headers")"
has "<title>Hello from Apache</title>" "$work/body"
head -c 1000001 /dev/zero | tr '\0' 'x' >"$work/big"
get 413 forum/b/2/new -H "Origin: $url" -b "$work/alice.cookies" --data-binary "@$work/big"
has "at most 1,000,000 bytes" "$work/body"
get 200 forum/

step "ALL PASSED"
