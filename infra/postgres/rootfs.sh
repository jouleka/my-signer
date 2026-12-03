#!/usr/bin/env bash
set -euo pipefail
dest=/runtime
pg=/usr/lib/postgresql/16
mkdir -p "$dest"
cd /
# Preserve upstream identities, locale, timezone, trust roots, and run directories.
cp -a --parents etc usr/lib/locale usr/share/zoneinfo usr/share/postgresql \
  usr/share/postgresql-common usr/local/bin \
  var/lib/postgresql var/run run/postgresql tmp docker-entrypoint-initdb.d \
  bin lib lib64 "$dest"
mkdir -p "$dest/usr/lib64" "$dest/usr/share/doc"

cp -a --parents "${pg#/}/bin" "${pg#/}/lib" "$dest"
# MySigner uses PL/pgSQL. Ordinary SQL execution and installed extensions work
# without the optional LLVM JIT compiler and its build-time bitcode.
rm -rf "$dest$pg/lib/bitcode" "$dest$pg/lib"/llvmjit*.so
for tool in bash dash env gosu id getent mkdir chmod chown find ls cat rm \
    mktemp gzip gunzip xzcat zstd mountpoint sort locale tar touch cp mv date; do
  path=$(command -v "$tool")
  cp -L --parents "${path#/}" "$dest"
done
ln -sf dash "$dest/usr/bin/sh"
# The loader resolves these plugins dynamically, including for locale conversion.
cp -a --parents usr/lib/*-linux-gnu/gconv usr/lib/*-linux-gnu/ossl-modules "$dest"
for lib in /usr/lib/*-linux-gnu/libnss_{files,dns,wrapper}.so*; do
  if [[ -f $lib ]]; then cp -L --parents "${lib#/}" "$dest"; fi
done
# Copy the transitive ELF dependencies with the names the loader requests.
find "$dest/usr" -type f \( -perm /111 -o -name '*.so*' \) -print0 |
  xargs -0 -r ldd 2>/dev/null | awk '/=> \// {print $3} /^[[:space:]]*\/.* \(/ {print $1}' |
  sort -u > /tmp/runtime-libs || true
while IFS= read -r path; do
  cp -L --parents "${path#/}" "$dest"
done < /tmp/runtime-libs
find /usr/share/doc -name copyright -type f -exec cp --parents -t "$dest" {} +
"$dest/usr/bin/bash" -c 'true'
chroot "$dest" /usr/lib/postgresql/16/bin/postgres --version
