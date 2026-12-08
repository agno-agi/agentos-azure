#!/usr/bin/env bash
# Resolve the target before creating, updating or removing Azure resources.
set -eo pipefail
operation="${1:?expected create or manage}"
default_file=.env.production
[[ -f "$default_file" ]] || default_file=.env
settings_file="${2:-$default_file}"

# Read a single deployment setting without sourcing the env file.
setting() {
    local file="$1" key="$2" value
    [[ -f "$file" ]] || return 0
    value="$(sed -n "s/^${key}=//p" "$file" | tail -1)"
    value="${value#\"}"
    value="${value%\"}"
    value="${value#\'}"
    printf '%s\n' "${value%\'}"
}

group="${AZURE_RESOURCE_GROUP:-$(setting "$settings_file" AZURE_RESOURCE_GROUP)}"
registry="${AZURE_ACR_NAME:-$(setting "$settings_file" AZURE_ACR_NAME)}"
if [[ -z "$group" && -z "$registry" && "$settings_file" != "$default_file" ]]; then
    group="$(setting "$default_file" AZURE_RESOURCE_GROUP)"
    registry="$(setting "$default_file" AZURE_ACR_NAME)"
fi
if [[ -z "$group" && -n "$registry" ]]; then
    # Older installations saved their globally unique registry before the first deploy.
    group="$(az resource list --name "$registry" --resource-type Microsoft.ContainerRegistry/registries \
        --query '[0].resourceGroup' --output tsv)"
    if [[ -z "$group" && "$operation" == manage ]]; then
        echo "Cannot locate registry $registry. Set AZURE_RESOURCE_GROUP to the installation's group." >&2
        exit 1
    fi
fi
if [[ -z "$group" && "$operation" == manage ]]; then
    group="$(az resource list --name agent-os --resource-type Microsoft.App/containerApps \
        --query "[?resourceGroup=='agentos' || resourceGroup=='agent-platform'].resourceGroup" --output tsv)"
    if [[ -z "$group" || "$group" == *$'\n'* ]]; then
        echo "Set AZURE_RESOURCE_GROUP to the intended installation's group." >&2
        exit 1
    fi
fi
printf '%s\n' "${group:-agent-platform}"
