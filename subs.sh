#!/bin/bash

# Subdomain enumeration: 1) Passive  2) Active  3) Passive+Active  4) Passive+Active+Naabu
# Credits: Siddiq Ahmad
# Structure: Targets/{target name}/subs.txt + urls.txt + temp/<domain>-<tool>.txt
# Parallel: MAX_JOBS tools at once (default 5, override: MAX_JOBS=3 ./subtrace.sh)
MAX_JOBS="${MAX_JOBS:-5}"
# Verbose default ON for debugging: per-tool stderr logs in temp/*.log,
# [start]/[cmd] lines, errors section after each phase. VERBOSE=0 = quiet.
VERBOSE="${VERBOSE:-1}"
vlog() { [[ "$VERBOSE" == "1" ]] && echo "$@"; }
vcmd() { [[ "$VERBOSE" == "1" ]] && echo "    [cmd] $*"; }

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

# Clean one hostname per line from stdin:
# lowercase, trim spaces/CR, strip scheme/path/port, strip "*.",
# strip trailing dot, keep only valid hostnames inside $domain scope.
normalize() {
    local domain="$1"
    tr -d '\r' \
    | sed -e 's#^[[:space:]]*##' -e 's#[[:space:]]*$##' \
          -e 's#^https\?://##I' -e 's#/.*$##' -e 's#:.*$##' \
          -e 's#^\*\.##' -e 's#\.$##' \
    | tr '[:upper:]' '[:lower:]' \
    | grep -E "^([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)*${domain//./\\.}$" \
    | sort -u
}

clean_domain() {
    echo "$1" | tr -d '\r' | sed -e 's#^[[:space:]]*##' -e 's#[[:space:]]*$##' \
        -e 's#^https\?://##I' -e 's#/.*$##' -e 's#\.$##' | tr '[:upper:]' '[:lower:]'
}

# Job pool: run named functions, MAX_JOBS at once, next starts when
# one finishes. Functions must write their own temp file.
run_pool() {
    local running=0 job tool
    for job in "$@"; do
        tool="${job#run_}"
        : > "$p-$tool.log"
        vlog "    [start] $tool (log: temp/$domain-$tool.log)"
        "$job" 2> "$p-$tool.log" &
        running=$((running+1))
        if (( running >= MAX_JOBS )); then
            wait -n 2>/dev/null || wait
            running=$((running-1))
        fi
    done
    wait
}

# Print errors section for given jobs (run_x names) if VERBOSE=1.
show_errors() {
    [[ "$VERBOSE" == "1" ]] || return 0
    local phase="$1"; shift
    local job tool log found=0
    for job in "$@"; do
        tool="${job#run_}"; log="$p-$tool.log"
        if [[ -s "$log" ]]; then
            found=1
            echo "    --- errors: $tool ($phase, first 20 lines of temp/$domain-$tool.log) ---"
            head -20 "$log" | sed 's/^/    | /'
        fi
    done
    [[ "$found" == "0" ]] && echo "    no errors ($phase)"
    return 0
}

# Extract in-scope hostnames from messy text on stdin.
extract_hosts() {
    local domain="$1"
    grep -oiE "([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+${domain//./\.}" 2>/dev/null \
        | normalize "$domain"
}

count_lines() { [[ -f "$1" ]] && wc -l < "$1" || echo 0; }

