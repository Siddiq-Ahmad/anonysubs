<pre>
<span style="color:#f1c40f;">
  /$$$$$$            /$$             /$$$$$$$$                                    
 /$$__  $$          | $$            |__  $$__/                                    
| $$  \__/ /$$   /$$| $$$$$$$          | $$  /$$$$$$  /$$$$$$   /$$$$$$$  /$$$$$$ 
|  $$$$$$ | $$  | $$| $$__  $$         | $$ /$$__  $$|____  $$ /$$_____/ /$$__  $$
 \____  $$| $$  | $$| $$  \ $$         | $$| $$  \__/ /$$$$$$$| $$      | $$$$$$$$
 /$$  \ $$| $$  | $$| $$  | $$         | $$| $$      /$$__  $$| $$      | $$_____/
|  $$$$$$/|  $$$$$$/| $$$$$$$/         | $$| $$     |  $$$$$$$|  $$$$$$$|  $$$$$$$
 \______/  \______/ |_______/          |__/|__/      \_______/ \_______/ \_______/
</span>
</pre>

# 🔍 Sub Trace

A **fast, clean, and reliable penetration testing automation tool** for **subdomain enumeration** and **alive host discovery**, built for bug bounty hunters, red teamers, and cybersecurity students.

Sub Trace combines multiple industry-standard tools into a **single, interactive workflow** — passive, active, or both — producing **deduplicated subdomains** and **clean, HTTPS-preferred alive URLs**, ready for further testing.

> ⚡ Built with simplicity, speed, and real-world recon in mind.

---

## ✨ Features

### 🧭 Subdomain Enumeration (`subs.sh`)

* **4 modes:**
  * `1` → Passive only (third-party data, zero packets to the target)
  * `2` → Active only
  * `3` → Passive + Active
  * `4` → Passive + Active + Naabu port scan (only mode that port-scans)
* **Passive sources:** subfinder, assetfinder, findomain, github-subdomains, crt.sh, Wayback CDX, amass, gau
* **Active stages:** wildcard DNS detection, DNS record mining, AXFR, NSEC walking, puredns + massdns bruteforce, ASN + reverse DNS, cloud bucket enumeration, alterx + dnsx permutations, recursive bruteforce, csprecon
* **Parallel:** 5 tools at once, next starts when one finishes (`MAX_JOBS=3 ./subs.sh` to change)
* **No data loss:** every tool writes its own file under `temp/`, then everything merges into `subs.txt`
* **Clean output:** lowercase, wildcards/junk/out-of-scope names filtered, automatic deduplication
* **Verbose:** shows each command + per-tool logs and errors (`VERBOSE=0 ./subs.sh` for quiet)
* Supports **single domain** and **multiple domain list** modes
* Missing tool / wordlist / API key = skipped with a message, never a crash
* Bruteforce wordlist menu: 5,000 FAST / 20,000 MEDIUM / 110,000 SLOW

### 🌐 Alive Host Detection (`alive.sh`)

* Probes subdomains using **httpx** (JSON + jq, ports preserved)
* Detects HTTP status codes (`200, 403`), page titles, and technologies
* Scans multiple ports: `80, 443, 8080, 8000, 8443`
* Automatically **prefers HTTPS over HTTP**
* Produces a **clean, minimal alive URL list**

### 📁 Clean Project Structure

```
Targets/
└── project-name/
    ├── subs.txt           # All discovered subdomains (deduped)
    ├── urls.txt           # Archive URLs from gau
    ├── cloud.txt          # Cloud bucket URLs (active modes)
    ├── ports.txt          # Naabu results (mode 4 only)
    ├── httpx.json         # Raw httpx JSON
    ├── httpx-full.txt     # Full httpx output
    ├── alive.txt          # Clean alive URLs (HTTPS preferred)
    └── temp/              # Per-tool raw results + logs
```

---

## 🛠️ Requirements

Linux (Kali recommended), bash, and the tools below in your `$PATH`. Missing tools are skipped automatically.

**Core:** `curl` `jq` `dig`

**Passive:** `subfinder` `assetfinder` `findomain` `github-subdomains` `amass` `gau`

**Active:** `puredns` `massdns` `alterx` `dnsx` `asnmap` `mapcidr` `ldns-walk` `csprecon` `cloud_enum` `naabu`

**Alive:** `httpx`

**Wordlists:** SecLists (`/usr/share/seclists/Discovery/DNS/`)

