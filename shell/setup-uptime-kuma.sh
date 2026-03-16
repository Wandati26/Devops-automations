#!/usr/bin/env bash
# =============================================================================
# setup-uptime-kuma.sh — Install Uptime Kuma on the jabmo bastion host
#
# Uptime Kuma is a self-hosted uptime/HTTP monitoring tool. It runs as a
# Docker container on the bastion, performs HTTP(S) pings to configured
# monitors, and sends email/Slack/Teams/webhook alerts on failures.
#
# Access the UI via SSH tunnel (no new inbound port rule needed):
#   ssh -L 3001:localhost:3001 <BASTION_USER>@<BASTION_IP>
#   → open http://localhost:3001 in your browser
#
# Usage:
#   ./scripts/setup-uptime-kuma.sh <BASTION_IP> [BASTION_USER]
#
# Examples:
#   ./scripts/setup-uptime-kuma.sh 34.250.12.34
#   ./scripts/setup-uptime-kuma.sh 34.250.12.34 ubuntu
#   BASTION_IP=34.250.12.34 BASTION_USER=ec2-user ./scripts/setup-uptime-kuma.sh
#
# Prerequisites:
#   • SSH access to the bastion with the correct key (~/.ssh/<key>.pem)
#   • The bastion SG (sg-08763f2e791df0b05) must allow inbound SSH (port 22)
#   • Set SSH_KEY_FILE env var if your key is not the ssh-agent default:
#       export SSH_KEY_FILE=~/.ssh/jabmo-bastion.pem
# =============================================================================

set -euo pipefail

# ─── Configuration ────────────────────────────────────────────────────────────

BASTION_IP="${1:-${BASTION_IP:-}}"
BASTION_USER="${2:-${BASTION_USER:-ec2-user}}"
SSH_KEY_ARGS="${SSH_KEY_FILE:+-i "$SSH_KEY_FILE"}"
UPTIME_KUMA_VERSION="2" # Docker image tag: louislam/uptime-kuma:2 (latest stable: 2.2.1)
DATA_DIR="/opt/uptime-kuma/data"
CONTAINER_NAME="uptime-kuma"
PORT=3001

if [[ -z "$BASTION_IP" ]]; then
  echo "ERROR: Bastion IP is required."
  echo "Usage: $0 <BASTION_IP> [BASTION_USER]"
  echo "       BASTION_IP=x.x.x.x $0"
  exit 1
fi

SSH="ssh -o StrictHostKeyChecking=accept-new ${SSH_KEY_ARGS} ${BASTION_USER}@${BASTION_IP}"

echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "  Uptime Kuma — bastion setup"
echo "  Target: ${BASTION_USER}@${BASTION_IP}"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

# ─── Step 1: Install Docker ───────────────────────────────────────────────────
echo ""
echo "[1/4] Installing Docker..."
$SSH bash <<'ENDSSH'
set -euo pipefail

# Detect OS family
if command -v apt-get &>/dev/null; then
  # Debian / Ubuntu
  export DEBIAN_FRONTEND=noninteractive
  sudo apt-get update -qq
  sudo apt-get install -y -qq ca-certificates curl gnupg lsb-release
  sudo install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg \
    | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg --batch --yes
  sudo chmod a+r /etc/apt/keyrings/docker.gpg
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] \
    https://download.docker.com/linux/ubuntu $(lsb_release -cs) stable" \
    | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
  sudo apt-get update -qq
  sudo apt-get install -y -qq docker-ce docker-ce-cli containerd.io
elif command -v yum &>/dev/null; then
  # Amazon Linux 2 / RHEL / CentOS
  sudo yum install -y docker
else
  echo "ERROR: Unsupported OS — install Docker manually then re-run." >&2
  exit 1
fi

sudo systemctl enable --now docker
sudo usermod -aG docker "$(whoami)"
echo "Docker version: $(sudo docker --version)"
ENDSSH

echo "   ✓ Docker installed"

# ─── Step 2: Create data directory ───────────────────────────────────────────
echo ""
echo "[2/4] Creating data directory ${DATA_DIR}..."
$SSH bash <<ENDSSH
set -euo pipefail
sudo mkdir -p "${DATA_DIR}"
sudo chown -R "\$(id -un):\$(id -gn)" "$(dirname ${DATA_DIR})"
ENDSSH
echo "   ✓ Data dir: ${DATA_DIR}"

