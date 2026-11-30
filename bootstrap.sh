#!/bin/bash
# Pas de set -x : il écrirait le secret dans les logs.
set -euo pipefail

ENV="${environment}"
PARAM="/${project}/${environment}/app_secret"
REGION="${region}"

dnf install -y nginx

# Lecture du secret grâce au profil IAM
for i in $(seq 1 10); do
  SECRET=$(aws ssm get-parameter --name "$PARAM" --with-decryption \
    --query Parameter.Value --output text --region "$REGION" 2>/dev/null) && break
  sleep 5
done

if [ -n "$${SECRET:-}" ]; then
  install -d -m 700 /etc/${project}
  printf '%s' "$SECRET" > /etc/${project}/app_secret
  chmod 600 /etc/${project}/app_secret
  LOADED="oui"
  FINGERPRINT=$(printf '%s' "$SECRET" | sha256sum | cut -c1-8)
else
  LOADED="non"
  FINGERPRINT="-"
fi
unset SECRET

# Identifiant de l'instance via IMDSv2 (jeton obligatoire)
TOKEN=$(curl -s -X PUT "http://169.254.169.254/latest/api/token" \
  -H "X-aws-ec2-metadata-token-ttl-seconds: 60")
INSTANCE_ID=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" \
  http://169.254.169.254/latest/meta-data/instance-id)

cat > /usr/share/nginx/html/index.html <<HTML
<!doctype html>
<html lang="fr">
<head><meta charset="utf-8"><title>NovaSphere Status - $ENV</title></head>
<body style="font-family:sans-serif;max-width:40em;margin:3em auto">
  <h1>NovaSphere Status</h1>
  <p>Statut : <strong>${status_message}</strong></p>
  <p>Environnement : <strong>$ENV</strong></p>
  <p>Instance : $INSTANCE_ID</p>
  <p>Secret chargé : <strong>$LOADED</strong> (empreinte : $FINGERPRINT)</p>
</body>
</html>
HTML

systemctl enable --now nginx
