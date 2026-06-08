#!/bin/bash
# =============================================================================
# Packer Script - Install Base Packages
# Installs base packages, configures sysctl, sets up users
# =============================================================================
set -euo pipefail

echo "=== Installing base packages ==="

export DEBIAN_FRONTEND=noninteractive

# Update system
apt-get update -y
apt-get upgrade -y -o Dpkg::Options::="--force-confdef" -o Dpkg::Options::="--force-confold"

# Install essential packages
apt-get install -y \
    curl \
    wget \
    vim \
    htop \
    unzip \
    jq \
    net-tools \
    dnsutils \
    git \
    software-properties-common \
    apt-transport-https \
    ca-certificates \
    gnupg \
    lsb-release \
    chrony \
    fail2ban \
    ufw \
    auditd \
    unattended-upgrades \
    python3 \
    python3-pip \
    python3-venv \
    awscli \
    cloud-init \
    rsync \
    lsof \
    strace \
    tcpdump \
    sysstat

echo "=== Installing Node Exporter for monitoring ==="

NODE_EXPORTER_VERSION="1.7.0"
wget -q "https://github.com/prometheus/node_exporter/releases/download/v${NODE_EXPORTER_VERSION}/node_exporter-${NODE_EXPORTER_VERSION}.linux-amd64.tar.gz" -O /tmp/node_exporter.tar.gz
tar -xzf /tmp/node_exporter.tar.gz -C /tmp
mv "/tmp/node_exporter-${NODE_EXPORTER_VERSION}.linux-amd64/node_exporter" /usr/local/bin/
chmod +x /usr/local/bin/node_exporter

# Create node_exporter user
useradd --no-create-home --shell /bin/false node_exporter || true

# Create systemd service
cat > /etc/systemd/system/node_exporter.service << 'EOF'
[Unit]
Description=Prometheus Node Exporter
After=network-online.target

[Service]
User=node_exporter
Group=node_exporter
Type=simple
ExecStart=/usr/local/bin/node_exporter \
    --collector.systemd \
    --collector.processes

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable node_exporter

echo "=== Configuring sysctl hardening ==="

cat > /etc/sysctl.d/99-hardening.conf << 'EOF'
# Network hardening
net.ipv4.ip_forward = 0
net.ipv4.conf.all.send_redirects = 0
net.ipv4.conf.default.send_redirects = 0
net.ipv4.conf.all.accept_source_route = 0
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.all.secure_redirects = 0
net.ipv4.conf.all.log_martians = 1
net.ipv4.icmp_echo_ignore_broadcasts = 1
net.ipv4.conf.all.rp_filter = 1
net.ipv6.conf.all.accept_redirects = 0

# Kernel hardening
kernel.randomize_va_space = 2
kernel.sysrq = 0

# File system hardening
fs.suid_dumpable = 0
EOF

sysctl --system

echo "=== Creating deploy user ==="

useradd -m -s /bin/bash -G sudo deploy || true
mkdir -p /home/deploy/.ssh
chmod 700 /home/deploy/.ssh
chown -R deploy:deploy /home/deploy/.ssh

echo "=== Base installation complete ==="
