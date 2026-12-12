#!/usr/bin/env bash
set -euo pipefail
umask 077

revision=${1:-}
run_id=${2:-}
run_attempt=${3:-}
if [[ $# != 3 || ! "$revision" =~ ^[0-9a-f]{40}$ || ! "$run_id" =~ ^[1-9][0-9]*$ || ! "$run_attempt" =~ ^[1-9][0-9]*$ ]]; then
    echo 'Expected an approved workflow run and master commit.' >&2
    exit 2
fi

root=/srv/nornickel-fm
repository=https://github.com/Megapolis-Media/2026-12-04-NORNIKEL-FM-SITE.git
source_repo=$root/source.git
image=nornickel-fm:$revision
support_key=$root/secrets/support-api-key
admin_hash=$root/secrets/admin-password.hash
domain=nnr.kd.nornickel.fm
vhost=/etc/nginx/conf.d/nornickel-fm-main.conf
static_root=/var/www/nornickel-fm/releases/a094408d540685852768444607db328b38f93b57
previous=
context=
backup=
config_temp=
marker=
proxy_changed=false
switch_started=false

compose() {
    local runtime_image=$1
    shift
    NORNICKEL_IMAGE=$runtime_image NORNICKEL_SUPPORT_IMAGE=nornickel-fm-support:${runtime_image#*:} \
        NORNICKEL_ADMIN_IMAGE=nornickel-fm-admin:${runtime_image#*:} \
        docker compose --project-directory "$root" -f "$root/compose.yaml" "$@"
}

start_release() {
    local runtime_image=$1
    local -a profiles=() services=(web)
    if [[ -s $support_key ]] && docker image inspect "nornickel-fm-support:${runtime_image#*:}" >/dev/null 2>&1; then
        profiles+=(--profile support)
        services+=(support)
    elif docker container inspect nornickel-fm-support-1 >/dev/null 2>&1; then
        compose "$runtime_image" --profile support rm --stop --force support
    fi
    if [[ -s $admin_hash ]] && docker image inspect "nornickel-fm-admin:${runtime_image#*:}" >/dev/null 2>&1; then
        profiles+=(--profile admin)
        services+=(admin)
    elif docker container inspect nornickel-fm-admin-1 >/dev/null 2>&1; then
        compose "$runtime_image" --profile admin stop admin
    fi
    compose "$runtime_image" "${profiles[@]}" up -d --wait --wait-timeout 60 "${services[@]}"
}

install_vhost() {
    config_temp=$(mktemp /etc/nginx/conf.d/.nornickel-fm-main.XXXXXX)
    install -m 0644 "$1" "$config_temp"
    mv -Tf -- "$config_temp" "$vhost"
    config_temp=
}

cleanup() {
    local status=$?
    trap - EXIT
    set +e
    if (( status != 0 )) && [[ $proxy_changed == true ]]; then
        install_vhost "$backup" && nginx -t && systemctl reload nginx \
            || echo 'Could not restore the previous Nginx configuration.' >&2
    fi
    if (( status != 0 )) && [[ $switch_started == true ]]; then
        if [[ -n $previous ]]; then
            start_release "$previous" || echo 'Could not restore the previous containers.' >&2
        else
            compose "$image" --profile support --profile admin rm --stop --force web support admin
        fi
    fi
    if [[ -n $config_temp ]]; then rm -f -- "$config_temp"; fi
    if [[ -n $context ]]; then rm -rf -- "$context"; fi
    if [[ -n $marker ]]; then rm -f -- "$marker"; fi
    exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

exec 9>"$root/.deploy.lock"
flock -w 60 9

git --git-dir="$source_repo" fetch --no-tags --depth=1 "$repository" refs/heads/master
if [[ $(git --git-dir="$source_repo" rev-parse FETCH_HEAD) != "$revision" ]]; then
    echo 'The requested commit is no longer the tip of master.' >&2
    exit 1
fi

previous=$(docker container inspect --format '{{.Config.Image}}' nornickel-fm-web-1 2>/dev/null || true)
if [[ -n $previous && ! $previous =~ ^nornickel-fm:[0-9a-f]{40}$ ]]; then
    echo 'Unexpected existing Nornickel container image.' >&2
    exit 1
fi

support_image=nornickel-fm-support:$revision
admin_image=nornickel-fm-admin:$revision
if ! docker image inspect "$image" >/dev/null 2>&1 ||
   { [[ -s $support_key ]] && ! docker image inspect "$support_image" >/dev/null 2>&1; } ||
   { [[ -s $admin_hash ]] && ! docker image inspect "$admin_image" >/dev/null 2>&1; }; then
    context=$(mktemp -d "$root/.build.XXXXXX")
    git --git-dir="$source_repo" archive "$revision" | tar -x -C "$context"
fi
if ! docker image inspect "$image" >/dev/null 2>&1; then
    docker build --target web --build-arg "REVISION=$revision" --tag "$image" "$context"
fi
[[ $(docker image inspect --format '{{index .Config.Labels "org.opencontainers.image.revision"}}' "$image") == "$revision" ]]
if [[ -s $support_key ]]; then
    if ! docker image inspect "$support_image" >/dev/null 2>&1; then
        docker build --target support --build-arg "REVISION=$revision" --tag "$support_image" "$context"
    fi
    [[ $(docker image inspect --format '{{index .Config.Labels "org.opencontainers.image.revision"}}' "$support_image") == "$revision" ]]
fi
if [[ -s $admin_hash ]]; then
    if ! docker image inspect "$admin_image" >/dev/null 2>&1; then
        docker build --target admin --build-arg "REVISION=$revision" --tag "$admin_image" "$context"
    fi
    [[ $(docker image inspect --format '{{index .Config.Labels "org.opencontainers.image.revision"}}' "$admin_image") == "$revision" ]]
fi
[[ $(git ls-remote "$repository" refs/heads/master | cut -f1) == "$revision" ]]

/usr/local/sbin/nornickel-fm-poll --check "$revision" "$run_id" "$run_attempt"

switch_started=true
start_release "$image"
[[ $(curl --fail --silent --show-error --max-time 6 http://127.0.0.1:18183/healthz) == "$revision" ]]

if ! grep -Fxq '        proxy_pass http://127.0.0.1:18183;' "$vhost"; then
    grep -Fxq "    root $static_root;" "$vhost"
    backup=$(mktemp "$root/nginx-before-container.XXXXXX")
    cp -p -- "$vhost" "$backup"
    proxy_changed=true
    install_vhost "$root/nginx-host.conf"
    nginx -t
    systemctl reload nginx
fi

published=
for attempt in {1..12}; do
    published=$(curl --noproxy '*' --fail --silent --max-time 4 \
        --resolve "$domain:443:192.168.0.141" "https://$domain/healthz" || true)
    if [[ $published == "$revision" ]]; then break; fi
    sleep 1
done
[[ $published == "$revision" ]]
curl --noproxy '*' --fail --silent --show-error --max-time 8 \
    --resolve "$domain:443:192.168.0.141" --output /dev/null "https://$domain/"
if [[ -s $support_key ]]; then
    compose "$image" --profile support exec -T support node server/support.mjs --register
fi

if [[ -s $admin_hash ]]; then
    admin_page=$(curl --noproxy '*' --fail --silent --show-error --max-time 8 \
        --resolve "$domain:443:192.168.0.141" "https://$domain/admin")
    grep -Fq 'action="/admin/login"' <<< "$admin_page"
fi

marker=$(mktemp "$root/.release.XXXXXX")
printf '%s\n' "$revision" > "$marker"
mv -T -- "$marker" "$root/.release"
marker=
switch_started=false
proxy_changed=false
printf 'Released %s\n' "$revision"
