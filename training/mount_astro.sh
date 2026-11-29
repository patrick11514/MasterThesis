#!/usr/bin/env bash
# mount_astro.sh
# Mounts the Astro SMB share (10.10.10.236) using high-performance kernel CIFS.
# Much faster than GNOME GVFS FUSE mounts.

set -euo pipefail

SERVER="10.10.10.236"
SHARE="Astro"
MOUNT_POINT="/mnt/astro"
READ_ONLY=1
SMB_USER=""

print_usage() {
    cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Options:
  -m, --mount-point DIR   Target mount directory (default: /mnt/astro)
  -s, --server IP         Server address (default: 10.10.10.236)
  --share NAME            SMB share name (default: Astro)
  --ro                    Mount as read-only via guest login (default)
  --rw                    Mount as read-write (prompts for SMB credentials)
  -U, --user USER         SMB username for --rw mode (default: prompts with \$USER)
  -u, --unmount           Unmount the share
  -h, --help              Show this help message

Examples:
  ./mount_astro.sh
  ./mount_astro.sh --rw
  ./mount_astro.sh --rw -U myuser
  ./mount_astro.sh --unmount
  ./mount_astro.sh -m /mnt/nas_astro
EOF
}

UNMOUNT=0

while [[ $# -gt 0 ]]; do
    case "$1" in
        -m|--mount-point)
            MOUNT_POINT="$2"
            shift 2
            ;;
        -s|--server)
            SERVER="$2"
            shift 2
            ;;
        --share)
            SHARE="$2"
            shift 2
            ;;
        --ro)
            READ_ONLY=1
            shift
            ;;
        --rw)
            READ_ONLY=0
            shift
            ;;
        -U|--user)
            SMB_USER="$2"
            shift 2
            ;;
        -u|--unmount)
            UNMOUNT=1
            shift
            ;;
        -h|--help)
            print_usage
            exit 0
            ;;
        *)
            echo "Unknown option: $1"
            print_usage
            exit 1
            ;;
    esac
done

if [[ "$UNMOUNT" -eq 1 ]]; then
    if mountpoint -q "$MOUNT_POINT"; then
        echo "[+] Unmounting $MOUNT_POINT..."
        sudo umount "$MOUNT_POINT"
        echo "[+] Successfully unmounted $MOUNT_POINT"
    else
        echo "[-] $MOUNT_POINT is not mounted."
    fi
    exit 0
fi

# Check if already mounted
if mountpoint -q "$MOUNT_POINT"; then
    echo "[!] $MOUNT_POINT is already mounted."
    echo "    To unmount, run: $(basename "$0") --unmount"
    exit 0
fi

# Ensure mount point exists
if [[ ! -d "$MOUNT_POINT" ]]; then
    echo "[+] Creating mount directory: $MOUNT_POINT"
    sudo mkdir -p "$MOUNT_POINT"
fi

# Build mount options:
# - uid/gid: map files to current user
# - rsize=1048576: 1 MB read buffer size for maximum throughput on multi-MB FITS frames
# - cache=loose,actimeo=60: client-side metadata caching to avoid network round-trips
# - iocharset=utf8: proper unicode filename support
BASE_OPTS="uid=$(id -u),gid=$(id -g),iocharset=utf8,file_mode=0777,dir_mode=0777,rsize=1048576,cache=loose,actimeo=60"
CRED_FILE=""

cleanup() {
    if [[ -n "$CRED_FILE" && -f "$CRED_FILE" ]]; then
        rm -f "$CRED_FILE"
    fi
}
trap cleanup EXIT

if [[ "$READ_ONLY" -eq 1 ]]; then
    MOUNT_OPTS="guest,ro,${BASE_OPTS}"
    echo "[+] Mounting //$SERVER/$SHARE to $MOUNT_POINT as read-only (Kernel CIFS, guest)..."
else
    if [[ -z "$SMB_USER" ]]; then
        read -rp "SMB Username [${USER}]: " SMB_USER
        SMB_USER="${SMB_USER:-$USER}"
    fi
    read -rsp "SMB Password for ${SMB_USER}@${SERVER}: " SMB_PASS
    echo ""

    CRED_FILE="$(mktemp)"
    chmod 600 "$CRED_FILE"
    printf 'username=%s\npassword=%s\n' "$SMB_USER" "$SMB_PASS" > "$CRED_FILE"
    unset SMB_PASS

    MOUNT_OPTS="credentials=${CRED_FILE},rw,wsize=1048576,${BASE_OPTS}"
    echo "[+] Mounting //$SERVER/$SHARE to $MOUNT_POINT as read-write (Kernel CIFS, user: $SMB_USER)..."
fi

sudo mount -t cifs "//$SERVER/$SHARE" "$MOUNT_POINT" -o "$MOUNT_OPTS"
cleanup

if mountpoint -q "$MOUNT_POINT"; then
    MODE_LABEL="read-only"
    if [[ "$READ_ONLY" -eq 0 ]]; then
        MODE_LABEL="read-write"
    fi
    echo "[✔] Successfully mounted //$SERVER/$SHARE -> $MOUNT_POINT ($MODE_LABEL)"
    echo ""
    echo "You can now run find_airplanes.py with:"
    echo "  python find_airplanes.py --target-dir $MOUNT_POINT/PROJECTS/GLOBAL_TRASH --workers 32 ..."
fi
