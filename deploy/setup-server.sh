#!/usr/bin/env bash
# Run once as root on the CN Values web server. Does not modify other sites.
set -euo pipefail
umask 022
user=cnvalues-deploy
site=/var/www/cnvalues
host=cnvalues.haishengbulang.cn
remote=https://github.com/ZJY-HSBL/CNValues.git
key=/root/.cnvalues-deploy-key
conf=/etc/nginx/conf.d/cnvalues-domain.conf
[[ "$(id -u)" == 0 ]] || { echo 'Run as root.' >&2; exit 1; }
for cmd in git nginx ssh-keygen runuser flock curl systemctl; do
  command -v "$cmd" >/dev/null || { echo "Missing: $cmd" >&2; exit 1; }
done
nginx -t
[[ -r /etc/ssh/ssh_host_ed25519_key.pub ]] || { echo 'Missing server ED25519 SSH host key.' >&2; exit 1; }
if ! id "$user" >/dev/null 2>&1; then
  useradd --create-home --shell /bin/bash "$user"
fi
[[ "$(id -u "$user")" != 0 ]] || exit 1
home="$(getent passwd "$user" | cut -d: -f6)"
[[ "$home" == "/home/$user" ]] || { echo 'Unexpected deploy account home.' >&2; exit 1; }
mkdir -p /var/www
[[ ! -L "$site" ]] || { echo 'Refusing symlink website directory.' >&2; exit 1; }
if [[ -e "$site" ]]; then
  [[ -d "$site/.git" && ! -L "$site/.git" ]] || { echo 'Existing directory is not a normal Git checkout.' >&2; exit 1; }
  origin="$(git -c safe.directory="$site" -C "$site" config --get remote.origin.url)"
  [[ "$origin" == "$remote" || "$origin" == "${remote%.git}" ]] || { echo 'Unexpected existing Git remote; stopping.' >&2; exit 1; }
  chown -R "$user:$user" "$site"
else
  install -d -o "$user" -g "$user" -m 0755 "$site"
  runuser -u "$user" -- git clone --depth 1 --branch main "$remote" "$site"
fi
cat > /usr/local/bin/cnvalues-action-deploy <<'DEPLOY'
#!/usr/bin/env bash
set -euo pipefail
export GIT_TERMINAL_PROMPT=0
cd /var/www/cnvalues
exec 9>"$HOME/.cnvalues-deploy.lock"
flock -w 60 9
[[ "$(git symbolic-ref --short HEAD)" == main ]]
[[ -z "$(git status --porcelain --untracked-files=no)" ]] || { echo 'Local changes detected; stopping.' >&2; exit 1; }
git -c core.hooksPath=/dev/null pull --ff-only origin main
test -s index.html && test -s quiz.html && test -s results.html
git log -1 --oneline
DEPLOY
chown root:root /usr/local/bin/cnvalues-action-deploy
chmod 0755 /usr/local/bin/cnvalues-action-deploy
runuser -u "$user" -- /usr/local/bin/cnvalues-action-deploy
# Only add an HTTP vhost when this domain has no active server_name.
nginx_dump="$(nginx -T 2>/dev/null)"
if ! grep -Eq '^[[:space:]]*server_name[[:space:]]+([^;]*[[:space:]])?cnvalues\.haishengbulang\.cn([[:space:];]|$)' <<< "$nginx_dump"; then
  [[ ! -e "$conf" ]] || { echo "Existing $conf needs manual inspection." >&2; exit 1; }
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
  if ! nginx -t; then
    rm -f "$conf"
    exit 1
  fi
  systemctl reload nginx
fi
# A dedicated forced-command key can only invoke the deployment script.
if [[ ! -f "$key" ]]; then
  ssh-keygen -q -t ed25519 -N '' -C 'cnvalues-github-actions' -f "$key"
fi
chmod 0600 "$key"
install -d -o "$user" -g "$user" -m 0700 "$home/.ssh"
pub="$(ssh-keygen -y -f "$key")"
printf 'restrict,command="/usr/local/bin/cnvalues-action-deploy" %s\n' "$pub" > "$home/.ssh/authorized_keys"
chown "$user:$user" "$home/.ssh/authorized_keys"
chmod 0600 "$home/.ssh/authorized_keys"
awk -v host="$host" '{print host, $1, $2}' /etc/ssh/ssh_host_ed25519_key.pub > /root/.cnvalues-known-hosts
chmod 0600 /root/.cnvalues-known-hosts
echo 'Server setup complete.'
echo 'Add GitHub Actions secret CNVALUES_SSH_KEY from /root/.cnvalues-deploy-key.'
echo 'Add GitHub Actions secret CNVALUES_KNOWN_HOSTS from /root/.cnvalues-known-hosts.'
echo 'Keep the private key out of chat, commits and logs.'
