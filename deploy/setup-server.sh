#!/usr/bin/env bash
# One-time setup: server pulls public GitHub main, no SSH key or GitHub secret.
set -euo pipefail
umask 022
[[ "$(id -u)" == 0 ]] || { echo 'Run as root.' >&2; exit 1; }
site=/var/www/cnvalues
remote=https://github.com/ZJY-HSBL/CNValues.git
host=cnvalues.haishengbulang.cn
conf=/etc/nginx/conf.d/cnvalues-domain.conf
for cmd in git nginx systemctl flock stat runuser; do command -v "$cmd" >/dev/null || { echo "Missing $cmd" >&2; exit 1; }; done
nginx -t
mkdir -p /var/www
[[ ! -L "$site" ]] || exit 1
if [[ ! -e "$site" ]]; then
  git -c core.hooksPath=/dev/null clone --depth 1 --branch main "$remote" "$site"
fi
[[ -d "$site/.git" && ! -L "$site/.git" ]] || { echo 'Existing site is not a Git checkout.' >&2; exit 1; }
owner="$(stat -c %U "$site")"
[[ "$owner" =~ ^[a-zA-Z_][a-zA-Z0-9_-]*$ ]] || exit 1
[[ "$(stat -c %U "$site/.git")" == "$owner" ]] || { echo 'Git ownership mismatch.' >&2; exit 1; }
cat > /usr/local/bin/cnvalues-pull <<'PULL'
#!/usr/bin/env bash
set -euo pipefail
export GIT_TERMINAL_PROMPT=0
cd /var/www/cnvalues
exec 9> .git/cnvalues-pull.lock
flock -w 30 9
remote="$(git config --get remote.origin.url)"
[[ "$remote" == https://github.com/ZJY-HSBL/CNValues.git || "$remote" == https://github.com/ZJY-HSBL/CNValues ]] || { echo 'Unexpected remote.' >&2; exit 1; }
[[ "$(git symbolic-ref --short HEAD)" == main ]] || exit 1
[[ -z "$(git status --porcelain --untracked-files=no)" ]] || { echo 'Local tracked changes; stopping.' >&2; exit 1; }
git -c core.hooksPath=/dev/null -c protocol.file.allow=never pull --ff-only origin main
test -s index.html && test -s quiz.html && test -s results.html
git log -1 --oneline
PULL
chown root:root /usr/local/bin/cnvalues-pull
chmod 0755 /usr/local/bin/cnvalues-pull
runuser -u "$owner" -- /usr/local/bin/cnvalues-pull
nginx_dump="$(nginx -T 2>/dev/null)"
if ! grep -Eq '^[[:space:]]*server_name[[:space:]]+([^;]*[[:space:]])?cnvalues\.haishengbulang\.cn([[:space:];]|$)' <<< "$nginx_dump"; then
  [[ ! -e "$conf" ]] || { echo "Existing $conf needs inspection." >&2; exit 1; }
  cat > "$conf" <<'NGINX'
server {
    listen 80;
    server_name cnvalues.haishengbulang.cn;
    root /var/www/cnvalues;
    index index.html;
    charset utf-8;
    location / { try_files $uri $uri/ =404; }
    location ~ /\. { deny all; }
}
NGINX
  if ! nginx -t; then rm -f "$conf"; exit 1; fi
  systemctl reload nginx
fi
cat > /etc/systemd/system/cnvalues-pull.service <<UNIT
[Unit]
Description=Update CN Values from public GitHub main
After=network-online.target
Wants=network-online.target
[Service]
Type=oneshot
User=$owner
ExecStart=/usr/local/bin/cnvalues-pull
TimeoutStartSec=90
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=read-only
ReadWritePaths=/var/www/cnvalues
UNIT
cat > /etc/systemd/system/cnvalues-pull.timer <<'TIMER'
[Unit]
Description=Check CN Values updates every two minutes
[Timer]
OnBootSec=2min
OnUnitInactiveSec=2min
Unit=cnvalues-pull.service
[Install]
WantedBy=timers.target
TIMER
systemctl daemon-reload
systemctl enable --now cnvalues-pull.timer
systemctl start cnvalues-pull.service
systemctl list-timers cnvalues-pull.timer --no-pager
echo 'Configured. No SSH keys or GitHub Secrets required.'
echo 'If HTTPS is not yet configured: certbot --nginx -d cnvalues.haishengbulang.cn --redirect'
