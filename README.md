# devbase

highfar-projects の dev container が共通で使うベースイメージ。

同じ道具(Rust、Node、gh、Claude Code など)をプロジェクトごとの Dockerfile で入れると、中身は同じでも別々のレイヤーとして保存され、
プロジェクトの数だけストレージを使う。共通の部分をここに 1 つにまとめ、各プロジェクトは `FROM` で上に固有のものだけを足す。
共通部分のレイヤーは 1 回分しか保存されない。

## イメージ

| イメージ | 中身 |
|---|---|
| `ghcr.io/highfar-projects/devbase-rust:latest` | Debian bookworm、Rust stable(clippy、rustfmt)、Kani(Rust の形式検証。検証バンドルは `KANI_HOME=/usr/local/kani`)、`sweep-incremental`(古い incremental の片付け、後述)、Node.js 22 と pnpm(corepack)、gh、Claude Code(npm、`/usr/local/share/npm-global`)、build-essential・pkg-config・libssl-dev・psql・git・jq・ripgrep など、作業ユーザー `dev`(UID/GID 1000、パスワードなしの sudo) |
| `ghcr.io/highfar-projects/devbase-rust-gcp:latest` | `devbase-rust` に Google Cloud CLI(gcloud)を足したもの。GCP を使うプロジェクト(grucha、mekoh-lab)だけが使う |
| `ghcr.io/highfar-projects/devbase-android:latest` | `devbase-rust` に JDK 21(Temurin、`/opt/java/openjdk`)と Android SDK(`/opt/android-sdk`: cmdline-tools、platform-tools、`platforms;android-34`、`build-tools;34.0.0`、ライセンス承認済み)、usbutils を足したもの。Android アプリのプロジェクト(okidar など)だけが使う。`~/.gradle` は dev の持ち物として作ってある |

`latest` のほかに、作った日付のタグ(`20261207` など)も付ける。

## 使い方

```dockerfile
FROM ghcr.io/highfar-projects/devbase-rust:latest

USER root
# 作業ユーザーの名前を変えたいとき(例: vscode)。小さなレイヤーで済む
RUN rename-dev-user vscode
RUN apt-get update && apt-get install -y --no-install-recommends <固有のパッケージ> && rm -rf /var/lib/apt/lists/*

USER vscode
```

守ること:

- `/usr/local/cargo`・`/usr/local/rustup` に `chown -R` しない。ベースで UID 1000 の持ち物にしてある。chown するとツールチェーン丸ごとの複製がレイヤーに残る。
- ベースに PATH を足すときは、`ENV` だけでなく `/etc/profile.d/devbase-<名前>.sh` でも足す。ログインシェル(`bash -l`)は Debian の `/etc/profile` で PATH が既定値に戻り、`ENV` で足した分が消える。
- Rust・Node・gh・Claude Code を入れ直さない。devcontainer の feature(`node`、`rust`、`github-cli`)も使わない。
- `cargo install` のあとは `/usr/local/cargo/registry/*` と `/usr/local/cargo/git/*` を消す。ダウンロードしたものはボリュームに置く。
- 下に書く共有ボリューム(cargo の registry と git、npm のグローバル領域、gh のログイン情報)は、どのプロジェクトでもマウントする。
  npm のグローバル領域をマウントしないと、Claude Code の自動更新がコンテナごとの書き込み層にたまり(1 GB 近くになったものがあった)、
  作り直すたびに消えてまたダウンロードされる。
- Rust のプロジェクトは `"postStartCommand": "sweep-incremental /workspaces/<プロジェクト>"` を書く(「片付け」の節)。
- 同じリポジトリで並べて作業するときは、別の場所に clone し直さず、git worktree をリポジトリの中(`.trial/t1` など)に作り、
  1 つの dev container の中で使う。別のフォルダで dev container を開くと、そのフォルダ用のイメージ(`vsc-<フォルダ名>-…`、
  compose なら `<フォルダ名>_devcontainer-…`)がもう 1 つ作られ、プロジェクト固有のレイヤーがクローンの数だけ保存される。
  compose の `name:` を固定しているプロジェクトでは、2 つめのクローンが 1 つめのコンテナとボリュームを取り合う。
