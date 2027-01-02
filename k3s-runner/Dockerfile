# syntax=docker/dockerfile:1
# 手順の元の arc stage の上に、dotfiles 側で足すツール（node.sh の build_runner_image がビルドする）。
# 入れ方は元の Dockerfile と同じ: 版を固定し、元のイメージの fetch-release.sh が GitHub の公開する sha256 と照合する。
ARG BASE=gke-arc-runner:local-base
FROM ${BASE}
ARG LINTERLY_VERSION=0.3.3
USER root
RUN --mount=type=secret,id=gh_token,required=false \
    fetch-release.sh ousiassllc/Linterly '^linterly_[0-9.]+_linux_amd64[.]tar[.]gz$' /tmp/linterly.tgz "v${LINTERLY_VERSION}" \
    && tar -xzf /tmp/linterly.tgz -C /usr/local/bin --no-same-owner linterly && rm /tmp/linterly.tgz \
    && linterly version
USER runner
