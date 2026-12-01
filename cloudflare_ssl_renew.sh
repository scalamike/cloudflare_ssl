#!/bin/bash

#The script requires python3-certbot-dns-cloudflare
# Check if Certbot Cloudflare DNS plugin is installed
if ! certbot plugins 2>/dev/null | grep -q 'dns-cloudflare'; then
    echo -e "Cloudflare DNS plugin not found.\nPlease install it using:\n\ndnf install -y python3-certbot-dns-cloudflare"
    exit 1
else
    echo "Cloudflare DNS Certbot plugin is installed."
fi

DOMAIN="$1"

if [[ -z "$DOMAIN" ]]; then
    echo "Usage: $0 domain.com"
    exit 1
fi

ACCOUNT_USER=$(awk -v domain="$DOMAIN" '$1 == domain ":" {print $2; exit}' /etc/userdomains)

if [[ -z "$ACCOUNT_USER" ]]; then
    echo "Error: Domain $DOMAIN not found."
    exit 1
fi

USERDATA_FILE="/etc/spanel/userdata/user_$ACCOUNT_USER"

if [[ ! -f "$USERDATA_FILE" ]]; then
    echo "Error: Userdata file not found."
    exit 1
fi

CLOUDFLARE_API_TOKEN=$(jq -er '.cloudflare_key | select(type == "string" and length > 0)' "$USERDATA_FILE") || {
    echo "Error: Cloudflare token not found."
    exit 1
}

echo "Domain is $DOMAIN"
echo "User is $ACCOUNT_USER"
echo "Cloudflare token found."

# Create Cloudflare credentials directory
CREDENTIALS_DIR="/etc/letsencrypt/cloudflare_$ACCOUNT_USER"
CREDENTIALS_FILE="$CREDENTIALS_DIR/cloudflare.ini"

install -d -m 700 -o root -g root "$CREDENTIALS_DIR"

# Save Cloudflare API token
umask 077
printf 'dns_cloudflare_api_token = %s\n' "$CLOUDFLARE_API_TOKEN" > "$CREDENTIALS_FILE"

chmod 600 "$CREDENTIALS_FILE"
chown root:root "$CREDENTIALS_FILE"

# Issue or renew SSL certificate
certbot certonly \
    --dns-cloudflare \
    --dns-cloudflare-credentials "$CREDENTIALS_FILE" \
    --dns-cloudflare-propagation-seconds 30 \
    --cert-name "$DOMAIN" \
    -d "$DOMAIN" \
    -d "www.$DOMAIN" \
    -d "mail.$DOMAIN" \
    --force-renewal

if [[ $? -eq 0 ]]; then
    echo "SSL certificate successfully issued/renewed for $DOMAIN"
else
    echo "Error: SSL certificate operation failed for $DOMAIN"
    exit 1
fi
