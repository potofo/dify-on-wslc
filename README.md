![Dify 1.21.0 × wslc compose](operations/images/dify-wslc-header.svg)

# dify-on-wslc

**English** | [Japanese](README.ja-JP.md)

Run [Dify](https://github.com/langgenius/dify) 1.21.0 natively on Windows 11 with **WSL containers (`wslc`)** and [wslc-compose](https://github.com/bacarndiaye/wslc-compose) — no Docker Desktop and no Ubuntu distribution to install.

This repository contains a step-by-step setup guide (in English and Japanese), a `docker-compose.override.yaml` that adapts Dify to wslc and to corporate networks, helper scripts, and the research and verification records behind them. Dify's own files are never modified, so you can update Dify with `git checkout <tag>`.

> **Status (2026-12-19):** Verified on a personal Windows 11 PC (WSL / wslc 3.0.5.0) with Dify 1.20.0 and wslc-compose 0.7.1: all 15 containers started, and initial setup, a plugin (OpenRouter), a Japanese knowledge base (Elasticsearch + kuromoji), chat, and hybrid search worked (see the [execution report](operations/Dify-1.20.0-wslc-compose-execution-report.md)). For Dify 1.21.0, the `docker/` diff has been reviewed, the override updated, `wslc-compose config` / `--dry-run up -d` verified on wslc-compose 0.7.2 (5 bind mounts, 16 containers, `VECTOR_STORE=elasticsearch-ja`), and actual startup verified on the personal PC. **Operation on a corporate PC behind Cisco Secure Access / Secure Client has not been verified.**

## What you get

![Architecture](operations/images/architecture.svg)

- Dify runs inside the wslc session VM; you operate it from PowerShell with `wslc compose` (the `docker compose` equivalent) and open it at `http://localhost/`.
- **Japanese full-text search:** the vector store is `elasticsearch-ja` (kuromoji analyzer), so hybrid search works with Japanese text.
- **Data stays in named volumes** on the VM's virtual disk; only five configuration paths are shared from Windows (down from 26 in the stock setup).
- **Corporate-network measures** in the override:
  - fixed container subnets (`10.250.0.0/24`–) to avoid route conflicts with VPN clients that route `172.16.0.0/12`;
  - plugin_daemon traffic forced through Dify's SSRF proxy (it bypasses the proxy by default);
  - PyPI mirror auto-detection disabled (plugin_daemon otherwise probes mirrors in China at every start);
  - optional upstream (corporate) proxy for the SSRF proxy, for intranet endpoints such as Azure OpenAI / Microsoft Foundry.

## Requirements

| Software | Version | Notes |
| --- | --- | --- |
| Windows 11 | — | |
| WSL (includes `wslc.exe`) | **3.0.5 or later** | `wsl --update` |
| git | 2.x | |
| uv | 0.11 or later | `winget install --id astral-sh.uv -e`; installs wslc-compose 0.7.2 and a private Python automatically |

Plan for 20 GB of free disk (images are about 9 GB), 8 GiB of RAM, and free ports 80 / 443 / 5003 / 9200. A first-time setup takes about **1.5 hours**, including about 25 minutes of image downloads.

## Getting started

Follow **[the setup procedure](operations/Dify-wslc-compose-setup-guide.md)** (in `operations/`; a Japanese version is also available). In outline:

1. Register this folder as `$env:DIFY_WSLC_HOME`.
2. Install uv and wslc-compose 0.7.2, set the execution policy to RemoteSigned, and put the wslc-compose wrapper first on `PATH` so that `wslc compose` works.
3. Clone Dify 1.21.0 into `dify\`.
4. Copy the override into `dify\docker\` and create `.env`.
5. Run `wslc compose up -d` in `dify\docker\` and open `http://localhost/install`.

Use a normal (non-elevated) PowerShell throughout: elevated and non-elevated shells talk to different wslc sessions. The procedure is also written so that an autonomous AI coding agent can run it; see the section on automated execution in the procedure.

Optional helper scripts in `operations\dify-wslc\` (`setup.cmd`, `dify.cmd`) automate step 4 and daily operations, and manage port and other settings in `settings.psd1`.

### Starting and stopping Dify (after installation)

Run these in a **non-elevated** PowerShell, in the `dify\docker` folder:

```powershell
cd "$env:DIFY_WSLC_HOME\dify\docker"

# Start Dify, then open http://localhost/ in your browser
wslc-compose up -d

# Stop Dify (containers and networks are removed; your data is kept)
wslc-compose down
```

- `wslc compose up -d` and `wslc compose down` do the same thing, once the wrapper is first on `PATH` (step 2 of the procedure). `wslc-compose` works without that PATH setting.
- After `up -d`, wait until `dify-api-1` shows `(healthy)` in `wslc-compose ps`. For a minute or two, the web page may time out or the API may return `502 Bad Gateway`.
- Data (database, uploaded files, plugins, Elasticsearch) is kept in named volumes, so it survives `down`. **`wslc-compose down -v` deletes all data** and cannot be undone.
- Other useful commands: `wslc-compose ps` (status), `wslc-compose logs -n 200 api` (logs), `wslc-compose stop` / `wslc-compose start` (pause and resume without removing containers).

## Repository layout

```text
dify-on-wslc/
├─ operations/
│  ├─ Dify-wslc-compose-setup-guide.md                 Setup guide (main document)
│  ├─ Dify-1.20.0-wslc-compose-verification-report.md  Dry-run verification report (1.20.0)
│  ├─ Dify-1.20.0-wslc-compose-execution-report.md     Execution report (real startup, 1.20.0)
│  ├─ dify-wslc/
│  │  ├─ docker-compose.override.yaml                The override (copied into dify/docker/)
│  │  ├─ setup.cmd / setup.ps1                       Initial setup helper
│  │  ├─ dify.cmd / dify.ps1                         Daily-operation helper
│  │  ├─ settings.psd1                               Optional settings (ports, extra variables)
│  │  └─ common.ps1                                  Shared functions
│  └─ images/                                        SVG figures used in the documents
├─ research/
│  ├─ dify-on-wslc-status.md                         Project status and decision record
│  ├─ wslc-compose-support-and-dify-1.20.0-feasibility.md   wslc-compose support and limitations
│  └─ wslc-mount-limit-investigation.md              Mount-limit investigation on wslc 3.0.5
├─ dify/                                             Dify 1.21.0 clone (created by the guide; not part of this repository)
├─ README.md
└─ LICENSE.txt
```

## Known limitations

- **wslc-compose is an open-source project led by an individual developer, and it is still pre-1.0 (0.x).** Behavior may change between 0.x releases. As of December 19, 2026, the latest version is 0.7.2, and this project was verified with that version. Newer versions may behave differently, so the procedure pins it with `wslc-compose==0.7.2`. It is not Microsoft's official Compose support, which is still in development.
- wslc-compose 0.7.2 does not expand `${...}` in Dify's `envs/**/*.defaults` from the root `.env`, so some `.env` values are ignored. The override and the procedure work around this (see Appendix A of the procedure).
- The upstream-proxy feature supports only Basic authentication; NTLM / Kerberos proxies are not supported. TLS-inspecting proxies require a corporate root CA in the containers, which is not covered yet.
- Hybrid search is selected per knowledge base (or per knowledge-retrieval node) in the Dify UI; it is not enabled by default.

## About wslc-compose

[**wslc-compose**](https://github.com/bacarndiaye/wslc-compose) ([PyPI](https://pypi.org/project/wslc-compose/)) is a Compose-style orchestration tool for WSL containers, created by [Bacar Ndiaye (@bacarndiaye)](https://github.com/bacarndiaye) and released under the MIT License.

Microsoft's `wslc` CLI manages single containers much like `docker run`, but it does not support Compose files yet. wslc-compose fills that gap:

- **Reads your existing Compose files.** It loads `docker-compose.yaml` / `compose.yaml`, applies `.env` interpolation, overrides, profiles, `include` and `extends`, and plans the work.
- **Runs plain `wslc` commands.** It creates networks and volumes, and then starts containers in `depends_on` order, waiting for health checks where required.
- **Has no daemon and no state file.** Project state is kept in container labels, and unchanged containers are left as they are on the next `up`.
- **Is transparent.** `--dry-run` prints every `wslc` command it would run, which makes it easy to learn what Compose does under the hood.
- **Feels like `docker compose`.** It installs a `wslc` wrapper, so `wslc compose up -d`, `ps`, `logs`, `exec`, `down` and other commands work as expected.

This project uses wslc-compose 0.7.2. Its limitations, and how this repository works around them, are described in [the wslc-compose research note](research/wslc-compose-support-and-dify-1.20.0-feasibility.md) (researched on 0.7.1; the same limitations and workarounds apply to 0.7.2).

## Acknowledgements

Many thanks to **Bacar Ndiaye** and the contributors of [wslc-compose](https://github.com/bacarndiaye/wslc-compose). Running a stack as large as Dify on WSL containers, without Docker Desktop, would not have been practical without this tool. Its detailed README, its documentation of known wslc preview issues, and its `--dry-run` output made this investigation much easier.

Thanks also to the [Dify](https://github.com/langgenius/dify) team and to the Microsoft WSL team for [WSL containers](https://learn.microsoft.com/windows/wsl/wsl-container).

## License

This repository (documents, override file, scripts, and figures) is released under the [MIT License](LICENSE.txt). Copyright (c) 2026 potofo.

Third-party software used by the procedure is distributed under its own license and is not included in this repository:

- [Dify](https://github.com/langgenius/dify): Dify Open Source License (based on Apache License 2.0). The `dify/` folder is a clone made by the procedure.
- [wslc-compose](https://github.com/bacarndiaye/wslc-compose): MIT License.
- Container images (Elasticsearch, PostgreSQL, Redis, nginx, Squid, and others): their respective licenses.

"Dify" is a trademark of its respective owner. This project is not affiliated with or endorsed by LangGenius, Microsoft, or Cisco.
