#!/bin/bash
set -euo pipefail
exec > >(tee /var/log/user-data.log | logger -t user-data) 2>&1

dnf update -y
dnf install -y docker cronie
systemctl enable --now docker crond
usermod -aG docker ec2-user

mkdir -p /home/ec2-user/app-logs
chown ec2-user:ec2-user /home/ec2-user/app-logs
mkdir -p /opt/scripts

cat > /opt/scripts/upload_log.sh << 'EOF'
#!/bin/bash
set -euo pipefail
BUCKET="epithap-logs-0812"
PREFIX="logs"
LOG_FILE="/home/ec2-user/app-logs/access.log"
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
  -v /home/ec2-user/app-logs:/var/log/app \
  ghcr.io/epithap/seleksi-lks-cloud:latest