```bash
sudo apt install -y amass getallurls massdns seclists ldnsutils dnsutils jq curl
go install github.com/projectdiscovery/subfinder/v2/cmd/subfinder@latest
go install github.com/projectdiscovery/httpx/cmd/httpx@latest
go install github.com/projectdiscovery/dnsx/cmd/dnsx@latest
go install github.com/projectdiscovery/alterx/cmd/alterx@latest
go install github.com/projectdiscovery/asnmap/cmd/asnmap@latest
go install github.com/projectdiscovery/mapcidr/cmd/mapcidr@latest
go install github.com/projectdiscovery/naabu/v2/cmd/naabu@latest
go install github.com/tomnomnom/assetfinder@latest
go install github.com/gwen001/github-subdomains@latest
go install github.com/d3mondev/puredns/v2@latest
go install github.com/edoardottt/csprecon@latest
uv tool install git+https://github.com/initstring/cloud_enum

# puredns resolvers
mkdir -p ~/.config/puredns
curl -o ~/.config/puredns/resolvers.txt https://raw.githubusercontent.com/trickest/resolvers/main/resolvers.txt
```

> 🔑 **API keys (optional, big yield boost):** free keys for subfinder sources — github, virustotal, alienvault, netlas, domainsproject, urlscan — go in `~/.config/subfinder/provider-config.yaml` (urlscan needs subfinder v2.13+: `subfinder -up`). github-subdomains needs a GitHub token in `~/.config/github-subdomains/tokens.txt`. **Never commit your keys.**

---

## 🚀 Installation

```bash
git clone https://github.com/Siddiq-Ahmad/anonysubs.git
cd anonysubs
chmod +x subs.sh alive.sh
```

---

## 🧪 Usage

### 1️⃣ Subdomain Enumeration

```bash
./subs.sh
```

Choose mode (`1` Passive / `2` Active / `3` Both / `4` Both + Naabu), wordlist size (active modes), then:

* `1` → Scan a single domain
* `2` → Scan a list of domains from a file

📌 Output is automatically saved under `Targets/<project-name>/`

Non-interactive: `MODE=1 ./subs.sh` (passive only, no mode question)

### 2️⃣ Alive Host Detection

```bash
./alive.sh
```

* Uses `subs.txt` from the selected project
* Runs httpx with optimized flags
* Outputs full scan results + clean alive URLs only

---

## 🔐 Why Sub Trace?

✔ Combines **best recon tools** into one flow
✔ Passive mode sends **zero packets** to the target — safe for strict programs
✔ Eliminates duplicate noise
✔ Keeps results **organized per project**, with per-tool raw files + logs
✔ Prefers **real, exploitable HTTPS targets**
✔ Beginner-friendly, yet **professional-grade**

Perfect for:

* Bug bounty reconnaissance
* Penetration testing engagements
* Learning real-world recon workflows

---

## 📌 Example Workflow

```bash
./subs.sh      # Enumerate subdomains (pick your mode)
./alive.sh     # Find alive targets
```

Result → A clean list of alive endpoints ready for testing.

---

## 👨‍💻 Author

**Siddiq Ahmad**
Student • Independent Security Researcher

> "recon is not a phase — it's the foundation."

---

## ⚠️ Disclaimer

This tool is intended **for educational purposes and authorized security testing only**.

❌ Do **NOT** use against systems you do not own or have explicit permission to test. Active modes send DNS traffic at the target and mode 4 port-scans — check your program's rules before picking a mode.

The author takes **no responsibility** for misuse.

---
## 🔗 Connect with Me
<p align="left"> <a href="https://qa.linkedin.com/in/siddiqe-ahmad-614a14377" target="_blank"> <img src="https://img.shields.io/badge/LinkedIn-0A66C2?style=for-the-badge&logo=linkedin&logoColor=white"/> </a> <a href="https://www.instagram.com/ismee_6iddiq/" target="_blank"> <img src="https://img.shields.io/badge/Instagram-E4405F?style=for-the-badge&logo=instagram&logoColor=white"/> </a> <a href="https://siddiqahmad.rf.gd" target="_blank"> <img src="https://img.shields.io/badge/Portfolio-000000?style=for-the-badge&logo=firefox&logoColor=white"/> </a> </p>

## ⭐ Support

If you find this project useful:

* ⭐ Star the repository
* 🐞 Report issues
* 🤝 Contribute improvements

Happy hunting! 🐞⚔️
