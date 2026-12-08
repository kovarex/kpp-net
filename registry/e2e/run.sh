#!/bin/sh
# registry.cgi end to end, under an Apache set up as kpp.net's site on NearlyFreeSpeech.NET is (../README.md,
# "The admin's commands"): registry.cgi in public/, the store in public/registry/ (the web serves it), the accounts in
# protected/registry/ (scripts reach it, the web does not), the CGI run as the web server's user and the admin's
# commands as another user in that user's group. kpp publish sends the zlib and minizip ports to it over https, signed
# by maintainers the admin added, and each waits until the code mailed to its publisher confirms it (kpp publish's
# request, or the page the mail links to); minizip, a new name of a maintainer who is no admin, also waits for the
# admin's `registry.cgi approve`. The library pages: the site's libraries/.htaccess (public/) sends the list and the
# store's libraries' pages to registry.cgi, and kppsite's files there stay files. A program builds from the registry,
# kpp downloading the releases, moves to a new release with kpp update, and builds again from kpp's cache with the
# server stopped. The accounts: a code mailed by a stand-in sendmail signs in on the account pages, and kpp login's two
# requests add a computer's key.
#
# usage: e2e/run.sh KPP ZLIB MINIZIP
#   As root on Linux (it adds the user kppadmin), with Debian's or Ubuntu's apache2, openssl, curl and ssh-keygen. KPP
#   builds registry.cgi, publishes and builds the program (kpp 0.2.2294 or later, which registry.cgi's build asks
#   for); ZLIB and MINIZIP are checkouts of github.com/kovarex/kpp-zlib and kpp-minizip, copied, never changed. Apache
#   listens on PORT (8443); KEEP=1 keeps the work directory.
set -eu
if [ $# -ne 3 ]; then
  sed -n '12,16p' "$0" >&2
  exit 2
fi
kpp=$(realpath "$1")
zlib=$(realpath "$2")
minizip=$(realpath "$3")
here=$(cd "$(dirname "$0")" && pwd)
port=${PORT:-8443}
url=https://localhost:$port
web=www-data   # the web server's user (NFS: web)
admin=kppadmin # the site's own user, which runs the admin's commands (NFS: the SSH login)
work=$(mktemp -d /tmp/kpp-registry-e2e.XXXXXX)
chmod 755 "$work"
home=$work/home # NFS's /home
apache=$work/apache
mkdir "$apache" "$work/tls" "$work/keys"
chmod 700 "$work/keys"
started=$(date +%s)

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
  [ "$got" = "$want" ] || fail "$url/$path answered $got, not $want: $(head -c 400 "$work/body")"
}

# has TEXT FILE: FILE has TEXT.
has()
{
  grep -q -F -- "$1" "$2" || fail "$2 has no \"$1\": $(head -c 600 "$2")"
}

# locks FILE NAME RELEASE: build.lock FILE takes NAME's RELEASE (1.3.2#1) from the registry under test.
locks()
{
  grep -q -E "^$2 +$(echo "$3" | sed 's/\./\\./g') +sha256-tree:[0-9a-f]{64} +$url/registry/\$" "$1" ||
    fail "$1 takes no $2 $3 from $url/registry/: $(cat "$1")"
}

# as_admin COMMAND...: COMMAND as the admin, with registry.cgi's directories, URLs and sendmail (on kpp.net, its
# defaults).
as_admin()
{
  runuser -u "$admin" -- env KPP_REGISTRY_STORE="$home/public/registry" KPP_REGISTRY_ACCOUNTS="$home/protected/registry" \
    KPP_REGISTRY_ARCHIVES_URL="$url/registry/archives/" KPP_REGISTRY_PUBLISH_URL="$url/registry.cgi/publish" \
    KPP_REGISTRY_SITE="$url" KPP_REGISTRY_SENDMAIL="$work/sendmail" "$@"
}

# lastmail: the newest mail the stand-in sendmail kept.
lastmail()
{
  echo "$work/mail/$(ls "$work/mail" | sort -n | tail -n 1)"
}

