#!/bin/bash

# Function to print a colored banner
print_colored_banner() {
    local yellow="\033[93m"
    local reset="\033[0m"
    local box_border="${yellow}+----------------------------------------+"

    local ascii_art="
  /$$$$$$            /$$             /$$$$$$$$
 /$$__  $$          | $$            |__  $$__/
| $$  \\__/ /$$   /$$| $$$$$$$          | $$  /$$$$$$  /$$$$$$   /$$$$$$$  /$$$$$$
|  $$$$$$ | $$  | $$| $$__  $$         | $$ /$$__  $$|____  $$ /$$_____/ /$$__  $$
 \\____  $$| $$  | $$| $$  \\ $$         | $$| $$  \\__/ /$$$$$$$| $$      | $$$$$$$$
 /$$  \\ $$| $$  | $$| $$  | $$         | $$| $$      /$$__  $$| $$      | $$_____/
|  $$$$$$/|  $$$$$$/| $$$$$$$/         | $$| $$     |  $$$$$$$|  $$$$$$$|  $$$$$$$
 \\______/  \\______/ |_______/          |__/|__/      \\_______/ \\_______/ \\_______/
    "

    echo -e "$box_border"
    echo -e "${yellow}|                                      |"
    echo -e "${yellow}|${ascii_art}  |"
    echo -e "${yellow}|                                      |"
    echo -e "${yellow}|       Credits: Siddiq Ahmad          |"
    echo -e "$box_border"
    echo -e "$reset"
}

# Function to enumerate subdomains
enumerate_domain() {
    local domain=$1
    local output_file=$2

    echo "[*] Enumerating subdomains for $domain..."

    subfinder -d "$domain" -silent | tee -a "$output_file"
    assetfinder --subs-only "$domain" | tee -a "$output_file"
    findomain -t "$domain" -q | tee -a "$output_file"
    chaos -d "$domain" -o "$output_file"
    # crt.sh
    curl -s "https://crt.sh/?q=%25.$domain&output=json" |
        jq -r '.[].name_value' 2>/dev/null |
        sed 's/\*\.//g' |
        tr '\n' '\n' >> "$output_file"

    # web.archive.org
    curl -s "http://web.archive.org/cdx/search/cdx?url=*.$domain/*&output=text&fl=original&collapse=urlkey" |
        sed -e 's_https*://__' -e 's/\\/.*//' -e 's/:.*//' -e 's/^www\\.//' >> "$output_file"

    echo "[+] Done with $domain"
}

# Single domain mode
single_domain_mode() {
    read -p "Enter the domain: " domain
    read -p "Enter the project name: " project_name

    local project_path="Targets/$project_name"
    mkdir -p "$project_path"

    local output_file="$project_path/subs.txt"

    enumerate_domain "$domain" "$output_file"

    echo "[*] Deduplicating results..."
    sort -u "$output_file" -o "$output_file"

    echo "[✓] Final subdomains saved to: $output_file"
}

# Multiple domains mode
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

    while IFS= read -r domain; do
        [[ -z "$domain" ]] && continue
        enumerate_domain "$domain" "$output_file"
    done < "$domain_list"

    echo "[*] Deduplicating all results..."
    sort -u "$output_file" -o "$output_file"

    echo "[✓] Final subdomains saved to: $output_file"
}

# Main
print_colored_banner

echo "Select mode:"
echo "1) Scan a single domain"
echo "2) Scan a list of domains from file"
read -p "Enter your choice (1 or 2): " choice

case $choice in
    1) single_domain_mode ;;
    2) list_domain_mode ;;
    *) echo "Invalid option. Exiting." ; exit 1 ;;
esac
