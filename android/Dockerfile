# devbase-android: devbase-rust に JDK 21 と Android SDK、Android CLI を足したイメージ。
# Android アプリのプロジェクト(okidar など)が使う。使わないプロジェクトは devbase-rust のままにする。
#
# SDK(cmdline-tools、platform-tools、platforms;android-34、build-tools;34.0.0)はイメージに入れる。
# イメージのレイヤーは全 Android プロジェクトで 1 回分しか保存されないので、プロジェクトごとに SDK の
# named volume を持つ必要はない(volume は作った時点のイメージの中身で固定され、ベースを更新しても古いまま残る)。
# Gradle のキャッシュ(~/.gradle)はイメージに入れず、プロジェクトをまたいで共有する named volume を使う。
FROM eclipse-temurin:21-jdk-jammy AS jdk

FROM ghcr.io/highfar-projects/devbase-rust:latest

USER root

# JDK 21(Debian bookworm の apt は JDK 17 までなので Temurin から持ってくる。jammy は bookworm より glibc が古いので動く)
COPY --from=jdk /opt/java/openjdk /opt/java/openjdk
ENV JAVA_HOME=/opt/java/openjdk
ENV ANDROID_HOME=/opt/android-sdk
ENV ANDROID_SDK_ROOT=${ANDROID_HOME}
ENV PATH=${JAVA_HOME}/bin:${ANDROID_HOME}/cmdline-tools/latest/bin:${ANDROID_HOME}/platform-tools:${PATH}

# ログインシェルでは /etc/profile が PATH を既定値に戻すので、profile.d で足し直す(rust/Dockerfile と同じ理由)
RUN printf '%s\n' \
        'for d in /opt/android-sdk/platform-tools /opt/android-sdk/cmdline-tools/latest/bin /opt/java/openjdk/bin; do' \
        '  case ":$PATH:" in *":$d:"*) ;; *) PATH="$d:$PATH" ;; esac' \
        'done' \
        'export PATH' \
        > /etc/profile.d/devbase-android.sh

RUN apt-get update && apt-get install -y --no-install-recommends usbutils \
    && rm -rf /var/lib/apt/lists/*

# Android CLI(Google の `android` コマンド。エージェント向けの SDK 管理・ドキュメント検索・実機操作など)。
# apt で入るのは小さなランチャーで、本体は下で dev として初回起動したときにダウンロードされる。
RUN install -d /etc/apt/keyrings \
    && curl -fsSL https://dl.google.com/linux/linux_signing_key.pub -o /etc/apt/keyrings/google.asc \
    && chmod 0644 /etc/apt/keyrings/google.asc \
    && echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/google.asc] https://dl.google.com/android/cli/latest/debian/ stable main" \
        > /etc/apt/sources.list.d/android-cli.list \
    && apt-get update && apt-get install -y --no-install-recommends android-cli \
    && rm -rf /var/lib/apt/lists/*

# SDK 置き場と ~/.gradle は先に dev の持ち物として作っておく(あとから chown -R するとレイヤーが複製される)。
# 空の named volume を ~/.gradle にマウントしたとき、docker がこの所有者を引き継ぐ。
# (rename-dev-user でホームを移しても、中身ごと移るので所有者は dev のまま)
RUN mkdir -p "${ANDROID_HOME}" /home/dev/.gradle \
    && chown dev:dev "${ANDROID_HOME}" /home/dev/.gradle

USER dev

ARG CMDLINE_TOOLS=11076708
RUN mkdir -p "${ANDROID_HOME}/cmdline-tools" \
    && cd "${ANDROID_HOME}/cmdline-tools" \
    && wget -q "https://dl.google.com/android/repository/commandlinetools-linux-${CMDLINE_TOOLS}_latest.zip" -O tools.zip \
    && unzip -q tools.zip && rm tools.zip \
    && mv cmdline-tools latest \
    && yes | sdkmanager --licenses >/dev/null \
    && sdkmanager "platform-tools" "platforms;android-34" "build-tools;34.0.0" \
    && rm -rf "${HOME}/.android/cache"

# Android CLI の本体(約 275 MB)は ~/.android/cli と ~/.android/bin に置かれる。ホームに置くと、rename-dev-user で
# ホームを移したときにプロジェクトごとのレイヤーへ複製されるので、実体は /opt/android-cli に置いてリンクにする。
# ~/.androidrc は毎回付けるオプション。利用状況の送信を止める。
# analytics.settings には利用者の識別子が入るので、イメージに残さない(コンテナごとに作り直される)。
USER root
RUN install -d -o dev -g dev /opt/android-cli /opt/android-cli/cli /opt/android-cli/bin
USER dev
RUN mkdir -p "${HOME}/.android" \
    && ln -s /opt/android-cli/cli "${HOME}/.android/cli" \
    && ln -s /opt/android-cli/bin "${HOME}/.android/bin" \
    && echo '--no-metrics' > "${HOME}/.androidrc" \
    && android --version \
    && rm -rf "${HOME}/.android/analytics.settings" "${HOME}/.cache/JNA"
