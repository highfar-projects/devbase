# syntax=docker/dockerfile:1
# devbase-rust: highfar-projects の dev container が共通で使うベースイメージ。
# Rust(stable、clippy、rustfmt)、Kani(Rust の形式検証)、DBadger(DB 定義の CLI・MCP)、Node.js と pnpm(corepack)、gh、Claude Code、ビルドによく使う apt パッケージ、
# 作業ユーザー dev(UID/GID 1000)が入っている。
#
# 各プロジェクトの .devcontainer/Dockerfile は `FROM ghcr.io/highfar-projects/devbase-rust:latest` とし、
# そのプロジェクトに固有のものだけを上に足す。共通部分のレイヤーは全プロジェクトで 1 回分しか保存されない。
# 作業ユーザーの名前を vscode にしたいプロジェクトは、Dockerfile で次のように名前だけ変える(小さなレイヤーで済む):
#   RUN rename-dev-user vscode
FROM rust:1-bookworm

ARG NODE_VERSION=22

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
        build-essential pkg-config libssl-dev curl wget file ca-certificates gnupg unzip \
        git less jq ripgrep sudo postgresql-client \
    && rm -rf /var/lib/apt/lists/*

# GitHub CLI
RUN curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg -o /usr/share/keyrings/githubcli-archive-keyring.gpg \
    && echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
        > /etc/apt/sources.list.d/github-cli.list \
    && apt-get update && apt-get install -y --no-install-recommends gh \
    && rm -rf /var/lib/apt/lists/*

# Node.js(NodeSource)と pnpm(corepack)
RUN curl -fsSL https://deb.nodesource.com/setup_${NODE_VERSION}.x | bash - \
    && apt-get install -y --no-install-recommends nodejs \
    && rm -rf /var/lib/apt/lists/* \
    && corepack enable

# 作業ユーザー dev(ホストの UID と合わせ、バインドマウントしたファイルの所有者がずれないようにする)。
# cargo・rustup・npm のグローバル領域を dev の持ち物にする。chown はここで 1 回だけ行う
# (各プロジェクトで chown -R すると、Rust ツールチェーン丸ごとの複製がレイヤーとして残ってしまう)。
# cargo の registry と git は先に作っておく: 空の named volume をここにマウントしたとき、docker が
# この所有者を引き継ぐので、root 所有のボリュームにならない。
ENV NPM_CONFIG_PREFIX=/usr/local/share/npm-global
ENV PATH=/usr/local/share/npm-global/bin:${PATH}
RUN rustup component add clippy rustfmt \
    && groupadd --gid 1000 dev \
    && useradd --uid 1000 --gid 1000 -m -s /bin/bash dev \
    && echo "dev ALL=(root) NOPASSWD:ALL" > /etc/sudoers.d/devuser \
    && chmod 0440 /etc/sudoers.d/devuser \
    && mkdir -p /usr/local/cargo/registry /usr/local/cargo/git "${NPM_CONFIG_PREFIX}" \
    && chown -R dev:dev /usr/local/cargo /usr/local/rustup "${NPM_CONFIG_PREFIX}" \
    && mkdir -p /home/dev/.claude /home/dev/.config/gh \
    && chown -R dev:dev /home/dev

COPY rename-dev-user /usr/local/bin/rename-dev-user
COPY sweep-incremental /usr/local/bin/sweep-incremental

# Kani の検証バンドルの置き場。既定の ~/.kani だと、派生イメージが rename-dev-user でホームを移したときに
# バンドル(約 500 MB)ごとプロジェクトのレイヤーへ複製されるので、ホームの外に置く。
ENV KANI_HOME=/usr/local/kani
RUN mkdir -p "${KANI_HOME}" && chown dev:dev "${KANI_HOME}"

# ログインシェル(bash -l)では Debian の /etc/profile が PATH を既定値に戻すので、ENV で足した PATH が消える。
# profile.d で足し直して、ログインシェルでも cargo・claude などが見つかるようにする。
# 派生イメージは同じ形で /etc/profile.d/devbase-<名前>.sh を足す。
RUN printf '%s\n' \
        'for d in /usr/local/cargo/bin /usr/local/share/npm-global/bin; do' \
        '  case ":$PATH:" in *":$d:"*) ;; *) PATH="$d:$PATH" ;; esac' \
        'done' \
        'export PATH' \
        > /etc/profile.d/devbase-rust.sh

USER dev

# Kani(Rust の形式検証)。本体、検証バンドル(KANI_HOME)、Kani が使う nightly ツールチェーン(/usr/local/rustup)で
# 約 1.1 GB。プロジェクトごとに入れると、その数だけ保存され、作り直すたびにダウンロードし直すことになるのでベースに入れる。
# Claude Code より前に置く(Claude Code だけを新しくするときに、このレイヤーを作り直さずに済む)。
RUN cargo install --locked kani-verifier \
    && cargo kani setup \
    && rm -rf /usr/local/cargo/registry/* /usr/local/cargo/git/*

# DBadger(DB 定義を扱う CLI と MCP サーバ。https://github.com/highfar-projects/DBadger)。
# ソースは非公開なので、ビルド時だけ読めるトークンを BuildKit の secret(id=dbadger_token)で受け取る。
# トークンはこの RUN の中だけで使い、イメージには残さない(git の設定は環境変数で渡し、取ってきたソースは消す)。
# DBADGER_REV は入れるコミット(publish ワークフローが main の先頭を渡す。空なら main)。どのコミットかはラベルにも残す。
# Oracle に接続するときだけ、実行時に Oracle Instant Client が要る(ここには入れない)。
ARG DBADGER_REV=
LABEL dev.highfar.dbadger.rev=${DBADGER_REV}
RUN --mount=type=secret,id=dbadger_token,uid=1000 \
    test -s /run/secrets/dbadger_token || { echo "dbadger_token(DBadger を読めるトークン)がありません" >&2; exit 1; }; \
    export CARGO_NET_GIT_FETCH_WITH_CLI=true GIT_TERMINAL_PROMPT=0 \
        GIT_CONFIG_COUNT=1 \
        GIT_CONFIG_KEY_0="url.https://x-access-token:$(cat /run/secrets/dbadger_token)@github.com/highfar-projects/DBadger.insteadOf" \
        GIT_CONFIG_VALUE_0="https://github.com/highfar-projects/DBadger" \
    && if [ -n "${DBADGER_REV}" ]; then ref="--rev ${DBADGER_REV}"; else ref="--branch main"; fi \
    && cargo install --locked --git https://github.com/highfar-projects/DBadger $ref dbadger-cli \
    && strip /usr/local/cargo/bin/dbadger \
    && dbadger --version \
    && rm -rf /usr/local/cargo/registry/* /usr/local/cargo/git/*

# Claude Code(dev が書ける npm のグローバル領域に入れ、コンテナ内で自動更新できるようにする)
RUN npm install -g @anthropic-ai/claude-code \
    && npm cache clean --force

# git の HTTPS の push・pull に gh のログイン情報を使う(system の設定なので、rename-dev-user で名前を変えても効く)。
# VS Code を通さずにコンテナに入ったとき(docker exec、MulmoTerminal のセルなど)にも、共有ボリューム devbase-gh-config の
# ログインで push できるようにする。gh にログインしていなければ、この helper は何も返さず、git は次の helper
# (VS Code が中継するホストの認証など)を使う。
# Kani の大きなレイヤーより後に置き、ここを変えても前のレイヤーを取り直さずに済むようにする。
USER root
RUN git config --system credential.https://github.com.helper '!gh auth git-credential' \
    && git config --system credential.https://gist.github.com.helper '!gh auth git-credential'
USER dev
