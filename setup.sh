#!/bin/sh
set -eu

caddy validate --config ./etc/caddy/Caddyfile

git_shell_path="$(command -v git-shell || true)"

if [ -z "$git_shell_path" ]; then
  echo "Error: git-shell not found in PATH. Install git or check its path." >&2
  exit 1
fi

# Add git-shell to /etc/shells if not already there
if ! grep -qxF "$git_shell_path" /etc/shells; then
  echo "$git_shell_path" >> /etc/shells
fi

if ! id -u git >/dev/null 2>&1; then
  useradd --home-dir /srv/git --shell "$git_shell_path" --no-create-home git
fi

install -d -o git -g git -m 755 /srv/git /srv/git/git-shell-commands
install -d -o git -g git -m 700 /srv/git/.ssh
if [ ! -e /srv/git/.ssh/authorized_keys ] && [ ! -L /srv/git/.ssh/authorized_keys ]; then
  install -o git -g git -m 600 srv/git/.ssh/authorized_keys /srv/git/.ssh/
fi
install -o git -g git -m 644 srv/git/.hushlogin /srv/git/
if [ ! -e /srv/git/projects_list.txt ]; then
  install -o git -g git -m 644 srv/git/projects_list.txt /srv/git/
fi
install -D -m 755 usr/local/lib/git.ardis.lu/post-update /usr/local/lib/git.ardis.lu/post-update
for command in init no-interactive-login rm stats; do
  install -o git -g git -m 755 "srv/git/git-shell-commands/$command" /srv/git/git-shell-commands/
done

# Globally disable safe directory checks because only I will be writing to this server. This step is required
# or else there will be "fatal: detected dubious ownership" errors when the web server attempts to
# serve the repos as a user other than "git".
# See https://stackoverflow.com/a/71904131/21084807
git config --system safe.directory '*'

# Otherwise HEAD will point to "master" when using init, even if the pushed repo has renamed main branch
git config --system init.defaultBranch main

# Better git defaults
# See https://blog.gitbutler.com/how-git-core-devs-configure-git
git config --system column.ui auto
git config --system branch.sort -committerdate
git config --system tag.sort version:refname
git config --system diff.algorithm histogram
git config --system diff.colorMoved plain
git config --system diff.mnemonicPrefix true
git config --system diff.renames true

# Setup gitweb
install -m 644 etc/gitweb.conf /etc/
install -m 644 usr/share/gitweb/static/custom.css /usr/share/gitweb/static/
install -m 644 etc/caddy/Caddyfile /etc/caddy/
install -m 644 etc/systemd/system/gitweb.socket etc/systemd/system/gitweb.service /etc/systemd/system/
systemctl daemon-reload
systemctl enable --now gitweb.socket
# Gitweb reads /etc/gitweb.conf on its first request.
systemctl try-restart gitweb.service
systemctl enable --now fcgiwrap
systemctl reload-or-restart caddy

# Below steps for configuring git-daemon are for reference only.
# It is commented out because the git:// protocol's lack of encryption or integrity checks make it
# subject to tampering.

# Add or update git-daemon.service, which enables read-only access via git:// protocol (port 9418)
# cp -f ./etc/systemd/system/git-daemon.service /etc/systemd/system
# systemctl daemon-reload
# systemctl enable --now git-daemon.service

# Configure ufw to open port 9418 with rate limiting
# ufw limit 9418/tcp comment 'rate-limited git-daemon'
