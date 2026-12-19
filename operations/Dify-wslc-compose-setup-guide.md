![Dify 1.21.0 × wslc compose: start Dify from PowerShell with wslc compose](images/dify-wslc-header.svg)

# Running Dify 1.21.0 with wslc-compose (native Windows)

Audience: people who want to run Dify 1.21.0 on Windows 11 with WSL containers (`wslc`)
Versions: WSL 3.0.5.0 / wslc-compose 0.7.2 / Dify 1.21.0
Background research: [wslc-compose support and Dify 1.20.0 feasibility](../research/wslc-compose-support-and-dify-1.20.0-feasibility.md) (researched on 1.20.0)

> **Verification status (2026-12-19):** On Dify 1.20.0 (wslc-compose 0.7.1), every chapter passed dry-run verification ([verification report](Dify-1.20.0-wslc-compose-verification-report.md)), and all services were started on a test PC where the API, the web UI, initial setup, a plugin, a Japanese knowledge base, chat, hybrid search, and data persistence were confirmed ([execution report](Dify-1.20.0-wslc-compose-execution-report.md)). For Dify 1.21.0, the `docker/` diff was reviewed, `docker-compose.override.yaml` was updated (`worker_external_agents`), `wslc-compose config` / `--dry-run up -d` were verified on wslc-compose 0.7.2 (5 bind mounts, 16 containers, `VECTOR_STORE=elasticsearch-ja`, and `1.21.0` / `0.6.17-local` images), and actual startup on the test PC was verified. **Operation behind Cisco Secure Access (Cisco SSE) on a corporate PC has not been verified.**

This guide is written so that it can be followed by a person, and also **run automatically by an autonomous AI coding agent** (see "Automated execution by an autonomous AI agent").

Dify is operated with **`wslc compose`**, the equivalent of Docker Compose's `docker compose`. Helper scripts that automate setup and daily operations (`setup.cmd` / `dify.cmd`) are described in Appendix F.

## The environment you will build

When you finish this guide, you will have the following environment.

![The environment: PowerShell on Windows creates containers in the wslc session VM with wslc compose. Containers join networks with fixed subnets, data is stored in named volumes, only five configuration paths are shared from Windows, and nginx port 80 is published to Windows](images/architecture.svg)

How to read the figure:

- **Left (Windows 11):** what you operate. You run `wslc compose` in a non-elevated PowerShell to create the containers, and open `http://localhost/` in a browser to use Dify. The project folder (`$env:DIFY_WSLC_HOME`) holds Dify itself and the configuration files this guide adds (`.env` and the override).
- **Right (wslc session VM):** where Dify actually runs. It is the Linux environment built into WSL; Docker Desktop and distributions such as Ubuntu are not used.
  - **Containers:** Dify runs as 15 containers, including nginx, web, api, worker, the database, and Elasticsearch.
  - **Networks:** the containers join networks with address ranges (`10.250.x.x`) chosen not to overlap with corporate networks. ssrf_proxy relays outbound traffic (Appendix G).
  - **Named volumes:** data such as the database and uploaded files is stored on the VM's virtual disk, not in Windows folders.
- **Arrows between the two sides:** creating containers ("create"), publishing nginx port 80 to Windows, and sharing five configuration paths from Windows folders.

Appendix D explains the design in detail (what the override changes and why).

## Overview of the steps

![Overview: 0 register the folder → 1 install tools → 2 get Dify → 3 place the configuration files (first time only) → 4 start and check](images/overview-steps.svg)

> **This section is an overview. Do not paste and run the commands shown here.** Check the "Prerequisites" and then follow the chapters in order, starting with chapter 1. The chapters include the points where you must reopen PowerShell and the checks you should run along the way.

| Step | What you do | Main commands | Details | When |
| --- | --- | --- | --- | --- |
| 0 | Register the project folder as an environment variable | `$env:DIFY_WSLC_HOME` | 1-2 | First time only |
| 1 | Install uv and wslc-compose, and set the execution policy and PATH | `uv tool install`, `wslc compose version` | Chapter 2 | First time only |
| 2 | Get Dify 1.21.0 | `git clone ... dify` | Chapter 3 | First time only |
| 3 | Copy the override, create `.env`, and check the configuration | `wslc compose config` | Chapter 4 | First time only |
| 4 | Start Dify and open it in a browser | `wslc compose up -d` | Chapters 5 and 6 | Every time |

- Do all the work in a **non-elevated PowerShell** (see "How to start PowerShell" under "Prerequisites"). An elevated PowerShell is needed only to update WSL (1-1) and for troubleshooting (Appendix E).
- For operations after startup (stopping, viewing logs, and so on), see chapter 7. The finished setup matches the figure in "The environment you will build".
- A helper script (`setup.cmd`) automates step 3 (chapter 4) and also checks the prerequisites (Appendix F).

### Estimated time

For a first-time installation, allow **about 1 hour 30 minutes in total**. About 25 minutes of this is waiting for container images to download (you can do other work meanwhile).

| Step | Contents | Your work | Waiting | Basis (measured on the test PC, etc.) |
| --- | --- | --- | --- | --- |
| — | Read and check the prerequisites | ~10 min | — | Time to read this guide |
| 0 (ch. 1) | Check prerequisites, register the project folder | ~5 min | — | The commands finish in seconds |
| 1 (ch. 2) | Install uv and wslc-compose, execution policy, PATH | ~10 min | ~1 min | Installing wslc-compose took about 6 seconds, including fetching Python. PowerShell is reopened twice |
| 2 (ch. 3) | Get Dify | ~2 min | ~1 min | `git clone` took about 25 seconds (about 190 MB) |
| 3 (ch. 4) | Copy the override, create `.env`, check the configuration | ~5 min | — | `config` and the dry run take seconds |
| 4 (ch. 5) | Start | ~1 min | **~25 min** | The first `up -d` took about 24 minutes, mostly downloading images (about 9 GB in total); this depends heavily on your connection speed |
| 4 (ch. 6) | Check (containers, subnet, kuromoji) | ~5 min | ~2 min | Right after startup, the web UI takes 1–2 minutes to respond |
| 4 (ch. 6, 6-2) | Initial setup in the web UI (create the admin account, register a plugin and models, create a knowledge base, check chat and hybrid search) | ~20–30 min | — | A user took about 20 minutes from creating the admin account to running a chat. Importing one document (193 chunks) took about 2 minutes; this depends on the amount of documents |
| **Total** | | **~60 min** | **~30 min** | |

From the second time on:

| Operation | Time | Basis |
| --- | --- | --- |
| Start (`wslc compose up -d`, images already downloaded) | A few minutes up to about 4 minutes, plus 1–2 minutes until the web UI responds | `up -d` after `down` took about 3 min 40 s (including re-downloading the Elasticsearch plugins) |
| Stop → start (`stop` → `start`) | ~5–6 min | Measured at about 6 minutes (including waiting for the API to respond) |
| Remove (`down`; data is kept) | ~4–5 min | Measured at about 4 min 20 s |

Notes:

- **Image download time varies greatly with your connection speed.** About 9 GB is downloaded. If many participants of a hands-on session download at the same time, the load on the corporate network becomes large.
- **Not included:** updating WSL (elevated PowerShell), corporate-network settings (Appendix G, including coordination with network administrators), and troubleshooting.
- **With the helper script:** step 3 (chapter 4) can be replaced by running `setup.cmd` (about a minute) (Appendix F). Steps 0–2 are not shortened.
- These are estimates based on measurements on the test PC (Windows 11, 16 CPU cores, 25 GiB of VM memory) and on a user's actual time in the web UI.

## Automated execution by an autonomous AI agent

This guide is designed not only for people but also so that **an autonomous AI coding agent (such as Claude Code) can read it and install Dify by running the PowerShell commands in order**. The verification of this guide was itself done by an AI agent running its commands.

### What makes automated execution possible

| Design | Details |
| --- | --- |
| No fixed paths | Only the first `cd` in 1-2 has to be edited. All later commands use `"$env:DIFY_WSLC_HOME\..."`, so they can be run as they are |
| No interaction | Creating `.env` (including generating a token), copying the override, and checking the configuration are written as PowerShell commands that ask for no input |
| Results can be checked mechanically | Each check states the expected output (for example, `Test-Path` returns `True`, `wslc compose version` shows `wslc-compose 0.7.2`, the mount `Count` is 5, the output contains `-e VECTOR_STORE=elasticsearch-ja`, `"Subnet": "10.250.0.0/24"`) |
| Effects can be checked beforehand | `wslc compose --dry-run ...` shows the wslc commands that would run, without changing anything. Note that even when containers are already running, it shows a plan that creates every container (in reality, only changed containers are recreated). Use it for the first check and to inspect the generated commands |
| Safe to rerun | `wslc compose up -d` leaves unchanged containers alone. `setup.cmd` keeps an existing `.env` (it only appends missing setting lines). `wslc compose config` changes nothing |
| Success is shown by the exit code | wslc-compose and `setup.cmd` / `dify.cmd` return exit code 1 on failure (`$LASTEXITCODE`) |
| Guidance on failure | Appendix E maps error messages to fixes |

### Rules for AI agents

