#!/bin/bash
# Script to copy Widevine CDM to Kodi after updates

KODI_CDM="/home/elrond/.kodi/cdm"
WIDEVINE_SRC="/opt/WidevineCdm/_platform_specific/linux_arm64"

# Create Kodi CDM folder if it doesn't exist
mkdir -p "$KODI_CDM"

# Copy Widevine files
cp -u "$WIDEVINE_SRC/libwidevinecdm.so" "$KODI_CDM/"
cp -u /opt/WidevineCdm/manifest.json "$KODI_CDM/"

# Fix permissions
chmod 644 "$KODI_CDM/libwidevinecdm.so"
chmod 644 "$KODI_CDM/manifest.json"
chown -R elrond:elrond "$KODI_CDM" 

