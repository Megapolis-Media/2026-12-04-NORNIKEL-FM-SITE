#!/usr/bin/env bash
set -euo pipefail

revision=${SSH_ORIGINAL_COMMAND:-}
if [[ ! "$revision" =~ ^[0-9a-f]{40}$ ]]; then
    echo 'Expected the approved master commit SHA.' >&2
    exit 2
fi
exec sudo -n /usr/local/sbin/nornickel-fm-deploy "$revision"
