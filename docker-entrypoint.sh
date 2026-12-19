#!/bin/sh
set -eu

home="${HOME:-/root}"
seed_dir=/opt/home-seed
ssh_dir="$home/.ssh"
host_key="$ssh_dir/ssh_host_ed25519_key"
auth_keys="$ssh_dir/authorized_keys"

if [ ! -d "$home" ]; then
  echo "debian-tui-entrypoint: $home does not exist" >&2
  exit 1
fi

# /root is normally a host bind mount. Keep it owned by root and not
# group/world-writable so sshd StrictModes accepts it.
chown root:root "$home" 2>/dev/null || true
chmod go-w "$home" 2>/dev/null || true

# First-run home seed: copy default files into the (possibly empty) host mount.
# -n (no-clobber) means an existing host home is used as-is and never overwritten.
if [ -d "$seed_dir" ]; then
  cp -a -n "$seed_dir"/. "$home"/
fi

# SSH host key and authorized keys live in $HOME/.ssh so they persist on the host.
install -d -m 0700 "$ssh_dir"
chown -R root:root "$ssh_dir"
chmod 0700 "$ssh_dir"

if [ ! -s "$host_key" ]; then
  ssh-keygen -q -t ed25519 -N '' -C "debian-tui" -f "$host_key"
fi
chmod 0600 "$host_key"
chown root:root "$host_key"
if [ -e "$host_key.pub" ]; then
  chmod 0644 "$host_key.pub"
  chown root:root "$host_key.pub"
fi

# Seed authorized_keys from SSH_AUTHORIZED_KEYS when it is absent/empty.
# An existing non-empty file from the host is kept untouched.
if [ ! -s "$auth_keys" ]; then
  if [ -n "${SSH_AUTHORIZED_KEYS:-}" ]; then
    printf '%s\n' "$SSH_AUTHORIZED_KEYS" > "$auth_keys"
  else
    echo "debian-tui-entrypoint: warning: no $auth_keys and SSH_AUTHORIZED_KEYS is empty; SSH login will be unavailable" >&2
  fi
fi
if [ -e "$auth_keys" ]; then
  chmod 0600 "$auth_keys"
  chown root:root "$auth_keys"
fi

# Remove stale Herdr sockets left over from a previous container run.
rm -f "$home"/.config/herdr/*.sock 2>/dev/null || true

# sshd privilege separation directory.
install -d -m 0755 /run/sshd

exec "$@"