Read the following parts of the human-oriented procedure differently when an AI agent runs it (each was tested in an AI agent's shell on the test PC).

- **"Close PowerShell and reopen it non-elevated"** (2-1, 2-3): an agent may not be able to reopen its shell. Instead, reload PATH in the same shell.

  ```powershell
  $env:PATH = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')
  if (Test-Path $PROFILE) { . $PROFILE } else { $env:PATH = "$env:USERPROFILE\.local\bin;$env:PATH" }
  ```

  `$env:DIFY_WSLC_HOME` may also be missing in a newly started shell. Check the value before each command, and if it is empty, rerun the two lines of 1-2 (`$env:DIFY_WSLC_HOME = ...`).
- **Commands that ask for confirmation:** run `Set-ExecutionPolicy` (2-2) with `-Force` so that it does not wait for `Y`.
- **Do not use commands that never finish:** always add `-d` to `wslc compose up`. Get logs with a line count, such as `wslc compose logs -n 200 <service>` (`-f` never finishes).
- **Privileges:** run in a non-elevated shell (without administrator rights). In an elevated shell, the containers are created in a different wslc session (see "How to start PowerShell" under "Prerequisites").
- **Check as you go:** before moving to the next chapter, confirm that each check returns the expected output. If it does not, see Appendix E. If that does not solve the problem, stop and report to a person.

### Points that need a person's decision or action

An AI agent must not do the following on its own judgment. Ask a person, or have a person do it.

| Item | Reason |
| --- | --- |
| Operations that need an elevated PowerShell (`wsl --update` in 1-1, `Restart-Service WslService` in Appendix E) | They need UAC approval and affect WSL on the whole PC |
| `wslc compose down -v`, `wsl --shutdown` | They delete data or stop WSL and containers on the PC. They cannot be undone |
| Changing the execution policy and the PowerShell profile (2-2, 2-3) | They permanently change the user's PC settings. Get consent first |
| Corporate-network values (subnets, allow-lists, corporate proxy host name and credentials in Appendix G) | They need internal information and affect security. Get the values from a person |
| Operations in the Dify UI (creating the admin account in chapter 6, model provider API keys, knowledge settings) | They need a browser and the entry of credentials |
| Judging compliance with corporate policy (for example, whether WSL is allowed) | This is an organizational decision |

> The helper script's `dify.cmd down -v` asks you to type `DELETE`, so it stops even if an AI agent runs it by mistake (Appendix F). `wslc compose down -v`, on the other hand, runs without confirmation.

## Prerequisites

### Software you prepare

| # | Software | Required version | Purpose | How to get it | Verified version |
| --- | --- | --- | --- | --- | --- |
| 1 | **Windows 11** | — | Runtime environment | — | 10.0.26300 |
| 2 | **WSL (includes `wslc.exe`)** | **3.0.5 or later** | Runs the containers | `wsl --update` (on corporate PCs, follow your IT department's distribution) | 3.0.5.0 |
| 3 | **git** | 2.x | Getting and updating Dify | Assumed to be installed | 2.43.0 |
| 4 | **uv** | 0.11 or later | Installs wslc-compose and fetches the Python it needs | `winget install --id astral-sh.uv -e` (chapter 2) | 0.11.11 |

- With WSL older than 3.0.5, `restart: always` (automatic recovery after a Windows restart) does not work.
- uv is a single executable and needs no administrator rights. **You do not need to install Python yourself.**

### Installed automatically by uv

| Software | Version | Notes |
| --- | --- | --- |
| wslc-compose | **Pinned to 0.7.2** | A tool that translates Compose files into wslc commands and runs them (an open-source project led by an individual developer, MIT License; the latest version as of December 19, 2026). Provides the `wslc compose` / `wslc-compose` commands |
| Python | Chosen automatically by uv (3.14.4 during verification) | uv downloads its own copy even if the PC has no Python. Existing Python installations are not affected |
| PyYAML | 6.0.x | A library used by wslc-compose |

### Included with Windows

| Software | Purpose |
| --- | --- |
| winget (App Installer) | Installing uv |
| PowerShell (5.1 or 7) | Running this procedure. The RemoteSigned execution policy is recommended (2-2) |
| A web browser | Using the Dify web UI |

### Other requirements

- **Network access:** the first run accesses the following destinations. In a corporate proxy environment, check connectivity beforehand.
  - GitHub: getting Dify, and uv fetching Python
  - PyPI: getting wslc-compose
  - Container registries: Docker Hub, docker.elastic.co
  - Elasticsearch plugin downloads: artifacts.elastic.co (Japanese analysis plugins, downloaded every time the Elasticsearch container is created)
- **Machine:** at least 20 GB of free disk space (images and data). 8 GiB of memory or more is recommended (Dify's official minimum is 2 CPU cores and 4 GiB of memory; Elasticsearch additionally gets up to 2 GiB).
- **Ports:** 80 / 443 / 5003 / 9200 (Elasticsearch) must be free. 80 / 443 / 5003 can be changed (Appendix A).
- **Corporate address ranges:** Dify's container networks use `10.250.0.0/24` to `10.250.5.0/24` (fixed by the override). If your organization uses these ranges, change them beforehand (Appendix G). In particular, if you use a VPN client such as Cisco Secure Client and your organization uses `172.16.0.0/12`, read Appendix G.
- **Corporate proxy (Cisco SSE environments, etc.):** if intranet endpoints (such as Azure OpenAI / Microsoft Foundry private endpoints) or the Internet can be reached only through a corporate proxy, ask your network administrator for the proxy's host name, port, and authentication method beforehand (Appendix G-6).
- **Privileges:** do all the work in a **non-elevated PowerShell**. An elevated PowerShell is needed only in two places, updating WSL (chapter 1) and troubleshooting (Appendix E), and this guide says so each time.

### How to start PowerShell (non-elevated and elevated)

This guide distinguishes two ways of starting PowerShell. **Unless stated otherwise, use a non-elevated PowerShell.**

| Term | Meaning | How to open it |
| --- | --- | --- |
| **Non-elevated** | PowerShell running with normal user rights | Search for "PowerShell" (or "Terminal") in the Start menu and **just click it** |
| **Elevated** | PowerShell running with administrator rights | Search for "PowerShell" (or "Terminal") in the Start menu, **right-click → "Run as administrator"**, and answer "Yes" to "Do you want to allow this app to make changes to your device?" |

How to tell them apart:

- **Window title:** an elevated window's title starts with "Administrator:". A non-elevated window's title does not.
- **With a command:** the following command shows `False` in a non-elevated PowerShell and `True` in an elevated one.

  ```powershell
  ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
  ```

> **Why the distinction matters:** wslc sessions are separate for each combination of "Windows user × elevated or not". Containers started in an elevated PowerShell are not visible from a non-elevated one (and vice versa). Operating Dify from an elevated PowerShell leads to confusion such as "the containers disappeared" or "the port is in use". Operate Dify from a non-elevated PowerShell from start to finish, and close an elevated PowerShell as soon as the task that needs it is done.

> Either PowerShell 5.1 ("Windows PowerShell") or PowerShell 7 ("PowerShell 7") works. The same applies when opened in Windows Terminal ("Terminal").

### Folder layout (when finished)

This project (the folder containing `operations` and other folders) can be placed anywhere. This guide calls it the **project folder** and registers it in the environment variable `DIFY_WSLC_HOME` in 1-2. Later commands are written as `"$env:DIFY_WSLC_HOME\..."`, so you can copy and paste them as they are.

```text
<project folder>\                     ← $env:DIFY_WSLC_HOME (e.g. D:\work\dify-on-wslc)
├─ dify\                              ← Dify 1.21.0 (git clone; do not modify)
│  └─ docker\                         ← folder where you run wslc compose
│     ├─ docker-compose.yaml          ← Dify itself (do not modify)
│     ├─ .env                         ← created in chapter 4 (ignored by Dify's .gitignore)
│     └─ docker-compose.override.yaml ← copied in chapter 4 (ignored by Dify's .gitignore)
├─ operations\
│  ├─ Dify-wslc-compose-setup-guide.md (this guide)
│  └─ dify-wslc\
│     ├─ docker-compose.override.yaml ← master copy of the override (Appendix D)
│     └─ setup.cmd / dify.cmd, etc.   ← helper scripts (Appendix F)
└─ research\
```

## 1. Check the prerequisites and register the project folder

### 1-1. Check the prerequisites

Open a **non-elevated** PowerShell and run:

```powershell
wsl --version     # "WSL version: 3.0.5.0" or later
git --version
Get-NetTCPConnection -State Listen -LocalPort 80,443,5003,9200 -ErrorAction SilentlyContinue   # no output means the ports are free
```

- If WSL is older than 3.0.5, open an **elevated** PowerShell, run `wsl --update`, and close that PowerShell when it finishes (on corporate PCs, follow your IT department's procedure). Continue the rest of the work in a non-elevated PowerShell.
- If a port is in use, see Appendix A.

### 1-2. Register the project folder as an environment variable (first time only)

Register the location of the project folder in the environment variable `DIFY_WSLC_HOME`. All later steps use this variable.

1. In a **non-elevated** PowerShell, move to the project folder (the folder containing `operations`). This is the only command you edit for your environment.

   ```powershell
   cd D:\work\dify-on-wslc     # ← change to your project folder
   ```

   > You can also open the project folder in File Explorer, right-click an empty area, and choose "Open in Terminal" (this opens a non-elevated terminal in that folder).

2. Register the current folder in the environment variable. From here on, you can copy and paste.

   ```powershell
   $env:DIFY_WSLC_HOME = (Get-Location).Path
   [Environment]::SetEnvironmentVariable('DIFY_WSLC_HOME', $env:DIFY_WSLC_HOME, 'User')
   ```

   - The first line makes it available in the current PowerShell.
   - The second line saves it as a user environment variable so that PowerShell windows opened later also have it (no administrator rights needed).

3. Check that it was registered correctly.

   ```powershell
   $env:DIFY_WSLC_HOME                                                                 # shows the project folder path
   Test-Path "$env:DIFY_WSLC_HOME\operations\dify-wslc\docker-compose.override.yaml"   # should show True
   ```

   If it shows `False`, you moved to the wrong folder. Start again from step 1.

Notes:

- After reopening PowerShell, check that `$env:DIFY_WSLC_HOME` shows the path. If it shows nothing, close all Windows Terminal windows and open it again (a terminal that stays open may not pick up new environment variables).
- The path may contain spaces or non-ASCII characters. The commands in this guide quote paths with `"..."`, so they work as they are.
- If you move the project folder, redo 1-2. To remove the registration, run `[Environment]::SetEnvironmentVariable('DIFY_WSLC_HOME', $null, 'User')`.

## 2. Install the tools (first time only)

Do all of chapter 2 in a **non-elevated** PowerShell. On corporate PCs where opening an elevated PowerShell requires the ID and password of a separate administrator account, anything installed or configured in the elevated PowerShell is saved for that account and is not available in your normal, non-elevated PowerShell.

### 2-1. uv and wslc-compose

```powershell
winget install --id astral-sh.uv -e
```

**Close PowerShell and reopen it non-elevated** (so that uv is on PATH).

```powershell
uv tool install "wslc-compose==0.7.2"
uv tool update-shell
```

- The first time, uv downloads Python (about 60 MB) automatically.
- Two commands, `wslc-compose` and `wslc`, are installed in `%USERPROFILE%\.local\bin`. This `wslc` is a wrapper: it passes `wslc compose ...` to wslc-compose and passes every other subcommand unchanged to the real `C:\Program Files\WSL\wslc.exe`.
- On PCs where winget is not available, use uv's official installer (`irm https://astral.sh/uv/install.ps1 | iex`).
- **If uv is already installed:** `winget install` is not needed (`uv --version` should be 0.11 or later).
- **If you see `error: Executables already exist: wslc-compose.exe, wslc.exe`:** wslc-compose is already installed by pipx or another tool. If `wslc-compose --version` shows `wslc-compose 0.7.2`, you can use it as it is (the rest of 2-1 is not needed). If it is a different version, uninstall it with the original tool (for pipx, `pipx uninstall wslc-compose`) or overwrite it with `uv tool install --force "wslc-compose==0.7.2"`. Overwriting leaves the original tool's records (pipx, etc.) out of sync with the actual files, so uninstalling is recommended.

### 2-2. Set the PowerShell execution policy to RemoteSigned

The PowerShell profile used in 2-3 is also a script, so it is not loaded while the execution policy is the default `Restricted`. To work with scripts in future development as well, set RemoteSigned **for the current user only**.

**What RemoteSigned means:** scripts created on your PC and scripts obtained with git run as they are. Scripts downloaded from the Internet do not run unless they are digitally signed.

1. Check the current settings.

   ```powershell
   Get-ExecutionPolicy -List
   ```

   - If `MachinePolicy` or `UserPolicy` shows a value other than `Undefined`, the policy is managed by Group Policy (your IT department). You cannot change it yourself, so use the "without the profile" method in 2-3. If you need RemoteSigned, consult your IT department.
   - If `CurrentUser` is already `RemoteSigned`, this step is not needed.

2. Set RemoteSigned for the current user. **Run it in the non-elevated PowerShell** (`-Scope CurrentUser` needs no administrator rights).

   ```powershell
   Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned
   ```

   If asked to confirm, type `Y`.

3. Check the setting.

   ```powershell
   Get-ExecutionPolicy     # should show RemoteSigned
   ```

Notes:

- **Windows PowerShell 5.1 and PowerShell 7 have separate settings.** If you use both, run step 2 in each shell (5.1 stores it in the registry; 7 stores it in `Documents\PowerShell\powershell.config.json`).
- **`.ps1` files downloaded from the Internet will not run.** This applies to email attachments and files extracted from a zip downloaded in a browser (files obtained with git are not affected). After checking their contents, unblock them with `Unblock-File` (for example, `Get-ChildItem .\operations\dify-wslc\*.ps1 | Unblock-File`).
- Do not set `Unrestricted` or `Bypass` permanently (unsigned downloaded scripts would also run).
- To revert, run `Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy Undefined`.

### 2-3. Make `wslc compose` available

On Windows, the real `C:\Program Files\WSL\wslc.exe` on the system PATH is found before the wslc-compose wrapper on the user PATH (`%USERPROFILE%\.local\bin\wslc.exe`). As it is, `wslc compose` fails with "unrecognized command: 'compose'", so put the wrapper first in your PowerShell profile.

```powershell
if (-not (Test-Path $PROFILE)) { New-Item -ItemType File -Force $PROFILE | Out-Null }
Add-Content $PROFILE '$env:PATH = "$env:USERPROFILE\.local\bin;$env:PATH"'
```

**Close PowerShell, reopen it non-elevated**, and check:

```powershell
wslc compose version
# wslc 3.0.5.0
# wslc-compose 0.7.2
$env:DIFY_WSLC_HOME
# shows the project folder path registered in 1-2. If it shows nothing, see the notes in 1-2
```

- The wrapper passes subcommands other than `compose` (`wslc list`, `wslc images`, and so on) unchanged to the real `wslc.exe`, so other uses are not affected.
- **Without the profile:** if you cannot change the execution policy, run `$env:PATH = "$env:USERPROFILE\.local\bin;$env:PATH"` every time you open PowerShell. Or write `wslc-compose` instead of `wslc compose` (for example, `wslc-compose up -d`), which always works the same way.

## 3. Get Dify (first time only)

Run in a **non-elevated** PowerShell (chapter 3 and later also use a non-elevated PowerShell unless stated otherwise).

```powershell
cd "$env:DIFY_WSLC_HOME"
git clone -c core.autocrlf=false --depth 1 --branch 1.21.0 https://github.com/langgenius/dify.git dify
git -C dify describe --tags     # 1.21.0
```

- `core.autocrlf=false` keeps LF line endings in shell scripts and configuration files (they are read by Linux inside the containers).
- About 190 MB.

## 4. Place the configuration files (first time only)

Do not modify Dify's files; add the following two files to `dify\docker\`. Both are ignored by Dify's `.gitignore`, so Dify updates do not affect them.

### 4-1. Copy the override file

```powershell
cd "$env:DIFY_WSLC_HOME\dify\docker"
Copy-Item ..\..\operations\dify-wslc\docker-compose.override.yaml .\docker-compose.override.yaml
```

`docker-compose.override.yaml` is a configuration file that is loaded on top of Dify's standard `docker-compose.yaml` and contains only the differences (the same mechanism as in Docker Compose). Its main changes are below; see Appendix D for details.

- Moves data such as the database to named volumes and reduces Windows folder mounts from 26 to 5.
- Reliably passes the vector store chosen in `.env` (`VECTOR_STORE`) to api and worker.
- Adjusts Elasticsearch so that it runs under wslc.
- Assigns fixed address ranges that are unlikely to overlap with corporate networks (`10.250.0.0/24` and up) to Dify's networks (Appendix G).
- Lets you pass the SSRF proxy allow-list, used to call internal APIs and so on, from `.env` (Appendix G).
- Routes plugin_daemon's (the plugin runtime's) outbound traffic through ssrf_proxy (by default Dify lets it connect directly; Appendix G-5).
- When a corporate proxy is set in `.env`, chains it above ssrf_proxy (to reach intranet Azure OpenAI / Microsoft Foundry and similar endpoints in Cisco SSE environments; Appendix G-6).

> **If your organization uses `10.250.x.x`:** before starting, change the subnets in the `networks:` section at the end of `dify\docker\docker-compose.override.yaml` to free ranges (Appendix G-2).

### 4-2. Create .env

Based on `.env.example`, set the following seven items. The file is written without a BOM and with LF line endings.

- The token for the Agent local sandbox (32 random bytes in hexadecimal)
- The set of services to start (replacing the Weaviate vector store with Elasticsearch, which supports Japanese)
- The vector store type
- The project name
- The maximum size of an uploaded file (raised from Dify's default of 15 MB to 500 MB)
- The number of files that can be uploaded at once (raised from Dify's default of 5 to 20)
- The time zone of log timestamps (changed from Dify's default of UTC to Japan time)

```powershell
cd "$env:DIFY_WSLC_HOME\dify\docker"
$bytes = New-Object byte[] 32
[Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
$token = -join ($bytes | ForEach-Object { $_.ToString('x2') })
$lines = (Get-Content .\.env.example) `
    -replace '^DIFY_AGENT_LOCAL_SANDBOX_AUTH_TOKEN=.*$', "DIFY_AGENT_LOCAL_SANDBOX_AUTH_TOKEN=$token" `
    -replace '^COMPOSE_PROFILES=.*$', 'COMPOSE_PROFILES=elasticsearch-ja,postgresql,collaboration'
$lines += '', '# Vector store: Elasticsearch with the Japanese analyzer (kuromoji)', 'VECTOR_STORE=elasticsearch-ja'
$lines += '', '# Compose project name (otherwise the folder name "docker" is used)', 'COMPOSE_PROJECT_NAME=dify'
$lines += '', '# Upload size limit for documents in MB (Dify default: 15) and the matching nginx request limit', 'UPLOAD_FILE_SIZE_LIMIT=500', 'NGINX_CLIENT_MAX_BODY_SIZE=550M'
$lines += '', '# Number of files that can be uploaded at once (Dify default: 5)', 'UPLOAD_FILE_BATCH_LIMIT=20'
$lines += '', '# Time zone of api/worker log timestamps (Dify default: UTC)', 'LOG_TZ=Asia/Tokyo'
[IO.File]::WriteAllText("$PWD\.env", (($lines -join "`n") + "`n"))
Select-String -Path .\.env -Pattern '^(COMPOSE_PROFILES|DIFY_AGENT_LOCAL_SANDBOX_AUTH_TOKEN|VECTOR_STORE|COMPOSE_PROJECT_NAME|UPLOAD_FILE_SIZE_LIMIT|NGINX_CLIENT_MAX_BODY_SIZE|UPLOAD_FILE_BATCH_LIMIT|LOG_TZ)='
```

You should see these eight lines: `COMPOSE_PROFILES=elasticsearch-ja,postgresql,collaboration`, a 64-character token, `VECTOR_STORE=elasticsearch-ja`, `COMPOSE_PROJECT_NAME=dify`, `UPLOAD_FILE_SIZE_LIMIT=500`, `NGINX_CLIENT_MAX_BODY_SIZE=550M`, `UPLOAD_FILE_BATCH_LIMIT=20`, and `LOG_TZ=Asia/Tokyo`.

- `COMPOSE_PROFILES`: optional services to start: `elasticsearch-ja` (Elasticsearch with the Japanese morphological analyzer kuromoji), `postgresql`, and `collaboration` (co-editing). Dify's default `weaviate` is not used.
- `VECTOR_STORE`: the vector store Dify uses to store and search knowledge. With `elasticsearch-ja`, Dify creates indexes with a Japanese analyzer (kuromoji splits text into words, normalizes inflected forms, and removes particles and similar words). Both full-text search and hybrid search are available.
- `COMPOSE_PROJECT_NAME`: the project name. Container names become like `dify-api-1` and volume names like `dify_dify_db_postgres`. Without it, the folder name `docker` is used, which easily collides with other projects.
- `UPLOAD_FILE_SIZE_LIMIT`: the maximum size, in MB, of one document file uploaded to a knowledge base or a chat. Dify's default is 15, which rejects larger PDFs and similar files.
- `NGINX_CLIENT_MAX_BODY_SIZE`: the maximum request size accepted by nginx at the entrance (Dify's default is 100M). Keep it a little larger than `UPLOAD_FILE_SIZE_LIMIT` (for the multipart overhead). With wslc-compose 0.7.2 this value has no effect when written only in `.env`, so the override passes it to nginx (Appendix A-4).
- `UPLOAD_FILE_BATCH_LIMIT`: the number of files that can be uploaded to a knowledge base at once. Dify's default is 5, which is too few when importing a set of training materials.
- `LOG_TZ`: the time zone of the timestamps in the api and worker logs. Dify's default is UTC. Japan time makes it easier to match log lines with the time of an operation.

> Always change `COMPOSE_PROFILES` and `VECTOR_STORE` together. If you change only `VECTOR_STORE`, Dify tries to connect to an Elasticsearch that does not exist and fails.

### 4-3. Check the configuration (no containers are started)

```powershell
cd "$env:DIFY_WSLC_HOME\dify\docker"
wslc compose config > $null
wslc compose --dry-run up -d 2>&1 | Select-String ' -v ' | ForEach-Object { [regex]::Matches($_, ' -v (\S+)') } | ForEach-Object { $_.Groups[1].Value } | Where-Object { $_ -match '^[A-Za-z]:\\' } | Measure-Object | Select-Object Count
```

- `wslc compose config`: loads the Compose files and shows the result after variable expansion (here the output is discarded and we only check for errors). Warnings about `knowledge_fs` / `iris` / `opengauss` only are fine; those services are not started in this configuration.
- `wslc compose --dry-run up -d`: shows the wslc commands that would run, without starting anything. The second line counts the Windows folder mounts in that output. **`Count` should be 5** (27 if you forgot to copy the override). The five are nginx, ssrf_proxy ×2, the sandbox configuration, and the Elasticsearch entrypoint script.
- Also check that the vector store is passed to api: the line shown by `wslc compose --dry-run up -d 2>&1 | Select-String -Pattern '--name dify-api-1 '` should contain `-e VECTOR_STORE=elasticsearch-ja`.

> `--dry-run` is useful for learning. Reading the output of `wslc compose --dry-run up -d` shows which commands (`wslc network create`, `wslc run`, `wslc create`, and so on) each service in the Compose file is translated into.

## 5. Start

Run in a **non-elevated** PowerShell. **Do not start Dify from an elevated PowerShell** (the containers would not be visible from a non-elevated one).

```powershell
cd "$env:DIFY_WSLC_HOME\dify\docker"
wslc compose up -d --wait-timeout 600
```

- `-d`: start in the background (without it, logs keep streaming after startup; leaving with `Ctrl+C` does not stop the containers).
- `--wait-timeout 600`: the maximum time (seconds) to wait for dependencies to become ready.
- The first time, downloading the images (several GB in total) takes a while. If you prefer to download them first while watching the progress, run `wslc compose pull` beforehand.
- Services start in dependency order. `api` and others are created after `db_postgres` is ready, and the first database migration takes a few minutes.
- When the Elasticsearch container is created (the first time, or when it is recreated after a configuration change or update), it downloads and installs the Japanese analysis plugins (analysis-icu / analysis-kuromoji) from the Internet before starting (1–2 minutes). `stop` / `start` does not download them again. Watch it with `wslc compose logs -f elasticsearch`.
- If a service fails, the other services still start. At the end, the failed services are listed and the command exits with code 1.
- Every run prints the warnings `wslc-compose: warning: knowledge_fs ...`, `iris ...`, and `opengauss ...`. They concern services that are not started in this configuration and can be ignored.

## 6. Check that it works

```powershell
wslc compose ps
```

The following 15 containers should be running. `init_permissions` exits after initialization, so it is normal for it to have stopped with exit code 0.

`api`, `api_websocket`, `worker`, `worker_beat`, `web`, `nginx`, `db_postgres`, `redis`, `elasticsearch`, `sandbox`, `ssrf_proxy`, `plugin_daemon`, `agent_backend`, `agent_ssrf_proxy`, `local_sandbox`

(Because of Dify's configuration, the Elasticsearch container is named `elasticsearch`, not `dify-elasticsearch-1`.)

Also check that the network has the fixed address range:

```powershell
wslc network inspect dify_default | Select-String '"Subnet"'
# "Subnet": "10.250.0.0/24"
```

When `api` shows `(healthy)`, open Dify in a browser.

> **Right after startup, the web UI and the API may not respond for a while (observed on the test PC).**
> - Right after `up -d` finishes, web may not be ready yet and `http://localhost/` may time out. Wait 1–2 minutes and open it again.
> - Right after containers are recreated (for example, `down` → `up -d`), api checks the database migrations before accepting requests, so it may return `502 Bad Gateway` for a few minutes. Wait until `dify-api-1` shows `(healthy)` in `wslc compose ps`.

```powershell
Start-Process http://localhost/
```

The first time, create Dify's admin account at `/install` (this is the account for logging in to Dify; it has nothing to do with an elevated PowerShell).

> Ports are published on the Windows loopback. `curl localhost` from inside a WSL distribution does not reach them, so always check from the Windows side.

During the first verification, record the following:

- [ ] The exit code of `wslc compose up -d` and whether any service failed
- [ ] You can create the admin account at `/install` and log in
- [ ] You can install a plugin (for example, a model provider)
- [ ] A simple workflow that calls a model API works
- [ ] A code node (`sandbox`) works
- [ ] After installing a plugin, `wslc compose logs ssrf_proxy` records traffic to `marketplace.dify.ai` or `pypi.org` (plugin_daemon's traffic goes through ssrf_proxy; Appendix G-5)
- [ ] Dify recovers automatically after a Windows restart (if not, run `wslc compose up -d`)

### 6-2. Japanese morphological analysis (kuromoji) and hybrid search

**(1) Check that kuromoji is installed** (non-elevated, run in `dify\docker`)

```powershell
wslc compose exec -T elasticsearch bin/elasticsearch-plugin list
# analysis-icu
# analysis-kuromoji
```

Elasticsearch is published on `localhost:9200` on Windows, so you can try morphological analysis from PowerShell (user `elastic` and password `elastic` are Dify's defaults). The sample text below is the Japanese sentence "I attended an event held in Tokyo", written as JSON `\u` escapes.

```powershell
$auth = @{ Authorization = 'Basic ' + [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes('elastic:elastic')) }
$body = [Text.Encoding]::UTF8.GetBytes('{"analyzer":"kuromoji","text":"\u6771\u4eac\u90fd\u3067\u958b\u50ac\u3055\u308c\u305f\u30a4\u30d9\u30f3\u30c8\u306b\u53c2\u52a0\u3057\u307e\u3057\u305f"}')
(Invoke-RestMethod -Method Post -Uri http://localhost:9200/_analyze -Headers $auth -ContentType 'application/json; charset=utf-8' -Body $body).tokens.token
# five Japanese words are returned: Tokyo / metropolis / held / event / attend (particles are removed)
```

**(2) Use hybrid search in Dify** (in the browser)

Hybrid search combines vector search, which finds results by similarity of meaning, with full-text search by keywords (this is where kuromoji is used). It is configured per knowledge base in the Dify UI.

1. First, enable an **embedding model** in Dify under "Settings" → "Model Provider". A rerank model is optional.
2. Create a knowledge base under "Knowledge", import files, and on the "Chunk Settings" screen choose the following (UI labels are based on Dify 1.20.0's English UI).
   - **Index Method: "High Quality"** (choosing "Economical" creates a keyword index that does not use Elasticsearch, and hybrid search cannot be selected)
   - **Retrieval Setting: "Hybrid Search"**. Choose how vector and full-text results are combined: "Weighted Score" (set the weight of each) or "Rerank Model".
3. For an existing knowledge base, change it under the knowledge base's settings → "Retrieval Setting". You can check results with Japanese queries in "Retrieval Test".

**(3) Check that kuromoji is actually used (optional)**

When you create a knowledge base with "High Quality", an index is created in Elasticsearch. Its settings should include `ja_analyzer` (Dify's Japanese analyzer, which uses kuromoji).

```powershell
Invoke-RestMethod -Uri 'http://localhost:9200/_cat/indices?v' -Headers $auth
(Invoke-RestMethod -Uri 'http://localhost:9200/_all/_settings' -Headers $auth | ConvertTo-Json -Depth 20) -match 'kuromoji_tokenizer'   # True is good
```

> **If you already created knowledge bases with Weaviate:** switching the vector store does not migrate existing knowledge bases automatically. Recreate them, or migrate them with Dify's `vdb-migrate` command (`wslc compose exec api flask vdb-migrate`).

## 7. Daily operations

Run these in a **non-elevated** PowerShell after moving to the folder with the Compose file (`dify\docker`).

| Operation | Command | Data |
| --- | --- | --- |
| Start / apply configuration | `wslc compose up -d` | — |
| Status | `wslc compose ps` | — |
| Logs | `wslc compose logs -f api` (`-n 200` for the last lines only; leave with `Ctrl+C`) | — |
| Run a command in a container | `wslc compose exec api bash` | — |
| Stop / start | `wslc compose stop` / `wslc compose start` | Kept |
| Restart | `wslc compose restart api` | Kept |
| Remove (containers and networks) | `wslc compose down` | Kept |
| **Remove everything** | `wslc compose down -v` | **Deleted without confirmation, including the database, uploaded files, and plugins** |
| Show the commands that would run | `wslc compose --dry-run up -d` | — |

What `wslc compose` creates can also be inspected with the real wslc commands (`wslc compose` combines these):

```powershell
wslc list -a          # containers (including other projects)
wslc network list     # networks (dify_default, ...)
wslc volume list      # named volumes (dify_dify_db_postgres, ...)
wslc images           # images
```

- Data is in named volumes on the wslc session's virtual disk. It is not stored under `dify\docker\volumes\`.
- `up -d` recreates only the services whose configuration changed (unchanged containers are left as they are).

---

The appendices also use a **non-elevated** PowerShell **unless stated otherwise**. Only part of Appendix E needs an elevated PowerShell (noted in the table).

## Appendix A. Changing settings (ports, etc.)

### A-1. A limitation of wslc-compose 0.7.2

Dify keeps default values in `dify\docker\envs\**\*.defaults` in the form `KEY=${KEY-default}`. Docker Compose expands this `${KEY}` with the value from the root `.env`. wslc-compose 0.7.2, however, does not read the root `.env` and expands it **only from PowerShell environment variables**. As a result, keys that appear in `.defaults` are overwritten by the default value even if you set them in `.env`.

![Why .env is ignored: Docker Compose expands ${VECTOR_STORE} in .defaults with the .env value, but wslc-compose 0.7.2 does not, so the default is used. This guide works around it with the override's environment or with PowerShell environment variables](images/env-precedence.svg)

You can check whether a key appears in `.defaults` with this command (run in `dify\docker`):

```powershell
Get-ChildItem .\envs -Recurse -Filter *.defaults | Select-String '^CONSOLE_API_URL='
```

- **If nothing is shown (for example, `SECRET_KEY`):** setting it in `.env` works.
- **If a line is shown (for example, `CONSOLE_API_URL`):** set it as an environment variable in the PowerShell where you run `wslc compose`.

### A-2. Changing the port

Example: changing port 80 to 8080. In addition to the published port, adjust the three URLs that assume port 80 (`NEXT_PUBLIC_SOCKET_URL` for WebSocket, `TRIGGER_URL`, and `ENDPOINT_URL_TEMPLATE`).

```powershell
$env:EXPOSE_NGINX_PORT      = '8080'
$env:NEXT_PUBLIC_SOCKET_URL = 'ws://localhost:8080'
$env:TRIGGER_URL            = 'http://localhost:8080'
$env:ENDPOINT_URL_TEMPLATE  = 'http://localhost:8080/e/{hook_id'   # no trailing } (see below)
wslc compose up -d --force-recreate
```

- **Why there is no trailing `}` in `ENDPOINT_URL_TEMPLATE`:** in `${ENDPOINT_URL_TEMPLATE-http://localhost/e/{hook_id}}` in `.defaults`, wslc-compose 0.7.2 mistakes the `}` of `{hook_id}` for the end of `${...}`, and the remaining `}` is appended to the value.
- Change port 443 with `EXPOSE_NGINX_SSL_PORT` and port 5003 with `EXPOSE_PLUGIN_DEBUGGING_PORT`.
- Open `http://localhost:8080/` in the browser.

### A-3. Notes on setting values with environment variables

- **Environment variables apply only to that PowerShell.** They are lost when you reopen PowerShell. Because you must set them every time before running `wslc compose`, put them in a `.ps1` file and load it with something like `. .\my-dify-env.ps1` (`settings.psd1` and `dify.cmd` in Appendix F do this automatically).
- **Changes are not applied automatically.** wslc-compose decides whether to recreate a container from the contents of the env files themselves, not from the values after expansion with environment variables. After changing a value, recreate with `wslc compose up -d --force-recreate`.
- **If you forget to set them, values may revert to the defaults.** Running `up -d` without the environment variables does not by itself recreate containers, but when a recreation happens for another reason (such as an image update), the defaults come back. Published ports such as `EXPOSE_NGINX_PORT` are used in the Compose file itself, so if you forget them, nginx is immediately recreated on port 80.

### A-4. Change the upload size limit

The upload size limit is set in two places. Whichever is smaller wins.

| Where | Setting | Dify default | This guide | Works when written in `.env`? |
| --- | --- | --- | --- | --- |
| Dify (api) | `UPLOAD_FILE_SIZE_LIMIT` (MB) | 15 | 500 | Yes (no value in `.defaults`, and api receives `.env` as an env file) |
| nginx | `NGINX_CLIENT_MAX_BODY_SIZE` | 100M | 550M | Not with wslc-compose 0.7.2 alone. The override passes it to nginx |

- **To change the values:** edit the two lines in `.env` and run `wslc compose up -d --force-recreate`. Keep the nginx value a little larger than `UPLOAD_FILE_SIZE_LIMIT`.
- **To add them to an existing environment (a `.env` created with an earlier version of this guide):** append the four lines `UPLOAD_FILE_SIZE_LIMIT=500`, `NGINX_CLIENT_MAX_BODY_SIZE=550M`, `UPLOAD_FILE_BATCH_LIMIT=20`, and `LOG_TZ=Asia/Tokyo` to the end of `.env` (the settings added to 4-2 later). Also copy the latest override again (4-1). Then run `wslc compose up -d --force-recreate` (the helper script `setup.cmd` appends missing lines automatically).
- **To check:** the two commands below should print `500` and `client_max_body_size 550M;`.

  ```powershell
  cd "$env:DIFY_WSLC_HOME\dify\docker"
  wslc compose exec -T api printenv UPLOAD_FILE_SIZE_LIMIT
  wslc compose exec -T nginx grep client_max_body_size /etc/nginx/nginx.conf
  ```

- **Number of files per upload:** `UPLOAD_FILE_BATCH_LIMIT` (Dify default 5, 20 in this guide). It works when written in `.env`.
- **Images, video, and audio have their own limits:** `UPLOAD_IMAGE_FILE_SIZE_LIMIT` (default 10), `UPLOAD_VIDEO_FILE_SIZE_LIMIT` (default 100), and `UPLOAD_AUDIO_FILE_SIZE_LIMIT` (default 50). All of them work when written in `.env` (in MB).
- **Large files take time and memory to ingest:** even if a file uploads, ingesting it into a knowledge base (text extraction, chunking, and embedding) takes time. Elasticsearch is limited to 2 GiB of memory (the Dify default), so splitting documents of several hundred MB before ingesting them is more reliable.

## Appendix B. Backup

Example of dumping the database. Write the dump to a file inside the container and copy it to Windows with `wslc cp`. Because the data does not pass through a PowerShell pipeline, no character-encoding or line-ending conversion happens.

```powershell
cd "$env:DIFY_WSLC_HOME\dify\docker"
wslc compose exec -T db_postgres pg_dump -U postgres -Fc -f /tmp/dify.dump dify
wslc cp dify-db_postgres-1:/tmp/dify.dump .\dify.dump
```

The user name `postgres` and the database name `dify` are the defaults.

## Appendix C. Updating Dify

`.env` and `docker-compose.override.yaml` are ignored by Dify's `.gitignore`, so switching tags does not overwrite them.

```powershell
cd "$env:DIFY_WSLC_HOME\dify"
git fetch --depth 1 origin tag <new-tag>
git checkout <new-tag>
cd docker
```

Before starting, check the following:

1. **Differences in `.env.example`:** if new required items were added, add them to `.env`.
2. **Rerun "4-3. Check the configuration":** check that there are still 5 mounts and that `VECTOR_STORE` is passed to api. If the mount count increased, the new version added bind mounts; add replacements with named volumes to the override.
3. **Changes to the services the override rewrites:** check whether the `volumes` / `entrypoint` of `nginx`, `ssrf_proxy`, and `agent_ssrf_proxy`, and the file names under `nginx\` and `ssrf_proxy\`, changed. If they did, update the files copied by `cp` in the override.
4. If everything is fine, run `wslc compose pull` → `wslc compose up -d`. Only services whose configuration changed are recreated.

> **Notes when updating from Dify 1.20.0 to 1.21.0:**
> - Copy the latest `operations\dify-wslc\docker-compose.override.yaml` into `dify\docker\` again (it includes settings for `worker_external_agents`, added under the `external-agents` profile in 1.21.0).
> - If your existing environment runs RAG pipelines, follow Dify's `docker/README.md` guidance: pause new pipeline runs and let the `pipeline` and `priority_pipeline` queues drain before replacing workers.
> - Starting in 1.21.0, Agent control-plane authentication (`DIFY_AGENT_API_TOKEN`) fails closed (returning HTTP 503 if unset or blank). In the default setup, `envs/core-services/dify-agent.defaults` and `api.defaults` share the same default development token, so startup still works unless you explicitly blank it. If you set a custom token, note that it is defined in `.defaults` and must be passed via PowerShell environment variables (or `settings.psd1`; see Appendix A-1).

## Appendix D. Design notes

For the overall layout, see the figure in "The environment you will build" at the beginning. This appendix explains what the override changes to achieve that layout, and why.

- **Dify's files are not modified.** Only `.env` and `docker-compose.override.yaml` are added directly under `dify\docker\` (both are ignored by Dify's `.gitignore`). The master copy of the override and the helper scripts live in `operations\dify-wslc\`.
- **`docker-compose.override.yaml`** reduces Dify's 26 Windows folder bind mounts to 5 (including the Elasticsearch entrypoint script).
  - Data for the database, Redis, file storage, and plugins is moved to named volumes (stored on the wslc session's virtual disk). Elasticsearch data is already a named volume (`dify_es01_data`) in Dify's standard configuration. Keeping the database off the Windows file system (accessed through virtiofs) makes it less susceptible to scanning by antivirus products on corporate PCs (the effect has not been measured).
  - nginx and the two Squid proxies mount their configuration folder once, read-only, and copy the files into place at startup.
  - This also guards against the "about 15 mounts per session" limit. The limit did not occur on wslc 3.0.5.0 ([mount-limit investigation](../research/wslc-mount-limit-investigation.md)), but the mechanism still exists in the WSL source code.
- **How wslc-compose works:** it reads the Compose files and runs commands such as `wslc network create` / `wslc volume create` / `wslc run` in dependency order. It has no daemon and no state file; state is kept in container labels (`com.wslc-compose.*`). You can always see the commands that would run with `wslc compose --dry-run ...`.
- **Passing the vector store:** wslc-compose 0.7.2 expands `VECTOR_STORE=${VECTOR_STORE-weaviate}` in `envs\core-services\api-worker.defaults` without reading the root `.env`, so without a workaround, api and worker fall back to `weaviate`. The override adds `environment: VECTOR_STORE: ${VECTOR_STORE:-weaviate}` to api / api_websocket / worker / worker_beat (and the profile-gated `worker_external_agents` / `worker_knowledge_fs_upgrade`). `environment` belongs to the Compose file itself, so it is expanded from `.env`, and in wslc it takes precedence over env files (`-e` overrides `--env-file`; confirmed on a real machine).
- **Elasticsearch adjustment:** the wslc VM has `vm.max_map_count` of 65530, lower than the 262144 Elasticsearch recommends, and wslc cannot change it. The override therefore sets `node.store.allow_mmap=false`, a storage mode that does not depend on this value (the alternative documented by Elasticsearch). The memory limit (2 GiB), single-node configuration, and authentication (user `elastic`, password `elastic`) remain Dify's defaults.
- **Japanese analysis plugins:** when `VECTOR_STORE=elasticsearch-ja`, Dify's Elasticsearch entrypoint script installs `analysis-icu` and `analysis-kuromoji` before starting Elasticsearch. The plugins live inside the container, so they are downloaded again every time the container is recreated (about 16 MB in total).
- The services started are those of the `.env.example` default (`weaviate,postgresql,collaboration`) with `weaviate` replaced by `elasticsearch-ja`. Kibana (the `elasticsearch` profile) is not started.
- **Upload size limit:** `.env` raises Dify's limit (`UPLOAD_FILE_SIZE_LIMIT=500`), and the override passes nginx's limit (`NGINX_CLIENT_MAX_BODY_SIZE`, default 550M). The nginx value comes from a `${...}` in `envs\infrastructure\nginx.defaults`, which wslc-compose 0.7.2 does not expand from `.env` (Appendix A-4).
- **Network address ranges and the SSRF proxy:** see Appendix G.

## Appendix E. Troubleshooting

| Symptom | Cause and fix |
| --- | --- |
| `wslc compose` fails with "unrecognized command: 'compose'" | The real `wslc.exe` is found first. Apply the profile setting in 2-3 in a non-elevated PowerShell and reopen it non-elevated. If the profile is not loaded, check the execution policy (2-2). The settings in 2-2 and 2-3 may not apply in an elevated PowerShell. Alternatively, write `wslc-compose` |
| `uv tool install` reports `Executables already exist: wslc-compose.exe, wslc.exe` | wslc-compose is already installed by pipx or another tool. If it is version 0.7.2, use it as it is (2-1) |
| Right after startup, `http://localhost/` times out or the API returns `502 Bad Gateway` | web or api is still starting. Wait until `dify-api-1` shows `(healthy)` in `wslc compose ps`, then open it again (chapter 6) |
| `wslc-compose` is not found | PowerShell was not reopened after 2-1, or `%USERPROFILE%\.local\bin` is not on PATH. Run `uv tool update-shell` in a non-elevated PowerShell and reopen it non-elevated |
| When starting PowerShell or running a `.ps1`, you see "running scripts is disabled" or "is not digitally signed" | The former means the execution policy is `Restricted`; set RemoteSigned in 2-2. The latter means the file has a downloaded-from-the-Internet mark; check its contents and unblock it with `Unblock-File` |
| `wslc-compose: no compose file found (...)` is shown | You ran it outside `dify\docker`. Run `cd "$env:DIFY_WSLC_HOME\dify\docker"` |
| Containers or images "disappeared" | You mixed up elevated and non-elevated PowerShell. A window whose title starts with "Administrator:" is elevated. Close it and work in a non-elevated PowerShell |
| `port is already allocated` | Another process, or a container in the other (elevated) session, is using the port. Run `wslc list -a` in a non-elevated PowerShell; if nothing is found, check `wslc list -a` in an elevated PowerShell and stop that container (`wslc stop <name>`). Or change the port (Appendix A) |
| `Skipping api` is shown and `api` does not start | A dependency failed. Check the cause with `wslc compose logs init_permissions db_postgres` |
| A setting in `.env` is not applied, or reverted to the default | Because of the limitation in Appendix A. Set it as an environment variable and run `wslc compose up -d --force-recreate` |
| `elasticsearch` keeps restarting and the log shows `Failed to install the Japanese language analyzer plugin` | The plugins cannot be downloaded from artifacts.elastic.co. Behind a corporate proxy, the plugin installer needs proxy settings (for example, add `CLI_JAVA_OPTS: "-Dhttps.proxyHost=proxy.example.co.jp -Dhttps.proxyPort=8080"` to `environment:` of `elasticsearch:` in the override and run `wslc compose up -d`; the Elasticsearch 8 plugin installer reads `CLI_JAVA_OPTS`; not verified) |
| Creating a knowledge base or importing files fails, and api or worker logs show Elasticsearch connection errors | Elasticsearch has not finished starting (it is installing plugins). Retry after `elasticsearch` is running in `wslc compose ps`. Also check that `COMPOSE_PROFILES` in `.env` includes `elasticsearch-ja` |
| Files over 15 MB (or 100 MB) cannot be uploaded: "file too large" is shown, or `413 Request Entity Too Large` is returned | If it stops at 15 MB, `.env` has no `UPLOAD_FILE_SIZE_LIMIT`. If you get `413` at around 100 MB, nginx still uses its default limit (the override is outdated). Fix `.env` and the override as in Appendix A-4, then run `wslc compose up -d --force-recreate` |
| "Hybrid Search" cannot be selected in the knowledge base's retrieval setting | The index method is "Economical". Use "High Quality" (an embedding model is required) |
| It stops with `network 'dify_default' conflicts with the requested settings: ipam.subnet` | A network created before the subnets were fixed still exists. Run `wslc compose down` (without `-v`) and then `wslc compose up -d` (Appendix G-3) |
| After connecting to the VPN (Cisco Secure Client, etc.), the Dify UI cannot be opened, or containers cannot reach internal servers | The corporate address ranges may overlap with Dify's networks. Check with the steps in Appendix G-1 |
| Calling an internal API from an HTTP Request node or similar is denied (403, etc.) | The SSRF proxy denies traffic to private addresses. Add the allowed destinations to `.env` (Appendix G-4) |
| Installing a plugin fails (errors while downloading or installing dependencies) | plugin_daemon's traffic goes through ssrf_proxy (Appendix G-5). Check that ssrf_proxy is running in `wslc compose ps`, and look for denials (`TCP_DENIED`) in `wslc compose logs ssrf_proxy`. If you use an internal PyPI mirror or similar, add it to the allow-list |
| A plugin (model provider) that uses an internal LLM cannot connect | Same as above: plugin_daemon's traffic is also subject to the SSRF rules. Add the destination to `SSRF_PROXY_ALLOW_PRIVATE_IPS` / `_DOMAINS`. HTTPS destinations on ports other than 443 do not pass (Appendix G-5). If the destination is reachable only through a corporate proxy, set up the upstream proxy (Appendix G-6) |
| In a Cisco SSE environment, intranet Azure OpenAI / Microsoft Foundry cannot be reached | An upstream corporate proxy is needed (Appendix G-6). If it is already set, check `wslc compose logs ssrf_proxy` for the `[override] upstream proxy` line, `Connection to corp_upstream failed` (cannot connect to the corporate proxy), and `TCP_DENIED` (the allow-list is missing an entry) |
| `Too many volumes have been mounted (limit: 15)` / `0x8007000e` | The session's mount budget is used up (not reproduced on 3.0.5.0). Run `wsl --shutdown` in a non-elevated PowerShell, then `wslc compose up -d`. **`wsl --shutdown` stops all WSL distributions and containers** |
| Every wslc command hangs | The session is deadlocked. Open an **elevated** PowerShell, run `Restart-Service WslService -Force` (this restarts all of WSL), and close that PowerShell. Go back to a non-elevated PowerShell to operate Dify |

## Appendix F. Helper scripts (setup.cmd / dify.cmd)

`operations\dify-wslc\` contains scripts that automate the manual work in chapter 4, `wslc compose` operations, and the environment variables of Appendix A. Use them for daily operations once you understand the mechanism, or for distribution in hands-on sessions with many participants.

### F-1. Files

| File | Role |
| --- | --- |
| `setup.cmd` / `setup.ps1` | Initial setup (automates chapter 4): checks the prerequisites, copies the override, creates `.env`, checks free ports, and runs the checks in 4-3. Safe to run repeatedly (an existing `.env` is kept; setting lines added to this guide later are appended if missing) |
| `dify.cmd` / `dify.ps1` | `wslc compose` operations: moves to `dify\docker`, turns the settings in `settings.psd1` into environment variables, and calls wslc-compose |
| `settings.psd1` | Settings such as ports (automates Appendix A). Defaults are used while everything is commented out |
| `common.ps1` | Shared functions |

The `.cmd` files run the `.ps1` files with `powershell.exe -NoProfile -ExecutionPolicy Bypass -File ...`, so they work even on PCs where the execution policy has not been changed. On PCs with RemoteSigned, you can also run `.\setup.ps1` / `.\dify.ps1` directly.

### F-2. Usage

Run in a **non-elevated** PowerShell (run the `.cmd` files from PowerShell, not by double-clicking).

```powershell
cd "$env:DIFY_WSLC_HOME\operations\dify-wslc"
.\setup.cmd           # first time (instead of chapter 4)
.\dify.cmd up         # start
.\dify.cmd open       # open in the browser
.\dify.cmd help       # usage
```

| `dify.cmd` | Equivalent `wslc compose` (run in `dify\docker`) |
| --- | --- |
| `.\dify.cmd up` | `wslc compose up -d --wait-timeout 600` (plus `--force-recreate` if `settings.psd1` changed) |
| `.\dify.cmd ps` / `logs -f api` / `stop` / `start` / `down` | `wslc compose ps` / `logs -f api` / `stop` / `start` / `down` |
| `.\dify.cmd down -v` | `wslc compose down -v` (`dify.cmd` does not run it until you type `DELETE`) |
| `.\dify.cmd open` | `Start-Process http://localhost/` |
| `.\dify.cmd --dry-run up` | `wslc compose --dry-run up -d` |
| `.\dify.cmd exec -T db_postgres psql -U postgres`, etc. | Anything else is passed to wslc-compose as it is |

### F-3. Settings in settings.psd1

You can manage the environment variables of Appendix A in a file. After changing it, run `.\dify.cmd up`; it detects the difference from the previous settings and adds `--force-recreate` automatically.

```powershell
@{
    HttpPort        = 8080     # changes the published port and the three related URLs together (also works around the } bug)
    # HttpsPort       = 8443
    # PluginDebugPort = 15003
    Env = @{
        # CONSOLE_API_URL = 'http://dify.example.local'
    }
}
```

To apply the settings in `settings.psd1` as environment variables when using `wslc compose` directly, run the following in `dify\docker`:

```powershell
& { . ..\..\operations\dify-wslc\common.ps1; Set-DifyEnvironment (Get-DifyEnvironment (Get-DifySettings)) }
```

## Appendix G. Route conflicts with corporate networks (Cisco Secure Client, etc.) and access to internal resources

### Background

In organizations that install a VPN client such as Cisco SSE (Cisco Secure Client) on Windows and use the RFC 1918 private range `172.16.0.0/12` internally, the VPN client may route this range as "internal network".

Meanwhile, wslc (the same engine as Docker) assigns container network subnets automatically from `172.17–172.31.x.x` by default (172.17 / 172.18 / 172.19 / 172.20 were used on the test PC). When the two overlap, problems like these can occur:

- Communication between Windows and the containers becomes unstable
- Containers cannot reach internal hosts in the same range (databases, LLM APIs, and so on)

This guide's override file (`docker-compose.override.yaml`) avoids the conflict by assigning fixed address ranges that are unlikely to overlap with corporate networks to every network Dify creates.

| Network | Purpose | Subnet |
| --- | --- | --- |
| `dify_default` | Almost all services (api / worker / web / db / redis / nginx / elasticsearch, etc.) | `10.250.0.0/24` |
| `dify_ssrf_proxy_network` | Between sandbox / api / ssrf_proxy (no outbound access) | `10.250.1.0/24` |
| `dify_local_sandbox_proxy_network` | Between agent_ssrf_proxy and local_sandbox (no outbound access) | `10.250.2.0/24` |
| `dify_agent_sandbox_network` | Control channel from agent_backend to local_sandbox (no outbound access) | `10.250.3.0/24` |
| `dify_milvus` / `dify_opensearch-net` | Created only when Milvus / OpenSearch is used | `10.250.4.0/24` / `10.250.5.0/24` |

### G-1. Check for overlap with corporate address ranges

Run in a **non-elevated** PowerShell **while connected to the VPN**.

```powershell
# Routes added by the VPN client (check that 10.250.x.x is not included)
Get-NetRoute -AddressFamily IPv4 | Where-Object { $_.DestinationPrefix -like '10.*' -or $_.DestinationPrefix -like '172.*' } |
    Sort-Object DestinationPrefix | Format-Table DestinationPrefix, NextHop, InterfaceAlias -AutoSize
```

- If destinations starting with `10.250.`, or broad destinations that include `10.250.0.0/16` such as `10.0.0.0/8`, point to the VPN interface (`Cisco AnyConnect` / `Cisco Secure Client`, etc.), they may overlap. Ask your network administrator for ranges that are not used internally.
- Asking your network administrator about the corporate address ranges is the most reliable approach (depending on the VPN configuration, they may not appear in the route table).

### G-2. Change the subnets

Edit `subnet` and `gateway` in the `networks:` section at the end of `dify\docker\docker-compose.override.yaml`.

```yaml
  default:
    ipam:
      driver: default
      config:
        - subnet: 10.250.0.0/24     # ← change to a free range
          gateway: 10.250.0.1       # ← the first address of that subnet
```

- **Allowed ranges:** choose from `10.0.0.0/8`, `172.16.0.0/12`, and `192.168.0.0/16`. Dify's SSRF proxy (Squid) accepts traffic only from these ranges; with any other range, Dify's outbound traffic is denied.
- Make sure the six networks do not overlap with each other.
- In wslc, a network can have only one IPv4 subnet (IPv6 is not supported).
- Also apply the change to `operations\dify-wslc\docker-compose.override.yaml` (the master copy).

### G-3. Apply the change

If Dify has been started before, the subnets of existing networks cannot be changed. Run `down` and then `up` again. `down` does not delete the data in named volumes (**do not add `-v`**).

```powershell
cd "$env:DIFY_WSLC_HOME\dify\docker"
wslc compose down
wslc compose up -d --wait-timeout 600
wslc network inspect dify_default | Select-String '"Subnet"'     # should show the new subnet
```

If you run `up` without `down`, it stops with `wslc-compose: network 'dify_default' conflicts with the requested settings: ipam.subnet; ...` (for safety, existing networks are not recreated automatically).

### G-4. Calling internal APIs from Dify (SSRF proxy allow-list)

Even after fixing route conflicts, **Dify's SSRF proxy (ssrf_proxy) denies all traffic to private addresses by default** (`10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`, `100.64.0.0/10`, and so on). This is a security control that prevents workflows from being abused to call internal servers.

To call internal APIs from workflow HTTP Request nodes, tools, or plugins, add the allowed destinations, comma-separated, at the end of `dify\docker\.env`.

```text
SSRF_PROXY_ALLOW_PRIVATE_IPS=172.20.10.0/24,10.1.2.3
SSRF_PROXY_ALLOW_PRIVATE_DOMAINS=internal-llm.example.co.jp
```

- `SSRF_PROXY_ALLOW_PRIVATE_IPS`: allowed IP addresses or ranges (CIDR).
- `SSRF_PROXY_ALLOW_PRIVATE_DOMAINS`: allowed domains (including their subdomains).
- Allow only the destinations you need.
- Apply with `wslc compose up -d` (ssrf_proxy and agent_ssrf_proxy are recreated).

> With Docker Compose, writing these two values in `dify\docker\.env` is enough. wslc-compose 0.7.2 does not apply them (the limitation in Appendix A-1), so the override passes the `.env` values explicitly to ssrf_proxy and agent_ssrf_proxy.

### G-5. Routing plugin_daemon's outbound traffic through ssrf_proxy

**Facts (confirmed in the source code of Dify 1.20.0 / dify-plugin-daemon 0.6.15; Dify 1.21.0 ships 0.6.17-local)**

- api and worker send outbound HTTP traffic through `SSRF_PROXY_HTTP_URL` / `SSRF_PROXY_HTTPS_URL` (that is, ssrf_proxy).
- **plugin_daemon, however, does not read these settings.** It receives the same values through `api-worker.defaults`, but its code never references them. plugin_daemon uses only the standard `HTTP_PROXY` / `HTTPS_PROXY` / `NO_PROXY`.
- Dify's standard configuration sets none of these three. Because plugin_daemon is also on the `default` network, which has outbound access, the following traffic goes **directly to the Internet or the corporate network, bypassing ssrf_proxy**:
  - Downloading plugins from the marketplace
  - Installing plugin dependencies (`uv pip install`, from PyPI and so on)
  - HTTP traffic from plugin processes (such as calls to model provider APIs)

**What this guide does (set in the override)** (see the figure in G-6 for the traffic paths)

It sets `HTTP_PROXY` / `HTTPS_PROXY` = `http://ssrf_proxy:3128` on plugin_daemon so that the traffic above goes through ssrf_proxy. plugin_daemon passes these three values on to plugin processes and to `uv`.

- The SSRF rules (denying private destinations) and the allow-list in G-4 also apply to traffic from plugins.
- The traffic is recorded in the ssrf_proxy (Squid) log. To check, run `wslc compose logs ssrf_proxy` after installing a plugin; you should see `CONNECT` to `marketplace.dify.ai` or `pypi.org`.
- `NO_PROXY` is `localhost,127.0.0.1,api,plugin_daemon,10.250.0.0/24,10.250.1.0/24`.
  - `api` (Dify itself) is excluded so that Squid does not deny plugins fetching files from Dify, for example.
  - `10.250.0.0/24` and `10.250.1.0/24` are the networks plugin_daemon belongs to. They are excluded so that the health checks plugin_daemon runs between cluster nodes (`http://<node IP>:5002/health/check`) are not sent to Squid and denied (on the test PC, `TCP_DENIED` was observed right after plugin_daemon was recreated, and this setting fixed it). If you change the subnets in Appendix G-2, change this value in the override too.
- plugin_daemon's startup order is also adjusted so that ssrf_proxy starts first.
- **PyPI mirror auto-detection is disabled (`PIP_MIRROR_AUTO_DETECT=false`).** By default, plugin_daemon (confirmed in 0.6.15 source) connects to PyPI mirrors in China (`mirrors.aliyun.com`, `pypi.tuna.tsinghua.edu.cn`) at every start to test them, and if one is faster than the official pypi.org, it installs plugin dependencies from that mirror. Dify's configuration files have no such item, and in the real startup on the test PC, connections to both mirrors were recorded in the ssrf_proxy log. To pin the source of dependencies to the official pypi.org, the override disables it.
  - To use an internal PyPI mirror, set `PIP_MIRROR_URL=<mirror URL>` in `dify\docker\.env` (the override passes it to plugin_daemon). If the mirror is internal, also add it to the allow-list in G-4.
  - To re-enable auto-detection, set `PIP_MIRROR_AUTO_DETECT=true` in `.env`.

**What changes because of this (notes)**

- **Plugins that use internal servers need allow-list entries.** Plugins that use an internal LLM (such as an internal Ollama or an OpenAI-compatible API) or an internal PyPI mirror (`PIP_MIRROR_URL`) are denied as they are. Add the destinations to `SSRF_PROXY_ALLOW_PRIVATE_IPS` / `SSRF_PROXY_ALLOW_PRIVATE_DOMAINS` in G-4.
- **HTTPS passes only to port 443** (Squid's configuration). Destinations such as `https://llm.example.co.jp:8443` are denied.
- **Plugins that ignore proxy environment variables** (for example, ones using their own socket connections) can still connect directly. Blocking them completely would require removing plugin_daemon from the `default` network, which affects its connections to the database, Redis, and agent_backend and the publishing of the remote-debugging port (5003), so this guide does not do it.
- **Environments where the Internet or intranet can be reached only through a corporate proxy:** set a corporate proxy above ssrf_proxy (G-6).
- **To revert (Dify's default direct traffic):** add the following two lines to `dify\docker\.env` and run `wslc compose up -d`.

  ```text
  PLUGIN_DAEMON_HTTP_PROXY=
  PLUGIN_DAEMON_HTTPS_PROXY=
  ```

### G-6. Upstream proxy: putting a corporate proxy above ssrf_proxy (Cisco SSE environments, etc.)

> **Verification status:** **not verified** in a real Cisco SSE environment (the personal test PC does not have Cisco SSE). The plan is to verify it on a corporate PC and update this section. On the test PC, a separate Squid acting as the corporate proxy was used to confirm that the mechanism works (ssrf_proxy → stand-in corporate proxy → the Internet / a stand-in intranet server); see the [dry-run verification report](Dify-1.20.0-wslc-compose-verification-report.md).

**Why it is needed**

In corporate environments with Cisco SSE (Cisco Secure Client), the following destinations may be reachable only through a corporate proxy:

- Intranet endpoints: Azure OpenAI / Microsoft Foundry exposed through private endpoints, and so on
- The Internet

Dify's outbound traffic leaves directly from ssrf_proxy (Squid). It is therefore necessary to chain a corporate proxy above ssrf_proxy (an **upstream proxy**).

![Outbound traffic paths: traffic from api / worker, plugin_daemon, and the Agent sandbox goes through ssrf_proxy. ssrf_proxy denies private destinations unless allow-listed, sends traffic to Dify internal services directly, and forwards everything else to the corporate proxy when one is set; the corporate proxy reaches the Internet and intranet Azure OpenAI / Microsoft Foundry](images/egress-proxy.svg)

In Dify, model providers such as Azure OpenAI run as plugins. Plugin traffic goes through ssrf_proxy only because of the plugin_daemon settings in G-5; without them, plugin traffic does not go through the corporate proxy.

**How to set it up**

Add the corporate proxy's details at the end of `dify\docker\.env`. Ask your network administrator for the proxy's host name, port, and whether authentication is required (you may also find them in a PAC file or in Windows' proxy settings).

```text
# Corporate proxy (upstream of the proxy chain)
SSRF_UPSTREAM_PROXY_HOST=proxy.example.co.jp
SSRF_UPSTREAM_PROXY_PORT=8080
# Only if Basic authentication is required
# SSRF_UPSTREAM_PROXY_LOGIN=user:password

# If destinations resolve to private addresses, also add them to the allow-list (G-4)
SSRF_PROXY_ALLOW_PRIVATE_DOMAINS=.openai.azure.com,.services.ai.azure.com,.cognitiveservices.azure.com
```

Then apply it (ssrf_proxy and agent_ssrf_proxy are recreated):

```powershell
cd "$env:DIFY_WSLC_HOME\dify\docker"
wslc compose up -d
wslc compose logs ssrf_proxy | Select-String 'override'     # should show [override] upstream proxy: proxy.example.co.jp:8080
```

**How it works (ssrf_proxy / agent_ssrf_proxy in the override)**

When `SSRF_UPSTREAM_PROXY_HOST` is set, the following lines are appended to the end of Squid's configuration at startup (Dify's files are not modified):

```text
acl dify_internal dstdomain localhost api agent_backend sandbox plugin_daemon
cache_peer <corporate proxy> parent <port> 0 no-query no-digest default name=corp_upstream [login=...]
always_direct allow dify_internal
never_direct allow all
```

- `never_direct allow all`: send all traffic to the corporate proxy (nothing leaves directly).
- `always_direct allow dify_internal`: traffic to Dify's own services (api, agent_backend, and so on) goes directly instead of to the corporate proxy. For example, the Agent sandbox fetching files from api must reach it directly.
- The SSRF rules (denying private destinations, and the allow-list) are applied by ssrf_proxy **before** traffic is sent to the corporate proxy.

**Name resolution and the allow-list** (confirmed on the test PC)

| Destination | Result | Required setting |
| --- | --- | --- |
| Cannot be resolved from inside the containers (resolvable only by the internal DNS) | ssrf_proxy cannot evaluate the destination, so it lets it through; the corporate proxy resolves it and connects | None |
| Resolvable from inside the containers and resolves to a private address (such as a private endpoint) | ssrf_proxy denies it under the SSRF rules (403) | Add it to `SSRF_PROXY_ALLOW_PRIVATE_DOMAINS` / `_IPS` |
| Resolves to a public address | Passes | None |

In Cisco SSE environments, name resolution inside the containers may reach the internal DNS through Windows, and private endpoints may resolve to private addresses. In that case the allow-list is needed, so the example above includes it from the start. Allow only the domains you need.

**Limitations and notes**

- **Authentication:** the only authentication Squid can pass to the corporate proxy is Basic authentication (`login=`). Proxies that require NTLM / Kerberos (Windows integrated authentication) cannot be used this way. In that case, ask your network administrator whether connections from the Dify PC can be allowed without authentication.
- **Corporate proxy host name:** it must be resolvable from inside the containers. If it is not, specify an IP address.
- **Right after startup:** if ssrf_proxy cannot reach the corporate proxy when it starts, the log shows `ERROR: Connection to corp_upstream failed` and the corporate proxy is unusable for a while (on the test PC it recovered automatically within seconds). If it persists, check the proxy's host name and port and the VPN connection.
- **TLS inspection:** if the corporate proxy or Cisco SSE decrypts and inspects TLS, each container (api, plugin_daemon, and so on) must trust the corporate root CA certificate. This is outside the scope of this guide (to be checked on a corporate PC).
- **HTTPS ports:** ssrf_proxy passes HTTPS only to port 443 (same as the note in G-5).
- **Not covered by this setting:** pulling images (`wslc compose pull`) and downloading the Elasticsearch plugins do not go through ssrf_proxy. If they need the corporate proxy, each must be configured separately (to be checked on a corporate PC).
- **To revert:** remove `SSRF_UPSTREAM_PROXY_HOST` from `.env` (or leave it empty) and run `wslc compose up -d`.

**Items to verify on a corporate PC** (this section will be updated based on the results)

- [ ] The corporate proxy's host name, port, and authentication method (Basic / NTLM / Kerberos / none)
- [ ] `wslc compose logs ssrf_proxy` shows `[override] upstream proxy: ...` and `Connection to corp_upstream failed` does not persist
- [ ] What the Azure OpenAI / Microsoft Foundry endpoint names resolve to from inside the containers (a private address, or not resolvable)
- [ ] Azure OpenAI (the intranet endpoint) can be registered under Dify's "Settings" → "Model Provider" and chat works
- [ ] In the ssrf_proxy log (`wslc compose logs ssrf_proxy`), that traffic shows `FIRSTUP_PARENT` (via the corporate proxy)
- [ ] Whether TLS is inspected and whether a root CA certificate is needed (no errors such as `SSL certificate verify failed`)
- [ ] Whether pulling images and downloading the Elasticsearch plugins need corporate proxy settings

### G-7. Out of scope

- **Host-wide automatic address pools:** wslc has no equivalent of Docker's `daemon.json` `default-address-pools` / `bip`. wslc's default network (`bridge` = `172.17.0.0/16`) and networks of projects other than Dify are not changed by this setting. If containers other than Dify also conflict, specify `ipam` in their Compose files in the same way.
- **NAT for WSL distributions:** the "vEthernet (WSL ...)" adapter on Windows (`172.21.160.0/20` on the test PC) is for WSL distributions and is separate from this setting. This guide does not use WSL distributions, so it is not affected. If you also use WSL distributions on the same PC and they conflict, consider `networkingMode=mirrored` in `.wslconfig`.
- **The wslc session VM itself:** on the test PC, the session VM's outbound address was on the same network as Windows (`192.168.1.x`), and `172.16.0.0/12` was not used.

## References

- wslc-compose: https://github.com/bacarndiaye/wslc-compose (v0.7.2, PyPI: https://pypi.org/project/wslc-compose/0.7.2 )
- uv: https://docs.astral.sh/uv/
- Dify 1.21.0 docker: https://github.com/langgenius/dify/tree/1.21.0/docker
- WSL mount-limit message (`MessageWslcTooManyVirtioFsShares`, still present in master as of 2026-12-04): https://github.com/microsoft/WSL/blob/master/localization/strings/en-US/Resources.resw
