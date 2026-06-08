#!/bin/bash
# =============================================================================
# Packer Script - Install NGINX
# Installs NGINX from official repo and configures defaults
# =============================================================================
set -euo pipefail

echo "=== Installing NGINX ==="

export DEBIAN_FRONTEND=noninteractive

# Add NGINX official repository
curl -fsSL https://nginx.org/keys/nginx_signing.key | gpg --dearmor -o /usr/share/keyrings/nginx-archive-keyring.gpg

echo "deb [signed-by=/usr/share/keyrings/nginx-archive-keyring.gpg] http://nginx.org/packages/ubuntu $(lsb_release -cs) nginx" \
    > /etc/apt/sources.list.d/nginx.list

apt-get update -y
apt-get install -y nginx

echo "=== Configuring NGINX defaults ==="

# Remove default configs
rm -f /etc/nginx/conf.d/default.conf
rm -f /etc/nginx/sites-enabled/default

# Create required directories
mkdir -p /var/log/nginx
mkdir -p /var/www/html
mkdir -p /etc/nginx/ssl
mkdir -p /etc/nginx/conf.d

# Set proper ownership
chown -R www-data:adm /var/log/nginx
chown -R www-data:www-data /var/www/html

# Create a default health check endpoint
cat > /var/www/html/health.html << 'EOF'
{"status": "healthy", "service": "webserver", "ami": "packer-built"}
EOF

# Create default nginx.conf (will be overwritten by Ansible)
cat > /etc/nginx/nginx.conf << 'NGINX'
user www-data;
worker_processes auto;
pid /run/nginx.pid;
error_log /var/log/nginx/error.log warn;

events {
    worker_connections 1024;
    multi_accept on;
}

http {
    sendfile on;
    tcp_nopush on;
    tcp_nodelay on;
    types_hash_max_size 2048;
    server_tokens off;

    include /etc/nginx/mime.types;
    default_type application/octet-stream;

    log_format main '$remote_addr - $remote_user [$time_local] "$request" '
                    '$status $body_bytes_sent "$http_referer" '
                    '"$http_user_agent" rt=$request_time';

    access_log /var/log/nginx/access.log main;

    gzip on;
    gzip_vary on;
    gzip_comp_level 6;
    gzip_types text/plain text/css application/json application/javascript text/xml;

    keepalive_timeout 65;
    client_max_body_size 10m;

    # SSL defaults
    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_prefer_server_ciphers on;
    ssl_session_cache shared:SSL:10m;
    ssl_session_timeout 10m;

    # Default server block
    server {
        listen 80 default_server;
        server_name _;

        root /var/www/html;
        index index.html health.html;

        location / {
            try_files $uri $uri/ =404;
        }

        location /health {
            alias /var/www/html/health.html;
            default_type application/json;
        }
    }

    include /etc/nginx/conf.d/*.conf;
}
NGINX

# Enable NGINX at boot (but don't start it during build)
systemctl enable nginx

echo "=== NGINX installation complete ==="