- cargo の registry と git は、全プロジェクトで次の名前のボリュームを共有する。compose なら
  ```yaml
  volumes:
    cargo-registry:
      name: devbase-cargo-registry
    cargo-git:
      name: devbase-cargo-git
  ```
  devcontainer.json の `mounts` なら `source=devbase-cargo-registry,target=/usr/local/cargo/registry,type=volume`。

Claude Code は日々新しくなるので固定しない。npm のグローバル領域(`/usr/local/share/npm-global`)は、全プロジェクトで次の名前のボリュームを共有する。
空のボリュームは、最初の 1 回だけイメージの中身(Claude Code が入った状態)で初期化される。以降は、どのプロジェクトのコンテナが自動更新しても同じ 1 つが更新され、作り直しても残る。
ベースを作り直しても、できあがったボリュームの中身は入れ替わらない(更新は Claude Code の自動更新に任せる)。compose なら
```yaml
services:
  dev:
    volumes:
      - npm-global:/usr/local/share/npm-global
volumes:
  npm-global:
    name: devbase-npm-global
```
devcontainer.json の `mounts` なら `source=devbase-npm-global,target=/usr/local/share/npm-global,type=volume`。

gh のログイン情報(`~/.config/gh`)も、全プロジェクトで次の名前のボリュームを共有すると、1 回のログインで済む(作り直しても残る)。
中身はアクセストークンなので、同じボリュームを使うコンテナはすべて同じ GitHub アカウントの権限を持つ。別のアカウントを使うプロジェクトは共有しない。compose なら
```yaml
services:
  dev:
    volumes:
      - gh-config:/home/vscode/.config/gh
volumes:
  gh-config:
    name: devbase-gh-config
```
作業ユーザー名を変えたときは、マウント先のホームの部分も合わせる。

GCP を使うプロジェクトは `FROM ghcr.io/highfar-projects/devbase-rust-gcp:latest` とし、gcloud を自分の Dockerfile で入れない
(入れると、gcloud の分がプロジェクトごとに別のレイヤーとして保存される)。GCP を使わないプロジェクトは `devbase-rust` のままにする。
gcloud のログイン情報を作り直しても残したいときは、プロジェクト専用の named volume を `~/.config/gcloud` にマウントする
(例: `source=<プロジェクト>-gcloud-config,target=/home/vscode/.config/gcloud,type=volume`)。
本番とステージングの両方の権限を持つアカウントでログインするなら、gcloud の設定(configuration)でプロジェクトを固定して使う。

Android アプリのプロジェクトは `FROM ghcr.io/highfar-projects/devbase-android:latest` とし、JDK や Android SDK、Node、Claude Code を自分の Dockerfile で入れない。
SDK はイメージに入っているので、SDK 用の named volume は作らない(volume は作った時点の中身で固定され、ベースを更新しても古いまま残る)。
Gradle のキャッシュは、全 Android プロジェクトで次の名前のボリュームを共有する。compose なら
```yaml
services:
  dev:
    volumes:
      - gradle-home:/home/vscode/.gradle
volumes:
  gradle-home:
    name: devbase-gradle-home
```
`compileSdk` が 34 より新しいなど、イメージに無い SDK パッケージが要るプロジェクトは、Gradle(AGP)が足りない分を `/opt/android-sdk` に自動で入れる。
そのぶんはコンテナの中にだけ入る。多くのプロジェクトが同じ版を要るようになったら、`android/Dockerfile` の `sdkmanager` の行に足す。

### Loom を使うプロジェクト

