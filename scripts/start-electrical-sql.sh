#!/usr/bin/env bash
set -euo pipefail

container=swlinux-electrical-sql-loopback
volume=swlinux-electrical-sql-data
secret=swlinux-electrical-sa
image=mcr.microsoft.com/mssql/server:2022-latest
state="${SW_HOME:-$HOME/.local/share/solidworks-wine}"
: "${XDG_RUNTIME_DIR:?Run this script in your regular desktop terminal}"
engine=(podman --storage-driver vfs --root "$state/electrical-containers"
        --runroot "$XDG_RUNTIME_DIR/swlinux-electrical-containers")

if [[ $("${engine[@]}" info --format '{{.Host.Security.Rootless}}') != true ]]; then
    echo "Run this script as your regular user with rootless Podman." >&2
    exit 1
fi
if "${engine[@]}" container exists "$container"; then
    "${engine[@]}" start "$container"
else
    if [[ -n $(ss -ltnH '( sport = :1433 )') ]]; then
        echo "Port 1433 is already in use." >&2
        exit 1
    fi
    if ! "${engine[@]}" secret inspect "$secret" >/dev/null 2>&1; then
        echo "Microsoft SQL Server license terms: https://aka.ms/useterms"
        read -rp "Accept the SQL Server license terms and start a local Express instance? [y/N] " accept
        [[ $accept == [Yy] || $accept == [Yy][Ee][Ss] ]] || exit 1
        echo "Choose a SQL Server password with at least 8 characters from at least three groups: uppercase, lowercase, digits, and symbols."
        read -rsp "SQL Server sa password: " sql_password
        printf '\n'
        groups=0
        for pattern in '[A-Z]' '[a-z]' '[0-9]' '[^A-Za-z0-9[:space:]]'; do
            if [[ $sql_password =~ $pattern ]]; then groups=$((groups + 1)); fi
        done
        if (( ${#sql_password} < 8 || groups < 3 )); then
            echo "The password does not meet SQL Server's complexity requirements." >&2
            exit 1
        fi
        printf '%s' "$sql_password" | "${engine[@]}" secret create "$secret" -
        unset sql_password
    fi

    "${engine[@]}" run --detach --name "$container" \
        --network host --env MSSQL_IP_ADDRESS=127.0.0.1 --env MSSQL_TCP_PORT=1433 \
        --env ACCEPT_EULA=Y --env MSSQL_PID=Express \
        --secret "$secret,type=env,target=MSSQL_SA_PASSWORD" \
        --volume "$volume:/var/opt/mssql" "$image"

fi
for attempt in {1..45}; do
    listeners=$(ss -ltnH '( sport = :1433 )' | awk '{print $4}')
    if [[ -n $listeners ]]; then
        if [[ $listeners == 127.0.0.1:1433 ]]; then
            echo "SQL Server is listening on 127.0.0.1:1433."
            exit 0
        fi
        "${engine[@]}" stop "$container" >/dev/null
        echo "Stopped the SQL container because port 1433 was not loopback-only." >&2
        exit 1
    fi
    sleep 2
done
echo "SQL Server has not started listening yet. Check the container startup log." >&2
exit 1
