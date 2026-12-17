#!/bin/sh
# 今のベースイメージ(ghcr.io/highfar-projects/devbase-*:latest)の上に作られていない dev container のイメージを挙げる。
# ベースを作り直すと共通部分のレイヤーがすべて新しくなるので、古いベースの上に作ったイメージが 1 つでも残っていると、
# 古いベース(数 GB)も丸ごと残る。ここに出たプロジェクトの dev container を作り直してから scripts/prune.sh で片付ける。
# --pull を付けると、先にベースの最新を取ってくる。
set -eu

if [ "${1:-}" = "--pull" ]; then
  for b in devbase-rust devbase-rust-gcp devbase-android; do
    docker pull -q "ghcr.io/highfar-projects/$b:latest" >/dev/null
  done
fi

src=https://github.com/highfar-projects/devbase
layers() { docker image inspect -f '{{range .RootFS.Layers}}{{println .}}{{end}}' "$1" | sed '/^$/d'; }

# 今のベースそれぞれの一番上のレイヤー
tops=$(docker images --format '{{.Repository}}:{{.Tag}}' 'ghcr.io/highfar-projects/devbase-*' | grep ':latest$' \
  | while read -r b; do layers "$b" | tail -1; done)

stale=0
for img in $(docker images --format '{{.Repository}}:{{.Tag}}' | grep -v '<none>' | grep -v '^ghcr.io/highfar-projects/devbase-'); do
  [ "$(docker image inspect -f '{{index .Config.Labels "org.opencontainers.image.source"}}' "$img")" = "$src" ] || continue
  mine=$(layers "$img")
  ok=0
  for t in $tops; do echo "$mine" | grep -qx "$t" && { ok=1; break; }; done
  [ $ok = 1 ] && continue
  stale=1
  users=$(docker ps -a --filter "ancestor=$img" --format '{{.Names}}' | tr '\n' ' ')
  echo "$img  (コンテナ: ${users:-なし})"
done
[ $stale = 0 ] && echo "古いベースの上のイメージはありません"
exit 0
