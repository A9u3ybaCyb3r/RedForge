# PentestKit

An interactive, categorized tool installer for Kali Linux and Parrot Security. Menu-driven, safe to re-run, shows what's already installed before it does anything, and covers the full workflow: OSINT, web app testing, AD attacks, privesc, C2 (built around Sliver), pivoting, phishing, cloud (AWS), and OPSEC.

**87 tools across 14 categories.** For the internal architecture and a full cookbook on adding new tools, see [`DOCUMENTATION.md`](./DOCUMENTATION.md).

> For authorized penetration testing and red team engagements only.

---

## Requirements

- Kali Linux or Parrot Security (Debian-based — other distros will run with a warning)
- `bash`, `sudo`
- Internet access (most tools install via `apt`, `pipx`, `go install`, or `git clone`)

## Quick start

```bash
chmod +x pentestkit
./pentestkit                  # interactive menu
./pentestkit --dry-run        # interactive menu, prints commands without running them
./pentestkit list             # list every category and tool, with install status
./pentestkit install ad       # install every tool in a category
./pentestkit install ad netexec   # install a single tool
./pentestkit install-all      # install everything, every category
./pentestkit shell            # set up an Exegol-style zsh (autosuggestions, fzf, history tuning, prompt)
```

Always dry-run first if you're unsure what a category or `install-all` will do — it prints every command it would run without executing anything.

## What it does

- **Installed-status detection** — every tool shows `✓ installed` or `○ not installed` before you commit to anything, in both the menu and `list`/dry-run output. Category and "install everything" prompts show a pre-flight count (`N/M already installed`).
- **Distro + environment detection** — detects Kali vs. Parrot vs. other Debian-based distros, and detects bare metal vs. VM (VMware/VirtualBox/QEMU-KVM) via `systemd-detect-virt`, shown under the banner on every run.
- **System Optimization category** — installs the matching hypervisor guest-tools package automatically (no-op on bare metal), disables screen-lock/suspend on GNOME or XFCE for long engagement sessions, and silences the PC speaker.
- **`shell` command** — a self-contained Exegol-style zsh setup (autosuggestions, syntax highlighting, tuned history, custom prompt). Checks whether it's already configured and offers to refresh instead of duplicating config. Uses the same managed `~/.zshrc` blocks as the companion `pimpmypentest` script, so either one is safe to run without conflicting with the other.
- **Dry-run mode** (`--dry-run`) — walks the entire flow (menu, category installs, `shell`) and prints every command it would run, without executing or writing anything.
- **Tools directory** — anything downloaded, cloned, or built lands under `~/Desktop/Tools`, organized into subfolders by use case (`windows-bins/`, `shells/`, `windows-scripts/`, and a per-tool folder for git clones).

## Commands reference

| Command | What it does |
|---|---|
| `./pentestkit` | Interactive menu |
| `./pentestkit --dry-run` | Interactive menu, no commands actually run |
| `./pentestkit list` | List all categories and tools with install status |
| `./pentestkit install <category>` | Install every tool in a category |
| `./pentestkit install <category> <tool>` | Install a single tool |
| `./pentestkit install-all` | Install everything, every category |
| `./pentestkit shell` | Configure the Exegol-style zsh setup |
| `./pentestkit help` | Usage + category list |

## Tool inventory

### OSINT
| Tool | What it's for |
|---|---|
| theHarvester | Email/subdomain/employee-name recon aggregator across search engines and public APIs |
| SpiderFoot | Automated OSINT with 200+ modules and a local web UI for pivoting through results |
| Amass | OWASP subdomain enumeration and external attack-surface mapping |
| Sherlock | Username enumeration across hundreds of social platforms |
| Maigret | Deeper username OSINT than Sherlock — 200+ sites plus profile-detail parsing/report generation |
| GHunt | Google account OSINT — Gaia ID resolution, Calendar, Maps reviews, and other exposed Google account artifacts |
| Recon-ng | Modular web recon framework — Metasploit-style workspace with dozens of API-backed recon modules |
| dnsrecon | DNS enumeration — records, zone transfers, subdomain brute-forcing, SRV/reverse lookups |
| Sublist3r | Subdomain enumeration aggregating multiple search engines and DNS sources |
| Metagoofil | Harvests public documents (pdf/doc/xls/etc.) from a domain and extracts metadata |
| ExifTool | Reads/strips metadata from images and documents — GPS coordinates, authorship, device info |
| Holehe | Checks an email against 120+ sites' password-reset/signup flows to find where it's registered |
| h8mail | Email breach/OSINT hunting across breach-data sources (local + API-backed, incl. HaveIBeenPwned) |
| Shodan CLI | Command-line client for Shodan's internet-wide device/service search |