enumerate_domain() {
    local domain output_file project_dir tmp urls_file
    domain=$(clean_domain "$1")
    output_file="$2"
    project_dir=$(dirname "$output_file")
    tmp="$project_dir/temp"
    urls_file="$project_dir/urls.txt"; touch "$urls_file"
    mkdir -p "$tmp"
    local p="$tmp/$domain"
    touch "$output_file"

    echo "[*] Enumerating $domain (mode $MODE, max $MAX_JOBS parallel)..."

    # ================= PASSIVE (modes 1,3,4) =================
    if [[ "$MODE" == "2" ]]; then
        echo "    passive:     skipped (active only)"
        : > "$p-passive.txt"
    else
        run_subfinder() {
            command -v subfinder >/dev/null 2>&1 || { echo "    subfinder:   NOT INSTALLED, skipped"; : > "$p-subfinder.txt"; return; }
            vcmd "subfinder -d $domain -silent -es chaos"
            subfinder -d "$domain" -silent -es chaos > "$p-subfinder.txt"
            echo "    subfinder:   $(count_lines "$p-subfinder.txt")"
        }
        run_assetfinder() {
            command -v assetfinder >/dev/null 2>&1 || { echo "    assetfinder: NOT INSTALLED, skipped"; : > "$p-assetfinder.txt"; return; }
            vcmd "assetfinder --subs-only $domain"
            assetfinder --subs-only "$domain" > "$p-assetfinder.txt"
            echo "    assetfinder: $(count_lines "$p-assetfinder.txt")"
        }
        run_findomain() {
            command -v findomain >/dev/null 2>&1 || { echo "    findomain:   NOT INSTALLED, skipped"; : > "$p-findomain.txt"; return; }
            vcmd "findomain -t $domain -q"
            findomain -t "$domain" -q > "$p-findomain.txt"
            echo "    findomain:   $(count_lines "$p-findomain.txt")"
        }
        run_github() {
            if ! command -v github-subdomains >/dev/null 2>&1; then
                echo "    github-subs: NOT INSTALLED, skipped"; : > "$p-github-subs.txt"; return
            elif [[ ! -s "$HOME/.config/github-subdomains/tokens.txt" ]]; then
                echo "    github-subs: no tokens file, skipped"; : > "$p-github-subs.txt"; return
            fi
            vcmd "github-subdomains -d $domain -t tokens.txt"
            github-subdomains -d "$domain" -t "$HOME/.config/github-subdomains/tokens.txt" \
                -o "$p-github-subs.txt" >/dev/null
            touch "$p-github-subs.txt"
            echo "    github-subs: $(count_lines "$p-github-subs.txt")"
        }
        run_crtsh() {
            vcmd "curl crt.sh $domain"
            curl -sS --max-time 60 "https://crt.sh/?q=%25.$domain&output=json" \
                | jq -r '.[].name_value // empty' > "$p-crtsh.txt"
            echo "    crt.sh:      $(count_lines "$p-crtsh.txt")"
        }
        run_wayback() {
            vcmd "curl wayback CDX $domain"
            curl -sS --max-time 120 \
                "http://web.archive.org/cdx/search/cdx?url=*.$domain/*&output=text&fl=original&collapse=urlkey" \
                > "$p-wayback.txt"
            echo "    wayback:     $(count_lines "$p-wayback.txt")"
        }
        run_amass() {
            command -v amass >/dev/null 2>&1 || { echo "    amass:       NOT INSTALLED, skipped"; : > "$p-amass.txt"; return; }
            vcmd "amass enum -passive -norecursive -d $domain"
            timeout 600 amass enum -passive -norecursive -d "$domain" \
                | extract_hosts "$domain" > "$p-amass.txt" || true
            echo "    amass:       $(count_lines "$p-amass.txt")"
        }
        run_gau() {
            command -v gau >/dev/null 2>&1 || { echo "    gau:         NOT INSTALLED, skipped"; : > "$p-gau.txt"; return; }
            vcmd "gau --subs $domain"
            gau --subs "$domain" > "$p-gau.txt"
            echo "    gau:         $(count_lines "$p-gau.txt") urls"
        }
        # Slowest first so they don't block the end.
        run_pool run_amass run_gau run_findomain run_github run_subfinder \
                 run_wayback run_crtsh run_assetfinder
        show_errors passive run_amass run_gau run_findomain run_github run_subfinder run_wayback run_crtsh run_assetfinder

        if [[ -s "$p-gau.txt" ]]; then
            cat "$p-gau.txt" >> "$urls_file"
            sort -u "$urls_file" -o "$urls_file"
        fi
        cat "$p"-subfinder.txt "$p"-assetfinder.txt "$p"-findomain.txt \
            "$p"-github-subs.txt "$p"-crtsh.txt "$p"-wayback.txt \
            "$p"-amass.txt "$p"-gau.txt 2>/dev/null \
            | normalize "$domain" > "$p-passive.txt"
        cat "$p-passive.txt" >> "$output_file"
        sort -u "$output_file" -o "$output_file"
        echo "    passive merged: $(count_lines "$p-passive.txt") unique"
    fi

    # ================= ACTIVE (modes 2,3,4) =================
    if [[ "$MODE" == "1" ]]; then
        echo "    active:      skipped (passive only)"
    else
        local resolvers="${PURE_RESOLVERS:-$HOME/.config/puredns/resolvers.txt}"
        local wordlist="${PURE_WORDLIST:-/usr/share/seclists/Discovery/DNS/subdomains-top1million-5000.txt}"

        # ---- Phase A: independent jobs ----
        run_wildcard() {
            local label="wildcardtest-$RANDOM$RANDOM"
            if command -v dig >/dev/null 2>&1 && [[ -n "$(dig +short "$label.$domain" A)" ]]; then
                echo "wildcard: YES ($label.$domain resolves - bruteforce results filtered by puredns)" > "$p-wildcard.txt"
            else
                echo "wildcard: NO" > "$p-wildcard.txt"
            fi
            echo "    wildcard:    $(cut -d' ' -f2 "$p-wildcard.txt")"
        }
        run_records() {
            if ! command -v dig >/dev/null 2>&1; then
                echo "    records:     dig NOT INSTALLED, skipped"; : > "$p-records.txt"; return
            fi
            { for t in MX TXT NS CAA SOA; do dig +short "$domain" "$t"; done
              dig +short "_dmarc.$domain" TXT
              for s in _sip._tcp _sip._udp _xmpp-server._tcp _xmpp-client._tcp \
                       _autodiscover._tcp _submission._tcp _imaps._tcp _pop3s._tcp; do
                  dig +short "$s.$domain" SRV
              done
            } | extract_hosts "$domain" > "$p-records.txt"
            echo "    records:     $(count_lines "$p-records.txt")"
        }
        run_axfr() {
            if ! command -v dig >/dev/null 2>&1; then
                echo "    axfr:        dig NOT INSTALLED, skipped"; : > "$p-axfr.txt"; return
            fi
            : > "$p-axfr-raw.txt"
            local ns
            for ns in $(dig +short "$domain" NS); do
                vcmd "dig @${ns%.} $domain AXFR"
                dig @"${ns%.}" "$domain" AXFR +time=10 +tries=1 >> "$p-axfr-raw.txt"
            done
            extract_hosts "$domain" < "$p-axfr-raw.txt" > "$p-axfr.txt"
            echo "    axfr:        $(count_lines "$p-axfr.txt")"
        }
        run_nsec() {
            if ! command -v ldns-walk >/dev/null 2>&1; then
                echo "    nsec:        ldns-walk NOT INSTALLED, skipped"; : > "$p-nsec.txt"; return
            fi
            vcmd "ldns-walk $domain"
            timeout 120 ldns-walk "$domain" | extract_hosts "$domain" > "$p-nsec.txt"
            echo "    nsec:        $(count_lines "$p-nsec.txt")"
        }
        run_puredns() {
            if ! command -v puredns >/dev/null 2>&1 || ! command -v massdns >/dev/null 2>&1; then
                echo "    puredns:     NOT INSTALLED, skipped"; : > "$p-puredns.txt"
            elif [[ ! -f "$wordlist" ]]; then
                echo "    puredns:     wordlist missing ($wordlist), skipped"; : > "$p-puredns.txt"
            elif [[ ! -f "$resolvers" ]]; then
                echo "    puredns:     resolvers missing ($resolvers), skipped"; : > "$p-puredns.txt"
            else
                vcmd "puredns bruteforce $wordlist $domain"
                puredns bruteforce "$wordlist" "$domain" --resolvers "$resolvers" --quiet \
                    --write "$p-puredns-raw.txt" >/dev/null
                touch "$p-puredns-raw.txt"
                normalize "$domain" < "$p-puredns-raw.txt" > "$p-puredns.txt"
                echo "    puredns:     $(count_lines "$p-puredns.txt") resolved"
            fi
        }
        run_asn() {
            if ! command -v asnmap >/dev/null 2>&1 || ! command -v mapcidr >/dev/null 2>&1 \
               || ! command -v dnsx >/dev/null 2>&1; then
                echo "    asn+ptr:     asnmap/mapcidr/dnsx NOT INSTALLED, skipped"; : > "$p-asn.txt"; return
            fi
            vcmd "asnmap -d $domain | mapcidr | dnsx -ptr"
            asnmap -d "$domain" -silent | mapcidr -silent \
                | head -20000 | dnsx -ptr -silent -retry 2 \
                | extract_hosts "$domain" > "$p-asn.txt"
            echo "    asn+ptr:     $(count_lines "$p-asn.txt")"
        }
        run_cloud() {
            # Cloud findings are bucket URLs (s3.amazonaws.com etc.), NOT
            # subdomains of $domain -- filtering them through extract_hosts
            # drops every finding. Save URLs to Targets/{project}/cloud.txt
            # instead, and keep them out of subs.txt.
            touch "$project_dir/cloud.txt"
            if ! command -v cloud_enum >/dev/null 2>&1; then
                echo "    cloud:       cloud_enum NOT INSTALLED, skipped"; : > "$p-cloud.txt"; return
            fi
            local keyword="${domain%%.*}"
            vcmd "cloud_enum -k $keyword"
            timeout 600 cloud_enum -k "$keyword" > "$p-cloud-raw.txt"
            grep -oiE 'https?://[^[:space:]]+' "$p-cloud-raw.txt" 2>/dev/null \
                | sed 's/[).,]*$//' | sort -u > "$p-cloud.txt" || true
            touch "$p-cloud.txt"
            cat "$p-cloud.txt" >> "$project_dir/cloud.txt"
            sort -u "$project_dir/cloud.txt" -o "$project_dir/cloud.txt"
            echo "    cloud:       $(count_lines "$p-cloud.txt") urls -> $project_dir/cloud.txt (raw: $p-cloud-raw.txt)"
        }
        run_pool run_puredns run_cloud run_asn run_axfr run_nsec run_records run_wildcard
        show_errors active-A run_puredns run_cloud run_asn run_axfr run_nsec run_records run_wildcard

        # cloud.txt deliberately NOT merged here: bucket URLs are not subdomains.
        cat "$p-records.txt" "$p-axfr.txt" "$p-nsec.txt" "$p-puredns.txt" \
            "$p-asn.txt" 2>/dev/null \
            | normalize "$domain" > "$p-active-a.txt"
        cat "$p-active-a.txt" >> "$output_file"
        sort -u "$output_file" -o "$output_file"
        echo "    active-A merged: $(count_lines "$p-active-a.txt") unique"

        # Seed for Phase B = everything found so far for this domain
        cat "$p-passive.txt" "$p-active-a.txt" 2>/dev/null | sort -u > "$p-seed.txt"

        # ---- Phase B: dependent on seed ----
        run_alterx() {
            if command -v alterx >/dev/null 2>&1 && command -v dnsx >/dev/null 2>&1 && [[ -s "$p-seed.txt" ]]; then
                vcmd "alterx -l seed | dnsx -silent"
                alterx -l "$p-seed.txt" -silent \
                    | dnsx -silent -retry 2 | normalize "$domain" > "$p-alterx.txt"
                echo "    alterx+dnsx: $(count_lines "$p-alterx.txt") resolved"
            else echo "    alterx+dnsx: NOT INSTALLED or empty seed, skipped"; : > "$p-alterx.txt"; fi
        }
        run_recursive() {
            local wl5k="/usr/share/seclists/Discovery/DNS/subdomains-top1million-5000.txt"
            [[ -f "$wl5k" ]] || wl5k="$wordlist"
            if ! command -v puredns >/dev/null 2>&1 || ! command -v massdns >/dev/null 2>&1; then
                echo "    recursive:   NOT INSTALLED, skipped"; : > "$p-recursive.txt"; return
            elif [[ ! -f "$wl5k" || ! -f "$resolvers" || ! -s "$p-seed.txt" ]]; then
                echo "    recursive:   wordlist/resolvers/seed missing, skipped"; : > "$p-recursive.txt"; return
            fi
            # Top 10 parent subdomains (exclude apex), brute each with 5k.
            # Skip known cPanel/shared-hosting defaults and www.* first:
            # seed is sorted, so plain head -10 wastes slots on autoconfig/
            # cpanel/cpcalendars/... and never reaches test/old/new etc.
            # Fall back to the unfiltered list if everything is a default.
            local parents parent i=0
            parents=$(grep -v "^${domain//./\.}$" "$p-seed.txt" \
                | grep -vE '^(autoconfig|autodiscover|cpanel|cpcalendars|cpcontacts|ftp|mail|webdisk|webmail|www)\.' \
                | head -10)
            [[ -z "$parents" ]] && parents=$(grep -v "^${domain//./\.}$" "$p-seed.txt" | head -10)
            : > "$p-recursive.txt"
            for parent in $parents; do
                i=$((i+1))
                ( puredns bruteforce "$wl5k" "$parent" --resolvers "$resolvers" --quiet \
                    --write "$p-recursive-$i-raw.txt" >/dev/null
                  touch "$p-recursive-$i-raw.txt"
                  normalize "$domain" < "$p-recursive-$i-raw.txt" > "$p-recursive-$i.txt" ) &
                if (( i % MAX_JOBS == 0 )); then wait; fi
            done
            wait
            cat "$p"-recursive-*.txt 2>/dev/null | grep -v raw | sort -u > "$p-recursive-all.txt" || true
            # recursive-*.txt glob includes -raw files; rebuild cleanly:
            : > "$p-recursive.txt"
            local f
            for f in "$p"-recursive-[0-9]*.txt; do
                [[ "$f" == *"-raw.txt" ]] && continue
                [[ -f "$f" ]] && cat "$f" >> "$p-recursive.txt"
            done
            sort -u "$p-recursive.txt" -o "$p-recursive.txt"
            echo "    recursive:   $(count_lines "$p-recursive.txt") resolved (top 10 parents x 5k)"
        }
        run_csprecon() {
            if ! command -v csprecon >/dev/null 2>&1; then
                echo "    csprecon:    NOT INSTALLED, skipped"; : > "$p-csprecon.txt"; return
            elif [[ ! -s "$p-seed.txt" ]]; then
                echo "    csprecon:    empty seed, skipped"; : > "$p-csprecon.txt"; return
            fi
            head -200 "$p-seed.txt" | while IFS= read -r host; do
                csprecon -u "https://$host" -s
            done | extract_hosts "$domain" > "$p-csprecon.txt"
            echo "    csprecon:    $(count_lines "$p-csprecon.txt")"
        }
        run_pool run_alterx run_recursive run_csprecon
        show_errors active-B run_alterx run_recursive run_csprecon

        cat "$p-alterx.txt" "$p-recursive.txt" "$p-csprecon.txt" 2>/dev/null \
            | normalize "$domain" >> "$output_file"
        sort -u "$output_file" -o "$output_file"
        echo "    active-B merged into subs.txt"
    fi

    # ================= NAABU (mode 4 ONLY) =================
    if [[ "$MODE" == "4" ]]; then
        if ! command -v naabu >/dev/null 2>&1; then
            echo "    naabu:       NOT INSTALLED, skipped"
        elif [[ ! -s "$output_file" ]]; then
            echo "    naabu:       no hosts, skipped"
        else
            if command -v dnsx >/dev/null 2>&1; then
                dnsx -l "$output_file" -a -resp-only -silent | sort -u > "$p-ips.txt"
            else
                : > "$p-ips.txt"
                local h
                while IFS= read -r h; do dig +short "$h" A; done < "$output_file" \
                    | grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$' | sort -u > "$p-ips.txt"
            fi
            echo "    naabu:       scanning $(count_lines "$p-ips.txt") IPs, top 100 ports..."
            exec 3>&2; exec 2> "$p-naabu.log"
            vcmd "naabu -l ips -top-ports 100 -exclude-cdn"
            naabu -l "$p-ips.txt" -top-ports 100 -exclude-cdn -silent > "$p-naabu.txt"
            touch "$p-naabu.txt"
            cat "$p-naabu.txt" >> "$project_dir/ports.txt"
            sort -u "$project_dir/ports.txt" -o "$project_dir/ports.txt"
            exec 2>&3; exec 3>&-
            echo "    naabu:       $(count_lines "$p-naabu.txt") open -> $project_dir/ports.txt"
            show_errors naabu run_naabu
        fi
    fi

    echo "[+] Done with $domain ($(count_lines "$output_file") total in subs.txt)"
}

