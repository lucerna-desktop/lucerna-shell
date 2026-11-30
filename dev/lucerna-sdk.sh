#!/usr/bin/env bash
# Compila o lucerna-hello (o app de exemplo do lucerna-sdk) numa revisão fixa
# do repositório e o instala em <prefixo>/bin/lucerna-hello, com o manifesto
# em <prefixo>/share/lucerna/apps/hello.json. Usado pelo ci/setup.sh (a
# fumaça: shell, lucernad e um app do SDK de verdade rodando juntos), com a
# revisão de dev/lucerna-sdk.rev. No molde do dev/lucernad.sh: a toolchain vem
# do rust-toolchain.toml do lucerna-sdk e as dependências, do Cargo.lock dele;
# se <prefixo>/rev já é <rev> e o binário existe, sai sem compilar (o cache do
# CI e do volume do dev/ci.sh). Precisa de rustup, git e gcc.
#   dev/lucerna-sdk.sh <rev> <prefixo>
set -euo pipefail

rev=${1:?uso: dev/lucerna-sdk.sh <rev> <prefixo>}
prefix=${2:?uso: dev/lucerna-sdk.sh <rev> <prefixo>}

# Só um SHA completo: um branch ou uma tag mudam sem aviso, e o build deixa de
# ser reproduzível.
if ! [[ $rev =~ ^[0-9a-f]{40}$ ]]; then
    echo "dev/lucerna-sdk.sh: a revisão precisa ser um SHA de 40 caracteres hexadecimais, veio '$rev'" >&2
    exit 64
fi

if [ -x "$prefix/bin/lucerna-hello" ] && [ -f "$prefix/share/lucerna/apps/hello.json" ] && [ "$(cat "$prefix/rev" 2> /dev/null)" = "$rev" ]; then
    echo "lucerna-hello $rev já compilado em $prefix"
    exit 0
fi

src=$(mktemp -d)
trap 'rm -rf "$src"' EXIT
git -C "$src" init -q
git -C "$src" fetch -q --depth 1 https://github.com/lucerna-desktop/lucerna-sdk.git "$rev"
git -C "$src" -c advice.detachedHead=false checkout -q FETCH_HEAD
# Sem argumentos, o rustup instala a toolchain do rust-toolchain.toml da pasta.
(cd "$src" && rustup toolchain install --profile minimal)
(cd "$src" && cargo build --release --locked -p lucerna-hello)
install -Dm755 "$src/target/release/lucerna-hello" "$prefix/bin/lucerna-hello"
install -Dm644 "$src/apps/lucerna-hello/data/hello.json" "$prefix/share/lucerna/apps/hello.json"
printf '%s\n' "$rev" > "$prefix/rev"
echo "lucerna-hello $rev instalado em $prefix"