# codeof FILE: the code of a mail kpp.net sent for a release (Subject: kpp.net code for NAME V#R: 1234 5678).
codeof()
{
  sed -n 's/^Subject: kpp\.net code for .*: \([0-9]\{4\}\) \([0-9]\{4\}\)$/\1\2/p' "$1"
}

# confirm NAME: kpp publish's second request, the code of the last mail for the release of NAME that waits; the
# answer in $work/body.
confirm()
{
  code=$(codeof "$(lastmail)")
  [ -n "$code" ] || fail "the last mail has no release's code: $(cat "$(lastmail)")"
  get 200 registry.cgi/publish/confirm --data-urlencode "name=$1" --data-urlencode "code=$code"
}

# publish DIRECTORY KEY: kpp publish there with that key; its output in $work/out, its exit code the function's.
publish()
{
  (cd "$1" && KPP_LIBRARY_CACHE="$work/cache-publish" "$kpp" publish --no-server --registry "$url/registry/" \
    --key "$work/keys/$2") >"$work/out" 2>&1
}

# A port's build.kpp's revision, NAME.revision = N.
revision()
{
  sed -n "s/^ *$2\\.revision = \\([0-9]*\\);/\\1/p" "$1/build.kpp"
}

step "the users and the site's directories, as NFS's"
if ! id "$admin" >/dev/null 2>&1; then
  useradd --no-create-home --shell /bin/sh "$admin"
fi
usermod -a -G "$web" "$admin"
mkdir -p "$home/public" "$home/protected"
chown "$admin:$admin" "$home/public" "$home/protected"
(cd "$here/.." && "$kpp" --no-server --release >"$work/out" 2>&1) || fail "registry.cgi's build: $(cat "$work/out")"
install -o "$admin" -g "$admin" -m 755 "$here/../build/release/registry" "$home/public/registry.cgi"
# The site's libraries/ as kpp-deploy.sh leaves it, the admin's: the .htaccess of public/, and in place of kppsite's
# files (kpp.json, the page of each of kpp's own libraries, a document's page) ones like them. kpp-deploy.sh deletes
# nothing, so a list and a search.json that kppsite wrote before --registry-cgi stay beside them: the .htaccess hides
# them.
install -d -o "$admin" -g "$admin" -m 755 "$home/public/libraries"
install -o "$admin" -g "$admin" -m 644 "$here/../public/libraries/.htaccess" "$home/public/libraries/.htaccess"
echo '{"libraries": [{"name": "json", "summary": "JSON for kpp", "page": "json.html"}]}' >"$home/public/libraries/kpp.json"
echo '<p>kppsite: json</p>' >"$home/public/libraries/json.html"
echo '<p>kppsite: targets</p>' >"$home/public/libraries/targets.html"
echo '<p>kppsite: an old list</p>' >"$home/public/libraries/index.html"
echo '[{"name": "json"}]' >"$home/public/libraries/search.json"
chown "$admin:$admin" "$home/public/libraries/"*

step "the admin's commands, as RUNBOOK.md has them"
# The two directories the web server's user writes in, of its group. NFS's storage gives a new file its maker's group,
# not its directory's (FreeBSD's own file systems would), and so does Linux without the setgid bit: registry.cgi gives
# what it makes its directory's group itself.
as_admin mkdir "$home/public/registry" "$home/protected/registry"
as_admin chgrp "$web" "$home/public/registry" "$home/protected/registry"
as_admin chmod 775 "$home/public/registry" "$home/protected/registry"
as_admin "$home/public/registry.cgi" init >"$work/out"
has "wrote $home/public/registry/index/config.json" "$work/out"
for made in public/registry/index public/registry/archives public/registry/log public/registry/index/config.json \
  public/registry/.htaccess protected/registry/maintainers protected/registry/names; do
  [ "$(stat -c %G "$home/$made")" = "$web" ] || fail "init made $made of the group $(stat -c %G "$home/$made"), not $web"
done
as_admin "$home/public/registry.cgi" init >"$work/out"
has "set up already" "$work/out"
for who in alice bob carol; do
  ssh-keygen -q -t ed25519 -N "" -C "$who" -f "$work/keys/$who"
done
as_admin "$home/public/registry.cgi" maintainer alice --email alice@example.invalid --key "$(cat "$work/keys/alice.pub")" \
  --admin >"$work/out"
