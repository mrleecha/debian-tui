#!/bin/sh
set -eu

home="${HOME:-/root}"
seed_dir=/opt/home-seed
ssh_dir="$home/.ssh"
host_key="$ssh_dir/dropbear_ed25519_host_key"
auth_keys="$ssh_dir/authorized_keys"
ssh_port="${SSH_PORT:-22}"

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

# Dropbear host key lives in $HOME/.ssh so it persists on the host.
install -d -m 0700 "$ssh_dir"
chown -R root:root "$ssh_dir"
chmod 0700 "$ssh_dir"

if [ ! -s "$host_key" ]; then
  dropbearkey -t ed25519 -f "$host_key" >/dev/null
fi
chmod 0600 "$host_key"
chown root:root "$host_key"
if [ -e "$host_key.pub" ]; then
  chmod 0644 "$host_key.pub"
  chown root:root "$host_key.pub"
fi

# authorized_keys is managed manually on the host; only fix permissions if present.
if [ -e "$auth_keys" ]; then
  chmod 0600 "$auth_keys"
  chown root:root "$auth_keys"
fi

# Remove stale Herdr sockets left over from a previous container run.
rm -f "$home"/.config/herdr/*.sock 2>/dev/null || true

# Dropbear listens on SSH_PORT (default 22), passed to dropbear -p by supervisord.
case "$ssh_port" in
  ''|*[!0-9]*)
    echo "debian-tui-entrypoint: invalid SSH_PORT: $ssh_port" >&2
    exit 1
    ;;
esac
if [ "$ssh_port" -lt 1 ] || [ "$ssh_port" -gt 65535 ]; then
  echo "debian-tui-entrypoint: SSH_PORT out of range: $ssh_port" >&2
  exit 1
fi
export SSH_PORT="$ssh_port"

exec "$@"
