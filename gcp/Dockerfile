# devbase-rust-gcp: devbase-rust に Google Cloud CLI(gcloud)だけを足したイメージ。
# GCP を使うプロジェクト(grucha、mekoh-lab など)が使う。使わないプロジェクトは devbase-rust のままにする
# (gcloud は大きく、どのコンテナからでも GCP を操作できる道具を置くことにもなるため)。
#
# ログイン情報(~/.config/gcloud)はイメージに入れない。作り直しても残したいプロジェクトは、
# devcontainer で ~/.config/gcloud に専用の named volume をマウントする。
FROM ghcr.io/highfar-projects/devbase-rust:latest

USER root

RUN curl -fsSL https://packages.cloud.google.com/apt/doc/apt-key.gpg \
        | gpg --dearmor -o /usr/share/keyrings/cloud.google.gpg \
    && echo "deb [signed-by=/usr/share/keyrings/cloud.google.gpg] https://packages.cloud.google.com/apt cloud-sdk main" \
        > /etc/apt/sources.list.d/google-cloud-sdk.list \
    && apt-get update && apt-get install -y --no-install-recommends google-cloud-cli \
    && rm -rf /var/lib/apt/lists/*

# 空の named volume を ~/.config/gcloud にマウントしたとき、docker がこの所有者を引き継ぐように先に作っておく
# (rename-dev-user でホームを移しても、中身ごと移るので所有者は dev のまま)
RUN mkdir -p /home/dev/.config/gcloud && chown -R dev:dev /home/dev/.config

USER dev