# ─── Step 3: Pull and start Uptime Kuma ──────────────────────────────────────
echo ""
echo "[3/4] Starting Uptime Kuma container..."
$SSH bash <<ENDSSH
set -euo pipefail

# Stop existing container if present
if sudo docker ps -a --format '{{.Names}}' | grep -q "^${CONTAINER_NAME}$"; then
  echo "   Stopping existing container..."
  sudo docker stop ${CONTAINER_NAME} && sudo docker rm ${CONTAINER_NAME}
fi

sudo docker pull louislam/uptime-kuma:${UPTIME_KUMA_VERSION}

sudo docker run -d \
  --name ${CONTAINER_NAME} \
  --restart unless-stopped \
  -p 127.0.0.1:${PORT}:3001 \
  -v ${DATA_DIR}:/app/data \
  louislam/uptime-kuma:${UPTIME_KUMA_VERSION}

echo "   Container status:"
sudo docker ps --filter "name=${CONTAINER_NAME}" --format "   ID={{.ID}} Status={{.Status}}"
ENDSSH

echo "   ✓ Uptime Kuma running on 127.0.0.1:${PORT} (localhost only)"

# ─── Step 4: Create systemd override so Docker starts container on boot ───────
echo ""
echo "[4/4] Ensuring container survives reboots..."
$SSH bash <<'ENDSSH'
# Docker's --restart=unless-stopped handles this, but Docker itself
# must start on boot (already handled by systemctl enable docker above).
sudo systemctl is-enabled docker && echo "   Docker starts on boot: yes"
ENDSSH

echo "   ✓ Container will restart automatically on reboot"

# ─── Summary ─────────────────────────────────────────────────────────────────
cat <<EOF

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  SETUP COMPLETE — Next steps
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

1. Open the Uptime Kuma UI via SSH tunnel (runs on port ${PORT}):

     ssh -L ${PORT}:localhost:${PORT} ${SSH_KEY_ARGS:-} ${BASTION_USER}@${BASTION_IP}
     → http://localhost:${PORT}

2. On first visit, create an admin account.

3. Add these monitors (Settings → Add New Monitor):

   a) Frontend availability
      Type:          HTTP(s)
      URL:           https://abm.jabmo.com
      Interval:      60 s
      Expected code: 200

   b) Backend health
      Type:          HTTP(s)
      URL:           https://api.abm.jabmo.com/jabmo-api/actuator/health
      Interval:      60 s
      Expected code: 200
      Keyword check: "UP"   ← matches Spring Boot Actuator JSON

   c) (Optional) DNS resolution
      Type:          DNS
      Hostname:      abm.jabmo.com
      Resolver:      8.8.8.8
      Expected IP:   (CloudFront IP — leave blank to just check resolution)

4. Configure a notification (Settings → Notifications):

   Email via SES SMTP:
     SMTP host:     email-smtp.eu-west-1.amazonaws.com
     Port:          587, STARTTLS
     Username:      (from TF_VAR_smtp_user / Secrets Manager)
     Password:      (from TF_VAR_smtp_password / Secrets Manager)
     From:          no-reply@jabmo.com
     To:            devops@jabmo.com

   Slack / Teams webhook:
     Settings → Notifications → Slack or Microsoft Teams
     Paste the incoming webhook URL

5. Enable the notification on each monitor you created.

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  Useful commands (run on bastion)
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  # View logs
  sudo docker logs -f ${CONTAINER_NAME}

  # Stop / start
  sudo docker stop ${CONTAINER_NAME}
  sudo docker start ${CONTAINER_NAME}

  # Update to latest Uptime Kuma
  sudo docker pull louislam/uptime-kuma:${UPTIME_KUMA_VERSION}
  sudo docker stop ${CONTAINER_NAME} && sudo docker rm ${CONTAINER_NAME}
  # Re-run the docker run command from step 3 above

  # Data is persisted in ${DATA_DIR} — safe across container recreations

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
EOF
