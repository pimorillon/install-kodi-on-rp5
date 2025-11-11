#!/bin/bash
# Usage: sudo ./prep_rpi5_ethernet.sh /dev/sdX "kodi" "/home/user/.ssh/id_rsa.pub" "STATIC_IP" "GATEWAY" "DNS"
# Example for DHCP: leave STATIC_IP empty ""

set -e

SD_CARD="$1"
USERNAME="$2"
USERPUBKEY="$3"
STATIC_IP="$4"     # Leave empty for DHCPO
GATEWAY="$5"       # Required if STATIC_IP is set
DNS="$6"           # Required if STATIC_IP is set

BOOT_PART="${SD_CARD}1"
ROOT_PART="${SD_CARD}2"

if [ $# -lt 1 ]; then
    echo "Usage: sudo $0 <SD_DEVICE> [USERNAME] [USERPUBKEY] STATIC_IP GATEWAY DNS"
  echo "Example: sudo $0 /dev/sdd kodi raspberry /home/user/.ssh/id_rsa.pub 192.168.1.20 192.168.1.1 192.168.1.1"
  echo "For DHCP, leave STATIC_IP empty"
  exit 1
fi

if [[ $EUID -ne 0 ]]; then
    echo "This script should be run as root"
    exit
fi

echo "Mounting SD card partitions..."
mkdir -p /mnt/rpi-boot /mnt/rpi-root
mount "$BOOT_PART" /mnt/rpi-boot
mount "$ROOT_PART" /mnt/rpi-root

# -------------------------------
# Step 1: Create userconf to skip first boot wizard
# -------------------------------
echo "Creating user '$USERNAME'..."
sh -c "echo \"$USERNAME:$(openssl passwd -6 \"$USERNAME\")\" > /mnt/rpi-boot/userconf"
echo "Remember to change password after first connection"
mkdir -p /mnt/rpi-root/sudoers.d/
chmod 750 /mnt/rpi-root/sudoers.d/
echo "$USERNAME ALL=(ALL) NOPASSWD: ALL" > /mnt/rpi-root/etc/sudoers.d/010_$USERNAME-nopasswd
chmod 440 /mnt/rpi-root/etc/sudoers.d/010_$USERNAME-nopasswd

echo "[*] Installing SSH key for $USERNAME"
mkdir -p /mnt/rpi-root/home/$USERNAME/.ssh
chmod 700 /mnt/rpi-root/home/$USERNAME/.ssh

if [ -f "$USERPUBKEY" ]; then
  cat "$USERPUBKEY" > /mnt/rpi-root/home/$USERNAME/.ssh/authorized_keys 
  chmod 600 /mnt/rpi-root/home/$USERNAME/.ssh/authorized_keys
else
  echo "Warning: No SSH public key found at $USERPUBKEY"
fi

chown -R 1000:1000 /mnt/rpi-root/home/$USERNAME

# -------------------------------
# Step 2: Enable SSH via systemd
# -------------------------------
echo "Enabling SSH service..."
mkdir -p /mnt/rpi-root/etc/systemd/system/multi-user.target.wants/
ln -sf /usr/lib/systemd/system/ssh.service \
            /mnt/rpi-root/etc/systemd/system/multi-user.target.wants/ssh.service

# -------------------------------
# Step 3: Remove unwanted services
# -------------------------------
UNWANTED_SERVICES=(
    NetworkManager
    NetworkManager-wait-online
    dhcpcd
    cloud-init
    cloud-init-local
    cloud-init-main
    cloud-config
    cloud-final
)

for svc in "${UNWANTED_SERVICES[@]}"; do
    # Mask the service
    ln -sf /dev/null /mnt/rpi-root/etc/systemd/system/$svc.service || true

    # Remove any symlinks in multi-user.target.wants
    if [ -d /mnt/rpi-root/etc/systemd/system/multi-user.target.wants ]; then
        find /mnt/rpi-root/etc/systemd/system/multi-user.target.wants \
             -type l -name "$svc*.service" -exec rm -f {} \;
    fi

    # Remove any network-online.target.wants links
    if [ -d /mnt/rpi-root/etc/systemd/system/network-online.target.wants ]; then
        find /mnt/rpi-root/etc/systemd/system/network-online.target.wants \
             -type l -name "$svc*.service" -exec rm -f {} \;
    fi
done

# -------------------------------
# Step 4: Configure Ethernet static IP (optional)
# -------------------------------
mkdir -p /mnt/rpi-root/etc/systemd/network
rm -f /mnt/rpi-root/etc/systemd/network/*
NETWORK_FILE="/mnt/rpi-root/etc/systemd/network/10-eth.network"


cat > "$NETWORK_FILE" <<EOF
[Match]
Name=en*

[Network]
EOF

if [[ -n "$STATIC_IP" && -n "$GATEWAY" && -n "$DNS" ]]; then
cat >> "$NETWORK_FILE" <<EOF
Address=$STATIC_IP/24
Gateway=$GATEWAY
DNS=$DNS
IPv6AcceptRA=no
LinkLocalAddressing=no
DHCP=no
EOF
else
cat >> "$NETWORK_FILE" <<EOF
DHCP=yes
IPv6AcceptRA=no
LinkLocalAddressing=no
EOF
fi

# Enable systemd-networkd
ln -sf /usr/lib/systemd/system/systemd-networkd.service \
       /mnt/rpi-root/etc/systemd/system/multi-user.target.wants/systemd-networkd.service
ln -sf /usr/lib/systemd/system/systemd-networkd.service \
       /mnt/rpi-root/etc/systemd/system/dbus-org.freedesktop.network1.service


# -------------------------------
# Step 5: Clean up and unmount
# -------------------------------
echo "Unmounting partitions..."
umount $BOOT_PART 
umount $ROOT_PART 
rmdir /mnt/rpi-boot /mnt/rpi-root

echo "SD card prep complete! Pi will boot with user '$USERNAME', SSH enabled, Ethernet configured."
if [[ -n "$STATIC_IP" ]]; then
    echo "Static IP: $STATIC_IP"
else
    echo "DHCP: Pi will receive IP from router."
fi