single_domain_mode() {
    read -p "Enter the domain: " domain
    read -p "Enter the project name: " project_name

    local project_path="Targets/$project_name"
    mkdir -p "$project_path"
    local output_file="$project_path/subs.txt"
    touch "$output_file"

    enumerate_domain "$domain" "$output_file"

    echo "[*] Deduplicating results..."
    sort -u "$output_file" -o "$output_file"
    echo "[✓] Final subdomains saved to: $output_file ($(wc -l < "$output_file") total)"
}

list_domain_mode() {
    read -p "Enter the path to the domains list file: " domain_list
    read -p "Enter the project name: " project_name

    if [[ ! -f "$domain_list" ]]; then
        echo "File not found! Exiting."
        exit 1
    fi

    local project_path="Targets/$project_name"
    mkdir -p "$project_path"
    local output_file="$project_path/subs.txt"
    touch "$output_file"

    while IFS= read -r domain || [[ -n "$domain" ]]; do
        domain=$(clean_domain "$domain")
        [[ -z "$domain" || "$domain" == \#* ]] && continue
        enumerate_domain "$domain" "$output_file"
    done < "$domain_list"

    echo "[*] Deduplicating all results..."
    sort -u "$output_file" -o "$output_file"
    echo "[✓] Final subdomains saved to: $output_file ($(wc -l < "$output_file") total)"
}

print_colored_banner

# Mode (asked once, used for all domains). MODE=1..4 env overrides.
# 1 Passive only | 2 Active only | 3 Passive+Active | 4 Passive+Active+Naabu
# Naabu port scan runs ONLY in mode 4. No vhost scanning anywhere.
if [[ -z "$MODE" ]]; then
    echo "Enumeration type:"
    echo "1) Passive only"
    echo "2) Active only"
    echo "3) Passive + Active"
    echo "4) Passive + Active + Naabu port scan"
    read -p "Enter your choice (1-4): " MODE
    case $MODE in
        1|2|3|4) ;;
        *) echo "Invalid option. Exiting." ; exit 1 ;;
    esac
    export MODE
