#!/bin/bash
# =============================================================================
# Packer Script - Cleanup
# Clean caches, remove temp files, zero disk for AMI compression
# =============================================================================
set -euo pipefail

echo "=== Cleaning up for AMI creation ==="

# Clean apt cache
apt-get autoremove -y
apt-get autoclean -y
apt-get clean

# Remove apt lists
rm -rf /var/lib/apt/lists/*

# Remove tmp files
rm -rf /tmp/*
rm -rf /var/tmp/*

# Clean cloud-init
cloud-init clean --logs 2>/dev/null || true

# Remove SSH host keys (will be regenerated on first boot)
rm -f /etc/ssh/ssh_host_*

# Clean user histories
rm -f /root/.bash_history
rm -f /home/*/.bash_history

# Remove authorized keys
rm -f /root/.ssh/authorized_keys
rm -f /home/*/.ssh/authorized_keys

# Clean logs
find /var/log -type f -name "*.log" -exec truncate -s 0 {} \;
find /var/log -type f -name "*.gz" -delete
find /var/log -type f -name "*.[0-9]" -delete

# Truncate audit logs
truncate -s 0 /var/log/audit/audit.log 2>/dev/null || true

# Remove Packer uploaded scripts
rm -f /tmp/script_*.sh

# Zero out free space for better AMI compression
echo "=== Zeroing free space (this may take a while) ==="
dd if=/dev/zero of=/EMPTY bs=1M 2>/dev/null || true
rm -f /EMPTY

# Sync filesystem
sync

echo "=== Cleanup complete ==="
