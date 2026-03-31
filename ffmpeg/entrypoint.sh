#!/bin/bash
set -e

PUID=${PUID:-0}
PGID=${PGID:-0}

if [ "$PUID" -ne 0 ] || [ "$PGID" -ne 0 ]; then
    getent group  "$PGID" > /dev/null 2>&1 || groupadd -g "$PGID" encoder
    getent passwd "$PUID" > /dev/null 2>&1 || useradd -u "$PUID" -g "$PGID" -M -s /bin/bash encoder

    # Include GIDs of all DRI devices so the user retains GPU access
    dri_gids=$(stat -c%g /dev/dri/* 2>/dev/null | sort -u | tr '\n' ',')
    groups="${PGID},${dri_gids%,}"

    exec setpriv --reuid="$PUID" --regid="$PGID" --groups="$groups" /watch.sh
fi

exec /watch.sh
