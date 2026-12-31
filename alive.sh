#!/bin/bash

# Alive probing with httpx (JSON output, ports preserved)
# Credits: Siddiq Ahmad
# Structure: Targets/{target name}/{subs.txt,httpx.json,httpx-full.txt,alive.txt}

yellow="\033[93m"
reset="\033[0m"

print_colored_banner() {
    echo -e "${yellow}+----------------------------------------+"
    echo -e "${yellow}|       Credits: Siddiq Ahmad            |"
    echo -e "${yellow}+----------------------------------------+${reset}"
cat <<'EOF'
  /$$$$$$            /$$             /$$$$$$$$
 /$$__  $$          | $$            |__  $$__/
| $$  \__/ /$$   /$$| $$$$$$$          | $$  /$$$$$$  /$$$$$$   /$$$$$$$  /$$$$$$
|  $$$$$$ | $$  | $$| $$__  $$         | $$ /$$__  $$|____  $$ /$$_____/ /$$__  $$
 \____  $$| $$  | $$| $$  \ $$         | $$| $$  \__/ /$$$$$$$| $$      | $$$$$$$$
 /$$  \ $$| $$  | $$| $$  | $$         | $$| $$      /$$__  $$| $$      | $$_____/
|  $$$$$$/|  $$$$$$/| $$$$$$$/         | $$| $$     |  $$$$$$$|  $$$$$$$|  $$$$$$$
 \______/  \______/ |_______/          |__/|__/      \_______/ \_______/ \_______/
EOF
}

main() {
    print_colored_banner

    read -p "Enter project name: " project_name

    project_dir="Targets/${project_name}"
    input_file="${project_dir}/subs.txt"
    json_file="${project_dir}/httpx.json"
    unfiltered="${project_dir}/httpx-full.txt"
    alive="${project_dir}/alive.txt"

    if [[ ! -f "$input_file" ]]; then
        echo -e "${yellow}Input file not found: $input_file${reset}"
        exit 1
    fi

    for tool in httpx jq; do
        if ! command -v "$tool" >/dev/null 2>&1; then
            echo -e "${yellow}$tool not installed. Exiting.${reset}"
            exit 1
        fi
    done

    echo -e "${yellow}Running httpx (ONLY 200 & 403)...${reset}"

    # JSON output: structured fields, no fragile text parsing.
    # Note: httpx -o truncates its output file, which is fine here
    # because httpx.json is only httpx's own output.
    httpx -l "$input_file" \
        -silent \
        -follow-redirects \
        -timeout 10 \
        -retries 2 \
        -status-code \
        -mc 200,403 \
        -title \
        -tech-detect \
        -ports 80,443,8080,8000,8443 \
        -json -o "$json_file" > /dev/null

    # Human-readable full output, built from the JSON.
    jq -r '"\(.url) [\(.status_code)] [\(.title // "")] [\((.tech // []) | join(","))]"' \
        "$json_file" > "$unfiltered" 2>/dev/null

    echo -e "${yellow}Extracting clean URLs (ports preserved)...${reset}"

    # Prefer https over http: http:80 and https:443 for the same host
    # collapse to one URL (https), while each non-standard port
    # (8080, 8000, 8443, ...) is kept as its own URL with port intact.
    # IPv6 hosts survive because jq parses the JSON fields instead of
    # splitting the URL text.
    jq -r -s '
        map(select(.url and .host)
            | .key = (.host + ":" + (if .port == "80" or .port == "443"
                                      then "default" else (.port // "") end)))
        | sort_by(.key)
        | group_by(.key)
        | map(sort_by(if .scheme == "https" then 0 else 1 end) | .[0])
        | .[]
        | if (.scheme == "https" and .port == "443") or (.scheme == "http" and .port == "80")
          then "\(.scheme)://\(.host)"
          else .url
          end
    ' "$json_file" | sort -u > "$alive" 2>/dev/null

    echo -e "${yellow}Done.${reset}"
    echo -e "${yellow}JSON output:  $json_file${reset}"
    echo -e "${yellow}Full output:  $unfiltered${reset}"
    echo -e "${yellow}Alive URLs:   $alive ($(wc -l < "$alive") total)${reset}"
}

main
