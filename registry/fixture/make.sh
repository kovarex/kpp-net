#!/bin/sh
# Makes the registry's test fixture (README.md, "Tests"): keys made for it alone, whose private halves are deleted at
# the end, so nothing here can sign again; then greet's releases written by kpp publish --store into store/, and
# signatures by ssh-keygen -Y sign over signatures/hello.txt. Run from this directory with kpp and ssh-keygen on PATH;
# it replaces keys/, store/ and signatures/*.sig.
set -eu
here=$(pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
rm -rf keys store signatures/*.sig
mkdir -p keys signatures
for who in alice bob; do
  ssh-keygen -q -t ed25519 -N '' -C "$who@fixture" -f "$work/$who"
  cp "$work/$who.pub" "keys/$who.pub"
done
ssh-keygen -q -t rsa -b 2048 -N '' -C carol@fixture -f "$work/carol"
cp "$work/carol.pub" keys/carol.pub

# greet's releases, as a maintainer publishes them one after another: 1.0.0#0, then 1.0.0#1 (an option added),
# then 1.1.0#0 (the option gone, a new version may do that).
publish() { # VERSION REVISION OPTION
  copy="$work/greet-$1-$2"
  cp -r greet "$copy"
  sed -i "s/VERSION/$1/; s/REVISION/$2/; s|// OPTION|$3|" "$copy/build.kpp"
  (cd "$copy" && kpp publish --no-server --store "$here/store" --key "$work/alice")
}
publish 1.0.0 0 ''
publish 1.0.0 1 'greet.option("loud", false, "Says it louder");'
publish 1.1.0 0 ''

# Signatures over hello.txt: alice's in kpp-release's namespace with SHA-512 (ssh-keygen's) and SHA-256, alice's in
# another namespace, bob's, and carol's RSA one.
sign() { # KEY NAMESPACE OUT [OPTIONS]
  key=$1 namespace=$2 out=$3
  shift 3
  ssh-keygen -q -Y sign -f "$work/$key" -n "$namespace" "$@" < signatures/hello.txt > "signatures/$out"
}
sign alice kpp-release hello.alice.sig
sign alice kpp-release hello.alice-sha256.sig -O hashalg=sha256
sign alice file hello.alice-file.sig
sign bob kpp-release hello.bob.sig
sign carol kpp-release hello.carol.sig
# bob's signature over the text kpp publish signed for greet 1.0.0#0: a release signed by a maintainer who is not
# greet's.
ssh-keygen -q -Y sign -f "$work/bob" -n kpp-release < "$work/greet-1.0.0-0/build/kpp/publish/greet-1.0.0-0.release" > signatures/greet-1.0.0-0.bob.sig
echo "made keys/, store/ and signatures/ (private keys deleted)"
