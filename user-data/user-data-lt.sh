#!/bin/bash
set -euo pipefail
exec > >(tee /var/log/user-data.log | logger -t user-data) 2>&1

export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y docker.io awscli cron

systemctl enable --now docker cron
usermod -aG docker ubuntu

mkdir -p /home/ubuntu/app-logs
chown ubuntu:ubuntu /home/ubuntu/app-logs
mkdir -p /opt/scripts

cat > /opt/scripts/upload_log.sh << 'EOF'
#!/bin/bash
set -euo pipefail
BUCKET="epithap-logs-0812"
PREFIX="logs"
LOG_FILE="/home/ubuntu/app-logs/access.log"
TIMESTAMP=$(date +%Y%m%d-%H%M%S)
HOSTNAME=$(hostname)
S3_KEY="${PREFIX}/access-${HOSTNAME}-${TIMESTAMP}.log"

if [ ! -s "${LOG_FILE}" ]; then
  exit 0
fi
aws s3 cp "${LOG_FILE}" "s3://${BUCKET}/${S3_KEY}"
EOF
chmod +x /opt/scripts/upload_log.sh

CRON_ENTRY="*/5 * * * * /opt/scripts/upload_log.sh >> /var/log/upload_log_cron.log 2>&1"
( crontab -l 2>/dev/null | grep -vF "/opt/scripts/upload_log.sh" || true; echo "${CRON_ENTRY}" ) | crontab -

docker run -d \
  --name training-app \
  --restart unless-stopped \
  -e DB_HOST=epithap-db.cgmfqzsug929.us-east-1.rds.amazonaws.com \
  -e DB_USER=admin \
  -e DB_PASS='admin123' \
  -e DB_NAME=training_db \
  -p 5000:5000 \
  -v /home/ubuntu/app-logs:/var/log/app \
  ghcr.io/epithap/seleksi-lks-cloud:latest