has "added the maintainer alice (admin), 1 key(s)" "$work/out"
as_admin "$home/public/registry.cgi" maintainer bob --email bob@example.invalid --key "$(cat "$work/keys/bob.pub")" >/dev/null
[ "$(stat -c %G:%a "$home/protected/registry/maintainers/alice.json")" = "$web:664" ] ||
  fail "maintainers/alice.json is $(stat -c %G:%a "$home/protected/registry/maintainers/alice.json"), not $web:664"
# (carol has a key, and is no maintainer)

step "Apache on $url"
# sendmail as registry.cgi runs it (sendmail -t -i -f FROM, the mail on its input): each mail kept in mail/, its
# arguments on its first line.
mkdir "$work/mail"
chown "$web:$web" "$work/mail"
chmod 775 "$work/mail" # (the admin's commands mail too)
cat >"$work/sendmail" <<'EOF2'
#!/bin/sh
mail=$(dirname "$0")/mail
{ echo "arguments: $*"; cat; } >"$mail/$(ls "$mail" | wc -l).txt"
EOF2
chmod 755 "$work/sendmail"
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -days 2 -subj /CN=localhost \
  -addext subjectAltName=DNS:localhost -keyout "$work/tls/key.pem" -out "$work/tls/cert.pem" 2>/dev/null
export CURL_CA_BUNDLE="$work/tls/cert.pem" # kpp's curl and this script's trust it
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
LoadModule autoindex_module $modules/mod_autoindex.so
LoadModule cgid_module $modules/mod_cgid.so
LoadModule env_module $modules/mod_env.so
LoadModule headers_module $modules/mod_headers.so
LoadModule ssl_module $modules/mod_ssl.so
LoadModule rewrite_module $modules/mod_rewrite.so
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
  # (NFS's Apache runs an .htaccess's RewriteRule, which needs FollowSymLinks or SymLinksIfOwnerMatch)
  Options Indexes ExecCGI FollowSymLinks
  AddHandler cgi-script .cgi
  AllowOverride All
  Require all granted
</Directory>
SetEnv KPP_REGISTRY_STORE $home/public/registry
SetEnv KPP_REGISTRY_ACCOUNTS $home/protected/registry
SetEnv KPP_REGISTRY_LIBRARIES $home/public/libraries
SetEnv KPP_REGISTRY_SITE $url
SetEnv KPP_REGISTRY_SENDMAIL $work/sendmail
EOF
apache2 -f "$apache/httpd.conf" -k start
for i in $(seq 50); do
  if curl -s -o /dev/null "$url/"; then
    break
  fi
  sleep 0.2
done

step "what the site serves"
get 200 registry.cgi
has "kpp.net's registry" "$work/body"
get 200 registry/index/config.json
config="{\"format\": 1, \"hash\": \"sha256-tree\", \"archives\": \"$url/registry/archives/\", "
config="$config\"publish\": \"$url/registry.cgi/publish\"}"
[ "$(cat "$work/body")" = "$config" ] || fail "config.json is $(cat "$work/body")"
grep -q -i '^cache-control: public, max-age=60' "$work/headers" || fail "config.json's headers: $(cat "$work/headers")"
get 403 registry/archives/ # (.htaccess: no listings)
get 405 registry.cgi/publish
has "publish takes a POST" "$work/body"
get 404 registry.cgi/yank
get 404 registry/index/zlib.json

step "alice publishes zlib"
cp -R "$zlib" "$work/zlib"
cp -R "$minizip" "$work/minizip"
rm -rf "$work/zlib/.git" "$work/zlib/build" "$work/minizip/.git" "$work/minizip/build"
rm -f "$work/minizip/build.lock" # (it names the zlib release the port was tested with, which is in another registry)
zr=$(revision "$work/zlib" zlib)
mr=$(revision "$work/minizip" minizip)
publish "$work/zlib" alice || fail "kpp publish of zlib: $(cat "$work/out")"
has "kpp: $url/registry/: kpp.net keeps zlib 1.3.2#$zr (sha256-tree:" "$work/out"
has "back until alice confirms it with the code kpp.net mailed to alice's address: type it on $url/registry.cgi/account/confirm?name=zlib within 7 days" "$work/out"
get 404 registry/index/zlib.json # (kept back)
mail=$(lastmail)
has "To: alice@example.invalid" "$mail"
has "Subject: kpp.net code for zlib 1.3.2#$zr: " "$mail"
for file in pending.json release.json release.zip release.sig release.manifest; do
  [ "$(stat -c %U:%G:%a "$home/protected/registry/pending/zlib/$file")" = "$web:$web:664" ] ||
    fail "pending/zlib/$file is $(stat -c %U:%G:%a "$home/protected/registry/pending/zlib/$file"), not $web:$web:664"