fi

# puredns bruteforce wordlist size (modes 2,3,4).
# PURE_WORDLIST env var overrides and skips the question.
if [[ "$MODE" -ge 2 && -z "$PURE_WORDLIST" ]]; then
    echo "Bruteforce wordlist (puredns):"
    echo "1) 5,000 words   - FAST   (seconds, most common names)"
    echo "2) 20,000 words  - MEDIUM (deeper, still quick)"
    echo "3) 110,000 words - SLOW   (deep scan, minutes)"
    read -p "Enter your choice (1, 2 or 3): " wl_choice
    case $wl_choice in
        1) PURE_WORDLIST="/usr/share/seclists/Discovery/DNS/subdomains-top1million-5000.txt" ;;
        2) PURE_WORDLIST="/usr/share/seclists/Discovery/DNS/subdomains-top1million-20000.txt" ;;
        3) PURE_WORDLIST="/usr/share/seclists/Discovery/DNS/subdomains-top1million-110000.txt" ;;
        *) echo "Invalid option. Exiting." ; exit 1 ;;
    esac
    export PURE_WORDLIST
fi

echo "Select mode:"
echo "1) Scan a single domain"
echo "2) Scan a list of domains from file"
read -p "Enter your choice (1 or 2): " choice

case $choice in
    1) single_domain_mode ;;
    2) list_domain_mode ;;
    *) echo "Invalid option. Exiting." ; exit 1 ;;
esac