[Loom](https://github.com/highfar-projects/Loom) の loom_server は Loom の dev container で動かし、各プロジェクトは自分の dev container から MCP(`loom_mcp`)で呼ぶ。
同時にいくつのプロジェクトからでも使える。つなぎ方は次の 2 つで決まっている(詳しくは Loom の README「他のプロジェクトの dev container から使う」)。

- **ネットワーク**: 全プロジェクトで、名前を固定した docker ネットワーク `devbase-loom` を共有する。Loom の dev container は `loom` という名前で参加するので、`http://loom:5200/graphql` で届く。
  どちらのコンテナが先に起動してもよいよう、`devcontainer.json` の `initializeCommand`(ホストで実行される)で、無ければ作る:
  `docker network inspect devbase-loom >/dev/null 2>&1 || docker network create devbase-loom`
- **パス**: プロジェクトはホストの `~/workspace/<名前>` に置き、dev container では `/workspaces/<名前>`(dev container の既定)に置く。
  Loom の dev container は `~/workspace` を `/workspaces` にマウントするので、MCP の `workspaceRoot`(例 `/workspaces/my-project`。git worktree ならそのフォルダ)を loom_server が同じパスで開ける。

compose なら
```yaml
services:
  dev:
    volumes:
      # loom_mcp を使うため、Loom のリポジトリを読み取り専用で見る
      - ${HOME}/workspace/Loom:/opt/loom:ro
    networks: [default, devbase-loom]
networks:
  devbase-loom:
    external: true
```
`.mcp.json` の `loom` は `command` を `/opt/loom/Loom.Rust/target/release/loom_mcp`、`env` の `LOOM_GRAPHQL_URL` を `http://loom:5200/graphql` にする。
loom_server には認証が無く、`devbase-loom` に参加したコンテナは GraphQL を直接呼べる。信頼できるプロジェクトだけを参加させる。

## 作り直す

`rust/` を変えて main に push すると、GitHub Actions(`.github/workflows/publish.yml`)が作り直して ghcr.io に push する。
Rust や Claude Code を新しくしたいだけのときは、Actions の画面から `publish` を手動で実行する。
`devbase-android` は `.github/workflows/publish-android.yml` が作る。`android/` を変えたときと、`publish` が成功したあとに自動で動く。
`devbase-rust-gcp` は `.github/workflows/publish-gcp.yml` が作る。`gcp/` を変えたときと、`publish` が成功したあとに自動で動く。

ベースを作り直したら、各プロジェクトの dev container も作り直す(Rebuild Container)。
一部のプロジェクトだけを作り直すと、古いベースと新しいベースの両方が残り、そのあいだは共有されない。
作り直しが要るものは `scripts/stale.sh --pull` で分かる(ベースの最新を取ってきて、その上に作られていないイメージと、それを使うコンテナを挙げる)。
何も出なくなったら `scripts/prune.sh` で古いものを片付ける。

## 取ってくる(pull)

パッケージは公開なので、ログインしなくても pull できる。

このマシンでローカルにビルドしたい(push を待たない)ときは:

```sh
docker build -t ghcr.io/highfar-projects/devbase-rust:latest rust
docker build -t ghcr.io/highfar-projects/devbase-rust-gcp:latest gcp   # rust の後に
docker build -t ghcr.io/highfar-projects/devbase-android:latest android   # rust の後に
```

## 片付け

### ビルドの途中結果(incremental)

cargo の `target/<プロファイル>/incremental/` は、フラグやテスト対象の組み合わせごとに増え、使われなくなっても残る
(Loom では target の半分近くがこれだった)。`sweep-incremental` は、しばらく使っていないものを消す。
使っているものは毎回のビルドで更新されるので消えない。消したものは、次に要るビルドが作り直す。

```sh
sweep-incremental -n /workspaces/<プロジェクト>   # 消す対象と大きさを見るだけ
sweep-incremental /workspaces/<プロジェクト>      # 消す(既定は 3 日以上使われていないもの)
SWEEP_INCREMENTAL_DAYS=7 sweep-incremental /workspaces/<プロジェクト>
```

コンテナを起動するたびに片付けるなら、devcontainer.json に `"postStartCommand": "sweep-incremental /workspaces/<プロジェクト>"` を書く。

依存クレートのデバッグ情報も target を大きくする。自分のクレートのデバッグ情報は残したまま、依存クレートだけ外すには
ワークスペースの Cargo.toml に次を書く(ブレークポイントやステップ実行は自分のクレートで使えるまま)。

```toml
[profile.dev.package."*"]
debug = false
```

### イメージとビルドキャッシュ

`scripts/prune.sh` は、どのコンテナも使っていないイメージ(名前の外れた古い版を含む)と、ビルドキャッシュを消す。
ボリューム(ソースやデータベース、Claude Code の設定が入っている)には触らない。実行前に消える対象を表示して確かめる。