### Web App Pentesting
| Tool | What it's for |
|---|---|
| Burp Suite Community | Industry-standard intercepting proxy for manual and semi-automated web app testing |
| ffuf | Fast Go-based fuzzer — directories, parameters, headers, vhosts |
| sqlmap | SQL injection detection and exploitation automation |
| Nuclei | Template-driven vulnerability scanner (ProjectDiscovery) with a huge community template library |
| feroxbuster | Recursive content discovery, faster than dirsearch on large trees |
| WPScan | WordPress-specific vulnerability, plugin, and user enumeration scanner |
| Nikto | Classic web server scanner — dangerous files, outdated software, misconfigurations |
| wfuzz | Veteran web fuzzer — payload injection into any part of a request |
| WhatWeb | Web technology fingerprinting — CMS, frameworks, JS libraries, version leaks |
| testssl.sh | TLS/SSL configuration scanner — cipher weaknesses, cert issues, known vulns |
| Commix | Automated OS command injection detection and exploitation |
| Arjun | HTTP parameter discovery — finds hidden GET/POST/JSON parameters |
| jwt_tool | JWT security testing — signature tampering, alg-confusion, claim fuzzing |
| XSStrike | Advanced XSS detection — context-aware payload generation, DOM analysis, WAF bypass |

### Phishing
| Tool | What it's for |
|---|---|
| GoPhish | Open-source phishing campaign framework — templates, landing pages, tracking, dashboards |

### Active Directory Tools
| Tool | What it's for |
|---|---|
| Impacket | Python classes for SMB/Kerberos/etc. — the backbone of most AD attack tooling |
| BloodHound (GUI/CE) | Graph-based AD/Azure attack path analysis — self-hosted Community Edition web UI |
| BloodHound CLI | Official CLI for managing a self-hosted BloodHound CE deployment |
| BloodHound.py (CE Ingestor) | Python ingestor that collects AD data for BloodHound CE |
| BloodyAD | AD privilege escalation framework for DACL/ACL abuse |
| Certipy | AD CS enumeration and abuse — finds and exploits ESC1-style misconfigurations |
| ASRepCatcher | Captures AS-REP hashes on the fly during password-spray-style AS-REQs |
| ldapdomaindump | Dumps an AD domain via LDAP into human-readable HTML/JSON/greppable reports |
| NetExec | Swiss-army-knife network protocol pentesting tool — successor to CrackMapExec |
| SCCMSecrets.py | Exploits misconfigured SCCM Policies/Network Access Accounts to extract credentials |
| Pre2k | Finds/exploits pre-Windows 2000 compatible computer accounts with default passwords |
| bofhound | Parses Cobalt Strike/Sliver BOF AD-collection output into BloodHound-importable JSON |
| PKINITtools | Kerberos PKINIT abuse scripts (certificate-based auth attacks) |
| pywhisker | Abuses msDS-KeyCredentialLink for Shadow Credentials attacks |
| targetedKerberoast | Kerberoasts accounts without needing an SPN-granting privilege |
| Inveigh | Windows-side LLMNR/NBNS/mDNS spoofer and MITM tool |
| DomainPasswordSpray | PowerShell password-spraying script that respects lockout policy |
| ADScan Pro | Automated AD scanning/enumeration tool with its own install+start lifecycle |
| Responder | LLMNR/NBT-NS/mDNS poisoner — captures NTLMv2 hashes |
| Coercer | Automates authentication-coercion attacks (PetitPotam-style) |
| Kerbrute | Fast Kerberos pre-auth username enumeration and password spraying |
| enum4linux-ng | Modernized SMB/AD enumeration — actively maintained successor to enum4linux |
| SharpHound | Official native Windows BloodHound collector |
| Rubeus | Kerberos ticket abuse toolkit — ticket requests, kerberoasting, ASREPRoasting |