done
get 403 registry.cgi/publish/confirm --data-urlencode name=zlib --data-urlencode code=0000000
has "that is not the code kpp.net mailed for zlib 1.3.2#$zr" "$work/body"
confirm zlib
has "published zlib 1.3.2#$zr (sha256-tree:" "$work/body"
has "by alice, who owns the name now" "$work/body"
[ ! -e "$home/protected/registry/pending/zlib" ] || fail "pending/zlib is still there"
get 200 registry/index/zlib.json
cp "$work/body" "$work/zlib.json"
archive=$(python3 -I -c 'import json, sys
r = json.load(open(sys.argv[1]))["releases"][-1]
print(r["archive"], r["archive_sha256"], r["publisher"])' "$work/zlib.json")
set -- $archive
[ "$3" = alice ] || fail "zlib's publisher is $3"
get 200 "registry/$1"
[ "$(sha256sum <"$work/body" | cut -d' ' -f1)" = "$2" ] || fail "the archive $1 is not the one the index names"
grep -q -i '^cache-control: public, max-age=31536000, immutable' "$work/headers" ||
  fail "the archive's headers: $(cat "$work/headers")"
get 200 "registry/${1%.zip}.sig"
has "BEGIN SSH SIGNATURE" "$work/body"
for file in "$1" "${1%.zip}.manifest" index/zlib.json; do
  [ "$(stat -c %U:%G:%a "$home/public/registry/$file")" = "$web:$web:664" ] ||
    fail "$file is $(stat -c %U:%G:%a "$home/public/registry/$file"), not $web:$web:664"
done
runuser -u "$admin" -- test -w "$home/protected/registry/names/zlib.json" || fail "the admin cannot change names/zlib.json"
as_admin "$home/public/registry.cgi" show zlib >"$work/out"
has "library zlib: maintainers alice" "$work/out"

step "what kpp publish and kpp.net refuse"
publish "$work/zlib" alice && fail "zlib 1.3.2#$zr was published twice"
has "$url/registry/ has zlib 1.3.2#$zr, and a release comes after the last one: 1.3.2#$zr is published" "$work/out"
sed -i "s/^\\( *zlib\\.revision = \\)$zr;/\\1$((zr + 1));/" "$work/zlib/build.kpp"
publish "$work/zlib" bob && fail "bob published zlib"
has "refused zlib 1.3.2#$((zr + 1)) (HTTP 403): zlib is maintained by alice, and bob is not one of them" "$work/out"
publish "$work/zlib" carol && fail "carol published zlib"
has "refused zlib 1.3.2#$((zr + 1)) (HTTP 403): the key SHA256:" "$work/out"
has "is no maintainer's on kpp.net" "$work/out"

step "bob publishes minizip, which takes zlib from the registry: a new name, which the admin approves"
publish "$work/minizip" bob || fail "kpp publish of minizip: $(cat "$work/out")"
has "kpp.net keeps minizip 2021.5.26#$mr (sha256-tree:" "$work/out"
has "; minizip is a new name, which an admin approves too" "$work/out"
locks "$work/minizip/build.lock" zlib "1.3.2#$zr"
confirm minizip
has "minizip 2021.5.26#$mr waits for an admin of kpp.net to approve the new name minizip" "$work/body"
get 404 registry/index/minizip.json
mail=$(lastmail)
has "To: alice@example.invalid" "$mail"
has "Subject: kpp.net: approve the new name minizip?" "$mail"
as_admin "$home/public/registry.cgi" pending >"$work/out"
has "minizip 2021.5.26#$mr by bob, sent " "$work/out"
has ": waits for an admin's approval of the new name minizip" "$work/out"
as_admin "$home/public/registry.cgi" approve minizip >"$work/out"
has "approved the name minizip; published minizip 2021.5.26#$mr (sha256-tree:" "$work/out"
has "by bob, who owns the name now" "$work/out"
get 200 registry/index/minizip.json
has '"publisher": "bob"' "$work/body"
mail=$(lastmail)
has "To: bob@example.invalid" "$mail"
has "Subject: minizip 2021.5.26#$mr is published on kpp.net" "$mail"
# What the admin's command wrote, registry.cgi goes on writing: the web server's group, group-writable.
archive=$(python3 -I -c 'import json, sys
print(json.load(open(sys.argv[1]))["releases"][-1]["archive"])' "$home/public/registry/index/minizip.json")
for file in index/minizip.json "$archive"; do
  [ "$(stat -c %U:%G:%a "$home/public/registry/$file")" = "$admin:$web:664" ] ||
    fail "$file is $(stat -c %U:%G:%a "$home/public/registry/$file"), not $admin:$web:664"
done
[ "$(stat -c %G:%a "$(dirname "$home/public/registry/$archive")")" = "$web:775" ] ||
  fail "$(dirname "$archive") is $(stat -c %U:%G:%a "$(dirname "$home/public/registry/$archive")"), not $web:775"
[ "$(stat -c %U:%G:%a "$home/protected/registry/names/minizip.json")" = "$admin:$web:664" ] ||
  fail "names/minizip.json is $(stat -c %U:%G:%a "$home/protected/registry/names/minizip.json"), not $admin:$web:664"

step "the library pages: the list and the store's libraries' pages are registry.cgi's, kppsite's files stay files"
get 200 libraries/
has '<tr><td><a href="/libraries/json.html">json</a></td><td>comes with kpp</td><td>JSON for kpp</td></tr>' "$work/body"
has "<tr><td><a href=\"/libraries/minizip.html\">minizip</a></td><td>2021.5.26#$mr</td>" "$work/body"
has "<tr><td><a href=\"/libraries/zlib.html\">zlib</a></td><td>1.3.2#$zr</td>" "$work/body"
grep -q -i '^cache-control: public, max-age=60' "$work/headers" || fail "the list's headers: $(cat "$work/headers")"
cp "$work/body" "$work/list.html"
get 200 libraries/index.html
cmp -s "$work/body" "$work/list.html" || fail "libraries/index.html is not libraries/"
get 200 libraries/search.json
python3 -I -c 'import json, sys
names = [l["name"] for l in json.load(open(sys.argv[1]))]
sys.exit(0 if names == ["json", "minizip", "zlib"] else 1)' "$work/body" || fail "libraries/search.json: $(cat "$work/body")"
get 200 libraries/zlib.html
has "<h1>zlib</h1>" "$work/body"
has '<pre><code>project.use("zlib", "1.3.2");</code></pre>' "$work/body"
has "<tr><td>1.3.2#$zr</td>" "$work/body"
has "<tr><th>Maintainers</th><td>alice (owner)</td></tr>" "$work/body"
has '<section class="readme">' "$work/body"
has '<h1 id="zlib-for-kpp">zlib for kpp</h1>' "$work/body"
has '<a href="https://github.com/kovarex/kpp-zlib/blob/HEAD/LICENSE" rel="nofollow">LICENSE</a>' "$work/body"
get 200 libraries/minizip.html
has '<tr><th>Uses</th><td><a href="/libraries/zlib.html">zlib</a>' "$work/body"
has "<tr><th>Maintainers</th><td>bob (owner)</td></tr>" "$work/body"
get 200 libraries/json.html
has "kppsite: json" "$work/body"
get 200 libraries/targets.html
has "kppsite: targets" "$work/body"
get 404 libraries/nothing.html
has "<h1>No library nothing</h1>" "$work/body"
get 302 registry.cgi/libraries/json.html
grep -q -i '^location: /libraries/json.html' "$work/headers" || fail "registry.cgi/libraries/json.html went to $(grep -i '^location:' "$work/headers")"
get 200 registry.cgi/libraries/zlib.html
has "<h1>zlib</h1>" "$work/body"

step "accounts: alice signs in on the site with a code from her mail"
get 200 registry.cgi/account
has "Email me a code" "$work/body"
back="/registry/index/zlib.json?from=e2e"
get 200 registry.cgi/account/code -H "Origin: $url" --data-urlencode email=Alice@example.invalid \
  --data-urlencode "return=$back"
has "kpp.net sent a code to <strong>alice@example.invalid</strong>" "$work/body"
mail=$(lastmail)
[ -f "$mail" ] || fail "no mail in $work/mail"
has "arguments: -t -i -f registry@kpp.net" "$mail"
has "To: alice@example.invalid" "$mail"
code=$(sed -n 's/^Subject: kpp\.net code: \([0-9]\{4\}\) \([0-9]\{4\}\)$/\1\2/p' "$mail")
[ -n "$code" ] || fail "the mail has no code: $(cat "$mail")"
get 403 registry.cgi/account/verify -H "Origin: https://elsewhere.invalid" --data-urlencode email=alice@example.invalid \
  --data-urlencode "code=$code"
has "That form came from another site." "$work/body"
get 303 registry.cgi/account/verify -H "Origin: $url" -c "$work/cookies" --data-urlencode email=alice@example.invalid \
  --data-urlencode "code=$code" --data-urlencode "return=$back"
grep -q -i "^location: $back" "$work/headers" || fail "the sign-in went to $(grep -i '^location:' "$work/headers")"
grep -q -i '^set-cookie: session=[0-9a-f]\{64\}; Max-Age=2592000; Path=/; HttpOnly; Secure; SameSite=Lax' "$work/headers" ||
  fail "the session's cookie: $(grep -i '^set-cookie:' "$work/headers")"
get 403 registry.cgi/account/verify -H "Origin: $url" --data-urlencode email=alice@example.invalid --data-urlencode "code=$code"
has "no code for alice@example.invalid works now" "$work/body"
get 200 registry.cgi/account -b "$work/cookies"
has "<h1>alice</h1>" "$work/body"
has "<code>$(ssh-keygen -lf "$work/keys/alice.pub" | cut -d' ' -f2)</code>" "$work/body"
has ">zlib</a> (owner)" "$work/body"
form=$(sed -n 's/.*name="form" value="\([0-9a-f]\{64\}\)".*/\1/p' "$work/body" | head -n 1)
[ -n "$form" ] || fail "the account page has no form token"
for file in "$home/protected/registry/sessions/"*.json "$home/protected/registry/codes/"*.json; do
  [ "$(stat -c %U:%G:%a "$file")" = "$web:$web:664" ] || fail "$file is $(stat -c %U:%G:%a "$file"), not $web:$web:664"
done
get 403 registry.cgi/account/sign-out -H "Origin: $url" -b "$work/cookies" --data-urlencode form=0
get 303 registry.cgi/account/sign-out -H "Origin: $url" -b "$work/cookies" -c "$work/cookies" --data-urlencode "form=$form"
grep -q -i '^set-cookie: session=; Max-Age=0; Path=/' "$work/headers" || fail "signing out: $(cat "$work/headers")"
get 200 registry.cgi/account -b "$work/cookies"
has "Email me a code" "$work/body"

step "accounts: kpp login's requests make dave's account with his computer's key"
ssh-keygen -q -t ed25519 -N "" -C dave -f "$work/keys/dave"
get 200 registry.cgi/login/code --data-urlencode email=dave@example.invalid
has "kpp.net sent a code to dave@example.invalid" "$work/body"
code=$(sed -n 's/^Subject: kpp\.net code: \([0-9]\{4\}\) \([0-9]\{4\}\)$/\1\2/p' "$(lastmail)")
get 404 registry.cgi/login/key --data-urlencode email=dave@example.invalid --data-urlencode "code=$code" \
  --data-urlencode "key=$(cat "$work/keys/dave.pub")" --data-urlencode computer=e2e
has "no account has dave@example.invalid yet" "$work/body"
get 200 registry.cgi/login/key --data-urlencode email=dave@example.invalid --data-urlencode "code=$code" \
  --data-urlencode "key=$(cat "$work/keys/dave.pub")" --data-urlencode computer=e2e --data-urlencode name=dave
has "of e2e signs as dave, a new account" "$work/body"
as_admin "$home/public/registry.cgi" show dave >"$work/out"
has "maintainer dave, dave@example.invalid" "$work/out"
has "$(ssh-keygen -lf "$work/keys/dave.pub" | cut -d' ' -f2) e2e " "$work/out"

step "a program built from the registry"
cp -R "$here/app" "$work/app"
(cd "$work/app" && KPP_LIBRARY_CACHE="$work/cache" "$kpp" --no-server --registry "$url/registry/") >"$work/out" 2>&1 ||
  fail "the program's build: $(cat "$work/out")"
locks "$work/app/build.lock" minizip "2021.5.26#$mr"
locks "$work/app/build.lock" zlib "1.3.2#$zr"
"$work/app/build/debug/app" >"$work/out" || fail "the program: $(cat "$work/out")"
has "read back the same" "$work/out"
cat "$work/out"

step "alice publishes zlib's next revision, confirms it on the page her mail links to, and kpp update moves the program to it"
publish "$work/zlib" alice || fail "kpp publish of zlib's next revision: $(cat "$work/out")"
has "kpp.net keeps zlib 1.3.2#$((zr + 1)) (sha256-tree:" "$work/out"
code=$(codeof "$(lastmail)")
get 200 "registry.cgi/account/confirm?name=zlib"
has "<h1>Publish zlib 1.3.2#$((zr + 1))?</h1>" "$work/body"
get 200 registry.cgi/account/confirm -H "Origin: $url" --data-urlencode name=zlib --data-urlencode "code=$code"
has "<h1>Published</h1>" "$work/body"
has "published zlib 1.3.2#$((zr + 1)) (sha256-tree:" "$work/body"
has "by alice" "$work/body"
get 200 libraries/zlib.html
has "<tr><td>1.3.2#$((zr + 1))</td>" "$work/body"
(cd "$work/app" && KPP_LIBRARY_CACHE="$work/cache" "$kpp" update) >"$work/out" 2>&1 || fail "kpp update: $(cat "$work/out")"
locks "$work/app/build.lock" zlib "1.3.2#$((zr + 1))"
(cd "$work/app" && KPP_LIBRARY_CACHE="$work/cache" "$kpp" --no-server) >"$work/out" 2>&1 ||
  fail "the build after kpp update: $(cat "$work/out")"
"$work/app/build/debug/app" >"$work/out" || fail "the program: $(cat "$work/out")"
has "read back the same" "$work/out"

step "from build.lock alone, into an empty cache"
rm -rf "$work/app/build"
(cd "$work/app" && KPP_LIBRARY_CACHE="$work/cache-2" "$kpp" --no-server --locked) >"$work/out" 2>&1 ||
  fail "the build from build.lock: $(cat "$work/out")"
[ "$(ls "$work/cache-2/registries")" != "" ] || fail "nothing was downloaded into $work/cache-2"
"$work/app/build/debug/app" >"$work/out" || fail "the program: $(cat "$work/out")"
has "read back the same" "$work/out"

step "with the server stopped, from kpp's cache"
kill "$(cat "$apache/httpd.pid")"
rm -f "$apache/httpd.pid"
for i in $(seq 50); do
  if ! curl -s -o /dev/null "$url/"; then
    break
  fi
  sleep 0.2
done
curl -s -o /dev/null "$url/" && fail "Apache still answers"
rm -rf "$work/app/build"
(cd "$work/app" && KPP_LIBRARY_CACHE="$work/cache-2" "$kpp" --no-server --locked) >"$work/out" 2>&1 ||
  fail "the build from kpp's cache: $(cat "$work/out")"
"$work/app/build/debug/app" >"$work/out" || fail "the program: $(cat "$work/out")"
has "read back the same" "$work/out"

log=$(ls "$home/public/registry/log")
[ "$(wc -l <"$home/public/registry/log/$log")" = 3 ] || fail "the log: $(cat "$home/public/registry/log/$log")"
step "ALL PASSED ($(($(date +%s) - started)) s)"
