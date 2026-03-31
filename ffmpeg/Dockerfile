FROM ubuntu:24.04

RUN apt-get update && apt-get install -y \
    ffmpeg \
    inotify-tools \
    && rm -rf /var/lib/apt/lists/*

COPY entrypoint.sh /entrypoint.sh
COPY watch.sh /watch.sh
RUN chmod +x /entrypoint.sh /watch.sh

ENV WATCH_DIR=/watch \
    OUTPUT_DIR=/output \
    STABLE_TIME=60 \
    CHECK_INTERVAL=30 \
    KEEP_SOURCE=0 \
    VAAPI_DEVICE=/dev/dri/renderD128 \
    VIDEO_BITRATE=8M \
    PUID=0 \
    PGID=0

CMD ["/entrypoint.sh"]