### Privilege Escalation
| Tool | What it's for |
|---|---|
| PEASS-ng (linPEAS/winPEAS) | The canonical automated priv-esc enumeration pair |
| pspy | Root-less Linux process/cron monitoring |
| linux-exploit-suggester | Suggests known local-privesc kernel/CVE exploits |
| Seatbelt | .NET Windows situational-awareness/privesc-check tool (GhostPack) |
| PrivescCheck | PowerShell equivalent of winPEAS/PowerUp |

### Command & Control / Shells
| Tool | What it's for |
|---|---|
| Penelope | Modern netcat replacement / shell handler for RCE post-exploitation |
| Sliver C2 | Full-featured, open-source C2 framework (Cobalt Strike-style implants) |
| rlwrap | Readline wrapper — history/arrow-key editing for raw netcat shells |
| PHP Reverse Shell | Single-file PHP reverse shell for web app RCE / file upload exploitation |
| Netcat64 (Windows) | Static nc64.exe binary for Windows targets |
| Chisel | Single-binary fast TCP/UDP tunneling over HTTP |
| Donut | Converts PE/.NET assemblies into position-independent shellcode |
| Evilginx | Reverse-proxy phishing framework for session/token capture |

### Pivoting & Tunneling
| Tool | What it's for |
|---|---|
| Ligolo-ng | Tunneling/pivoting tool using TUN interfaces |

### Reconnaissance & Scanning
| Tool | What it's for |
|---|---|
| Naabu | Fast Go-based port scanner (ProjectDiscovery) |
| Gobuster | Fast Go-based directory/DNS/vhost brute-forcer |
| Dirsearch | Directory/file brute-forcer for web content discovery |
| SMB_Killer.py | Forces SMB signing-off targets to respond, for relay-attack setup validation |
| UDPz | Docker-based UDP service scanner/prober |

### Web & File Transfer
| Tool | What it's for |
|---|---|
| Updog | SimpleHTTPServer replacement with upload support, ad hoc SSL, basic auth |

### Windows Post-Exploitation Binaries
| Tool | What it's for |
|---|---|
| Mimikatz | Credential extraction (LSASS dumping, Kerberos ticket abuse) |
| LaZagne | Retrieves passwords stored locally on a Windows host |
| JuicyPotatoNG | Windows privesc via token impersonation |
| Sysinternals Suite | Microsoft's official Windows admin/troubleshooting toolset |

### Cloud (AWS)
| Tool | What it's for |
|---|---|
| AWS CLI | Official AWS command-line tool — credential/session setup |
| Pacu | AWS exploitation framework (Rhino Security Labs) |

### OPSEC
| Tool | What it's for |
|---|---|
| RedWarden | Malleable C2 redirector — filters/cloaks traffic in front of a listener |
| Mangle | Randomizes PE metadata/signatures on payloads to dodge static AV/EDR |
| proxychains-ng | Force any TCP client through a SOCKS/HTTP proxy chain |

### System & Quality of Life
| Tool | What it's for |
|---|---|
| Sublime Text | Text editor for quick script edits/report writing |
| System Update (reminder) | Not automated — prints the `apt update/upgrade` commands to run yourself |

### System Optimization (VM/Bare-Metal)
| Tool | What it's for |
|---|---|
| VM Guest Tools | Installs the guest-additions package matching the detected hypervisor |
| Disable Power Management | Disables screen blanking/suspend/lock on GNOME or XFCE |
| Silence PC Speaker | Blacklists the pcspkr kernel module |

## Adding a new tool

Short version: pick an install pattern (apt package / pipx package / `go install` binary / git clone), add four lines (`TOOL_NAME`, `TOOL_DESC`, `TOOL_CHECK`, `install_<key>`), and add the key to `CATEGORY_TOOLS`. Full worked examples for every pattern — including the "already installed?" check syntax — are in [`DOCUMENTATION.md`](./DOCUMENTATION.md#adding-a-new-tool).
