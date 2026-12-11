#!/usr/bin/env bash
set -euo pipefail

# Fresh install only. Existing volumes, configuration and databases are not modified.
if [[ $# -lt 1 || $# -gt 3 ]]; then
    echo "Usage: bash install.sh panel.example.com [subscription.example.com[/path]] [install-directory]" >&2
    exit 2
fi
panel=$1
sub=${2:-"$panel/api/sub"}
dir=${3:-/opt/wardwave}
if [[ ! "$panel" =~ ^[A-Za-z0-9][A-Za-z0-9.-]*[A-Za-z0-9]$ || ! "$sub" =~ ^[A-Za-z0-9][A-Za-z0-9.-]*(/[A-Za-z0-9._/-]*[A-Za-z0-9._-])?$ ]]; then
    echo "Use a domain without http://, https://, or trailing slash." >&2
    exit 2
fi
for cmd in docker curl openssl sed; do
    command -v "$cmd" >/dev/null || { echo "Missing dependency: $cmd" >&2; exit 1; }
done
docker compose version >/dev/null
docker info >/dev/null
if [[ -e "$dir/.env" || -e "$dir/docker-compose.yml" ]]; then
    echo "Existing configuration found in $dir. Refusing to overwrite." >&2
    exit 1
fi
for name in remnawave remnawave-db remnawave-redis; do
    if docker container inspect "$name" >/dev/null 2>&1; then
        echo "Existing container $name found. Use manual migration instead." >&2
        exit 1
    fi
done
if docker volume inspect remnawave-db-data >/dev/null 2>&1; then
    echo "Existing database volume detected. Use manual migration instead." >&2
    exit 1
fi
umask 077
mkdir -p "$dir"
cd "$dir"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
base=https://raw.githubusercontent.com/shashachkaaa/WardwaveBackend/main
curl --fail --silent --show-error --location "$base/docker-compose-prod.yml" -o "$tmp/compose.yml"
curl --fail --silent --show-error --location "$base/.env.sample" -o "$tmp/env"
db=$(openssl rand -hex 24)
secret=$(openssl rand -hex 32)
metrics=$(openssl rand -hex 24)
webhook=$(openssl rand -hex 32)
sed -i \
    -e "s|^POSTGRES_PASSWORD=.*|POSTGRES_PASSWORD=$db|" \
    -e "s|^DATABASE_URL=.*|DATABASE_URL=\"postgresql://postgres:$db@remnawave-db:5432/postgres\"|" \
    -e "s|^APP_SECRET=.*|APP_SECRET=$secret|" \
    -e "s|^METRICS_PASS=.*|METRICS_PASS=$metrics|" \
    -e "s|^WEBHOOK_SECRET_HEADER=.*|WEBHOOK_SECRET_HEADER=$webhook|" \
    -e "s|^PANEL_DOMAIN=.*|PANEL_DOMAIN=$panel|" \
    -e "s|^SUB_PUBLIC_DOMAIN=.*|SUB_PUBLIC_DOMAIN=$sub|" \
    "$tmp/env"
docker compose --env-file "$tmp/env" -f "$tmp/compose.yml" config --quiet
install -m 600 "$tmp/env" .env
install -m 644 "$tmp/compose.yml" docker-compose.yml
docker compose pull
docker compose up -d
echo "Wardwave containers started. Configure your HTTPS reverse proxy for $panel -> 127.0.0.1:3000."
echo "Review status with: cd $dir && docker compose ps"
