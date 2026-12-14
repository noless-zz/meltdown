# The XR smoke test's machine (issue #2431, PLT-2, docs/decisions/0002-monado-in-ci.md):
# Monado with a simulated headset, Mesa's software Vulkan (lavapipe), Xvfb and Godot,
# installed once here instead of from the Ubuntu archive on every CI run, where a
# stalled mirror once ran the job into its 15-minute limit.
#
# CI names the image after this file and the Godot version
# (tools/xr_smoke_image_tag.sh), so a change here, or a new GODOT_VERSION in ci.yml,
# builds a new image and nothing else does.
FROM ubuntu:26.04

ARG GODOT_VERSION
LABEL org.opencontainers.image.source="https://github.com/noless-zz/meltdown"
LABEL org.opencontainers.image.description="Meltdown XR smoke test: Monado, lavapipe, Xvfb, Godot ${GODOT_VERSION}"

ENV DEBIAN_FRONTEND=noninteractive

# A slow mirror gives up after 30 s and is tried again, rather than hanging the build.
RUN printf '%s\n' \
		'Acquire::Retries "5";' \
		'Acquire::http::Timeout "30";' \
		'Acquire::https::Timeout "30";' \
		> /etc/apt/apt.conf.d/80-meltdown-retries

# The runtime and display as in decision 0002. The rest is what the job's steps use
# inside the container: git and git-lfs for checkout and the LFS cache, zstd for
# actions/cache, curl and unzip for the TwoVoIP fetch, python3 and procps for
# tools/xr_smoke.sh, xauth for xvfb-run, and the X11 libraries Godot loads.
RUN apt-get update \
	&& apt-get install -y --no-install-recommends \
		monado-service libopenxr1-monado mesa-vulkan-drivers xvfb xauth \
		ca-certificates curl unzip git git-lfs zstd python3 procps \
		libx11-6 libxcursor1 libxinerama1 libxrandr2 libxi6 libxext6 libxrender1 \
		libxkbcommon0 libfontconfig1 libgl1 \
	&& dpkg-query -W monado-service libopenxr1-monado mesa-vulkan-drivers xvfb \
	&& rm -rf /var/lib/apt/lists/*

RUN test -n "$GODOT_VERSION" \
	&& curl -fsSL --retry 3 --connect-timeout 30 --max-time 300 -o /tmp/godot.zip \
		"https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}/Godot_v${GODOT_VERSION}_linux.x86_64.zip" \
	&& unzip -q /tmp/godot.zip -d /tmp/godot \
	&& mv "/tmp/godot/Godot_v${GODOT_VERSION}_linux.x86_64" /usr/local/bin/godot \
	&& rm -rf /tmp/godot /tmp/godot.zip \
	&& godot --version
