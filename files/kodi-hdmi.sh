#!/bin/bash

KODI_USER="elrond"
MAX_RETRIES=3
RETRY_INTERVAL=5

# Detect HDMI connector dynamically
HDMI_CONNECTOR=$(ls /sys/class/drm/ | grep -E 'HDMI-A-[0-9]+$' | head -n1)
if [ -z "$HDMI_CONNECTOR" ]; then
    echo "No HDMI connector found"
    exit 1
fi

HDMI_STATUS="disconnected"

launch_kodi() {
    local attempt=1
    while [ $attempt -le $MAX_RETRIES ]; do
        echo "Launching Kodi (Attempt $attempt)"
        # Use exec and no & to let systemd track the process
        su - "$KODI_USER" -c "kodi-standalone"
        sleep "$RETRY_INTERVAL"
        attempt=$((attempt + 1))
    done
    echo "All $MAX_RETRIES attempts to launch Kodi failed"
    exit 1
}

while true; do
    CURRENT_HDMI_STATUS=$(cat /sys/class/drm/$HDMI_CONNECTOR/status)
    KODI_RUNNING=$(pgrep -u "$KODI_USER" kodi-standalone)

    if [ "$HDMI_STATUS" = "disconnected" ] && [ "$CURRENT_HDMI_STATUS" = "connected" ]; then
        echo "HDMI cable connected"
        launch_kodi
    elif [ "$CURRENT_HDMI_STATUS" = "connected" ] && [ -z "$KODI_RUNNING" ]; then
        echo "Kodi not running, relaunching..."
        launch_kodi
    fi

    if [ "$HDMI_STATUS" = "connected" ] && [ "$CURRENT_HDMI_STATUS" = "disconnected" ]; then
        echo "HDMI cable disconnected, stopping Kodi"
        pkill -u "$KODI_USER" kodi-standalone
    fi

    HDMI_STATUS="$CURRENT_HDMI_STATUS"
    sleep 5
done

