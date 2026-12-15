# syntax = docker/dockerfile:1

# Must be >= 22.0.0: yt-dlp's EJS YouTube signature/n-challenge solver requires
# a Node >= 22 runtime (or Deno). On Node 20 the solver fails and YouTube returns
# only storyboard images, surfacing as "Requested format is not available".
ARG NODE_VERSION=22.24.0
FROM node:${NODE_VERSION}-slim AS base

LABEL fly_launch_runtime="Node.js"

WORKDIR /app

ENV NODE_ENV="production"


# Throw-away build stage to reduce size of final image
FROM base AS build

RUN apt-get update -qq && \
    apt-get install -y build-essential pkg-config python-is-python3

COPY --link .npmrc package-lock.json package.json ./
RUN npm ci

COPY --link . .


FROM base

# Bootstrap yt-dlp (fallback if startup upgrade fails). docker-entrypoint.sh upgrades
# to GitHub latest on each machine start when the version differs.
ARG YTDLP_VERSION=2026.03.17

# In a folder the node user owns, so yt-dlp -U works after the entrypoint drops root.
ENV PATH="/opt/yt-dlp:${PATH}"
RUN apt-get update -qq && \
    DEBIAN_FRONTEND=noninteractive apt-get upgrade -y && \
    apt-get install -y --no-install-recommends curl ca-certificates ffmpeg && \
    mkdir /opt/yt-dlp && \
    curl -fSL "https://github.com/yt-dlp/yt-dlp/releases/download/${YTDLP_VERSION}/yt-dlp_linux" \
      -o /opt/yt-dlp/yt-dlp && \
    chmod a+rx /opt/yt-dlp/yt-dlp && \
    chown -R node:node /opt/yt-dlp && \
    yt-dlp --version && \
    rm -rf /var/lib/apt/lists/*

# The bot runs node directly; npm and corepack only add their own advisories.
RUN rm -rf /usr/local/lib/node_modules /usr/local/bin/npm /usr/local/bin/npx /usr/local/bin/corepack

# Deno is yt-dlp's recommended (sandboxed) runtime for solving YouTube's
# signature/n-challenges. Preferring it keeps challenge-solving working
# independently of the app's Node version. Node 22 (the base image) stays as a
# fallback runtime via YTDLP_JS_RUNTIME below.
COPY --from=denoland/deno:bin /deno /usr/local/bin/deno
RUN chmod a+rx /usr/local/bin/deno && deno --version
ENV YTDLP_JS_RUNTIME=deno,node

COPY docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh
RUN sed -i 's/\r$//' /usr/local/bin/docker-entrypoint.sh && \
    chmod +x /usr/local/bin/docker-entrypoint.sh

COPY --from=build /app /app

# Shown by !version. CI passes these for the published image; on Fly the
# GIT_SHA/RELEASE_VERSION secrets override them at runtime.
ARG GIT_SHA=""
ARG RELEASE_VERSION=""
ENV GIT_SHA=${GIT_SHA} RELEASE_VERSION=${RELEASE_VERSION}

ENTRYPOINT ["/usr/local/bin/docker-entrypoint.sh"]
# node directly, not npm: a deploy's SIGTERM must reach it (src/index.js saves what's playing).
CMD [ "node", "src/index.js" ]
