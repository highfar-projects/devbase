#!/bin/sh
# どのコンテナ(止まっているものを含む)も使っていないイメージと、ビルドキャッシュを消す。
# ベースイメージ(ghcr.io/highfar-projects/devbase-*)の今の版は残す。ボリュームには触らない。
# -y を付けると確かめずに消す。
set -eu

echo "== 使われていないイメージ"
used=$( { docker ps -a --format '{{.Image}}'; docker images --format '{{.Repository}}:{{.Tag}}' 'ghcr.io/highfar-projects/devbase-*'; } \
  | xargs -r -n1 docker image inspect --format '{{.Id}}' 2>/dev/null | sort -u)
unused=""
for id in $(docker images -q --no-trunc | sort -u); do
  echo "$used" | grep -qx "$id" || unused="$unused $id"
done
if [ -n "$unused" ]; then
  for id in $unused; do
    docker image inspect --format '{{slice .Id 7 19}} {{range .RepoTags}}{{.}} {{end}}' "$id"
  done
else
  echo "(なし)"
fi
echo
echo "== ビルドキャッシュ"
docker buildx du 2>/dev/null | tail -3 || true
echo

if [ "${1:-}" != "-y" ]; then
  printf '上のイメージとビルドキャッシュを消しますか? [y/N] '
  read -r ans
  [ "$ans" = y ] || [ "$ans" = Y ] || { echo "やめました"; exit 0; }
fi

[ -n "$unused" ] && docker rmi -f $unused || true
docker builder prune -af
docker system df
