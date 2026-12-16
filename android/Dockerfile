# devbase-android: devbase-rust に JDK 21 と Android SDK を足したイメージ。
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
