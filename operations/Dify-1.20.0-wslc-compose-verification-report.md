![Dify 1.20.0 x wslc compose: the flow of starting Dify with wslc compose from PowerShell](images/dify-wslc-header.svg)

# Dify 1.20.0 wslc-compose Setup Guide: Dry-Run Verification Report

Verification date: 2026-12-06
Scope: [Dify wslc-compose setup guide](Dify-wslc-compose-setup-guide.md) (1.20.0 revision at the time of verification) and the full set of files under [dify-wslc/](dify-wslc/) (override, helper scripts, `settings.psd1`)
Verifier: AI agent (Claude Code). The commands in the guide were run as written in PowerShell.

## Conclusion

**Chapters 1 to 7 and Appendices A to G of the guide were run in order from the beginning. Within the scope that does not start containers (a dry run), everything worked as documented. This verification found nothing in the guide that needs to be fixed.**

- A new working folder was created whose path contains a space and Japanese characters. Dify was cloned again from GitHub.
- The commands were run following the guide's rules for "Automated execution by an autonomous AI agent" (reloading PATH, `-Force`, and so on). Operations that require human judgment (permanent changes to the execution policy or the profile, saving user environment variables, elevated operations, deleting data) were confirmed with alternative methods that do not change the settings of the verification machine (see "1. Verification environment and method").
- Actual startup, browser operations, and behavior in a Cisco SSE environment cannot be confirmed by a dry run. They are listed in "4. Items to confirm with an actual startup" and "5. Items to confirm in the corporate (Cisco SSE) environment".

## 1. Verification environment and method

| Item | Value |
| --- | --- |
| OS | Windows 11 Pro 10.0.26300 |
| WSL / wslc | 3.0.5.0 / 3.0.5.0 |
| wslc-compose | 0.7.1 |
| uv | 0.11.11 (the winget distribution is 0.13.13) |
| git | 2.43.0.windows.1 |
| PowerShell | 7.7.0 (main verification), Windows PowerShell 5.1.26100 (some commands and scripts checked) |
| Privileges | Non-elevated (the administrator check command returns `False`) |
| Cisco Secure Client | None |

To avoid changing the settings of the verification machine, the following steps were confirmed with alternative methods.

| Operation in the guide | Alternative method used in verification |
| --- | --- |
| 1-2 Saving to a user environment variable (`SetEnvironmentVariable(..., 'User')`) | Proceeded with only the current shell's environment variable (line 1). Saving, reading, and deleting at user scope were confirmed in an earlier verification using a variable with a different name |
| 2-1 Installation with uv | Installed into an isolated directory. Configured uv not to use any installed Python (`UV_PYTHON_PREFERENCE=only-managed`) to reproduce "a PC without Python" |
| 2-2 `Set-ExecutionPolicy -Scope CurrentUser` | Confirmed with `-Scope Process -Force` |
| 2-3 Appending to the profile | Loaded a temporary file with the same content in a `-NoProfile` shell |
| Creating containers, networks, and volumes | Confirmed the wslc commands that would be run with `--dry-run`. The only operations actually performed against wslc were read-only ones such as `version`, `ps`, `list`, `network list`, `volume list`, `images`, and `network inspect` |

## 2. Results by chapter

### Prerequisites and Chapter 1

| Target | Result | Details |
| --- | --- | --- |
| Non-elevated check command | ✅ | `False` (PowerShell 7 and 5.1) |
| 1-1 `wsl --version` / `git --version` / port check | ✅ | WSL 3.0.5.0, git 2.43.0. Nothing is using ports 80 / 443 / 5003 / 9200 |
| 1-2 `$env:DIFY_WSLC_HOME = (Get-Location).Path` | ✅ | The path containing a space and Japanese characters was stored. `Test-Path ...docker-compose.override.yaml` → `True` |

### Chapter 2 (installing the tools)

| Target | Result | Details |
| --- | --- | --- |
| uv is available in winget | ✅ | `winget show --id astral-sh.uv` → "Found uv [astral-sh.uv]", version 0.13.13 |
| 2-1 `uv tool install "wslc-compose==0.7.1"` | ✅ | Installed from a state without Python (`Installed 2 executables: wslc, wslc-compose`). `wslc-compose version` → `wslc 3.0.5.0` / `wslc-compose 0.7.1` (as shown in the guide) |
| 2-1 `uv tool update-shell` | ✅ | In an environment where it is already installed, it prints `already in PATH` and changes nothing |
| 2-2 `Get-ExecutionPolicy -List` | ✅ | Each scope was displayed (MachinePolicy / UserPolicy / CurrentUser are `Undefined`, LocalMachine is `RemoteSigned`) |
| 2-2 `Set-ExecutionPolicy ... -Force` | ✅ | Became `RemoteSigned` without a confirmation prompt (confirmed with `-Scope Process`) |
| 2-3 `wslc compose` before setting PATH | ✅ (error as documented in the guide) | "unrecognized command: 'compose'" |
| 2-3 The one-line profile entry | ✅ | In both PowerShell 7 and 5.1, `wslc` pointed to `%USERPROFILE%\.local\bin\wslc.exe` and `wslc compose version` worked |
| PATH reload for AI agents | ✅ | In the same shell, `wslc` pointed to the wrapper and `wslc compose version` worked |

### Chapters 3 and 4 (getting Dify, placing the configuration files)

| Target | Result | Details |
| --- | --- | --- |
| 3 `git clone -c core.autocrlf=false --depth 1 --branch 1.20.0 ...` | ✅ | About 25 seconds, about 187 MB. `git describe --tags` → `1.20.0` |
| 4-1 Copying the override | ✅ | Copied using the relative path from `..\..\operations\dify-wslc\` |
| 4-2 Creating `.env` | ✅ | Four lines were displayed: `COMPOSE_PROFILES=elasticsearch-ja,postgresql,collaboration`, a 64-character token, `VECTOR_STORE=elasticsearch-ja`, `COMPOSE_PROJECT_NAME=dify`. No BOM, no CR |
| No changes to Dify's files | ✅ | `git status --porcelain --ignored` showed only `docker/.env` and `docker/docker-compose.override.yaml`, both covered by Dify's `.gitignore` |
| 4-3 `wslc compose config` | ✅ | Exit code 0. Only three warnings: `knowledge_fs` / `iris` / `opengauss` (as documented in the guide) |
| 4-3 Mount count | ✅ | `Count` = 5 |
| 4-3 Passing the vector store | ✅ | `-e VECTOR_STORE=elasticsearch-ja` on the `--name dify-api-1` line |

### Chapters 5 to 7 (startup, checking operation, daily operations)

| Target | Result | Details |
| --- | --- | --- |
| 5 `wslc compose up -d --wait-timeout 600` (`--dry-run`) | ✅ | Exit code 0. Plan to create 16 containers, 4 networks, and 8 named volumes. `weaviate` is not created |
| 5 Startup order | ✅ | In the order `redis` → `init_permissions` → `db_postgres` → `ssrf_proxy` → `plugin_daemon` → `agent_backend` → `agent_ssrf_proxy` → `api` → … ssrf_proxy comes before plugin_daemon |
| 5 Elasticsearch | ✅ | `-e VECTOR_STORE=elasticsearch-ja -e node.store.allow_mmap=false -p 9200:9200 -v dify_dify_es01_data:/usr/share/elasticsearch/data -m 2g` |
| 5 Networks | ✅ | `dify_default` → `--subnet 10.250.0.0/24 --gateway 10.250.0.1`. `dify_ssrf_proxy_network` / `dify_local_sandbox_proxy_network` / `dify_agent_sandbox_network` → `10.250.1-3.0/24` respectively, all `--internal` |
| 5 plugin_daemon | ✅ | `-e HTTP_PROXY=http://ssrf_proxy:3128 -e HTTPS_PROXY=http://ssrf_proxy:3128 -e NO_PROXY=localhost,127.0.0.1,api`. The original `PLUGIN_REMOTE_INSTALLING_PORT=5003` is also retained |
| 5 ssrf_proxy | ✅ | With the defaults, the allowlist and corporate proxy values are passed empty (Dify's standard behavior). The startup process includes the step that adds the corporate proxy lines |
| 5 `wslc compose pull` (`--dry-run`) | ✅ | Exit code 0. Generated in order starting with `wslc.exe pull redis:6-alpine` |
| 6 `wslc compose ps` | ✅ | Exit code 0 (only the header is displayed because there are no containers) |
| 6 `wslc network inspect dify_default` | Not verified | A dry run does not create networks, so it results in "network not found". To be confirmed with an actual startup |
| 6-2 kuromoji check command | ✅ (argument passing) | `wslc.exe exec -i elasticsearch bin/elasticsearch-plugin list` was generated |
| 6-2 `_analyze` PowerShell | ✅ (syntax) | Ran without errors in PowerShell 5.1 as well (up to building the authentication header and the UTF-8 body) |
| 6-2 `vdb-migrate` | ✅ (argument passing) | `wslc.exe exec -i -t dify-api-1 flask vdb-migrate` |
| 7 `exec api bash` (`--dry-run`) | ✅ | `wslc.exe exec -i -t dify-api-1 bash` |
| 7 `logs -f api` / `stop` / `start` / `restart api` (`--dry-run`) | ✅ (argument passing) | Because there are no containers, the result is `no containers found` (exit code 1) |
| 7 `down` / `down -v` (`--dry-run`) | ✅ (argument passing) | Exit code 0. There is nothing to delete, so there is no output |
| 7 Real wslc commands | ✅ | `wslc list -a` / `network list` / `volume list` / `images` all returned exit code 0 |

### Appendices

| Target | Result | Details |
| --- | --- | --- |
| A-1 Checking whether a key is in `.defaults` | ✅ | `CONSOLE_API_URL=${CONSOLE_API_URL:-}` was displayed. `SECRET_KEY` had 0 matches, consistent with the guide |
| A-2 Changing the port (4 environment variables + `--force-recreate`) | ✅ | nginx is `-p 8080:80`. Passed through wslc-compose's expansion, the values became `NEXT_PUBLIC_SOCKET_URL=ws://localhost:8080`, `TRIGGER_URL=http://localhost:8080`, `ENDPOINT_URL_TEMPLATE=http://localhost:8080/e/{hook_id}` (correctly a single trailing `}`) |
| B Backup | ✅ (argument passing) | `wslc.exe exec -i dify-db_postgres-1 pg_dump -U postgres -Fc -f /tmp/dify.dump dify`. `wslc cp` supports the `CONTAINER:PATH` format (confirmed in the help) |
| C Upgrading | ✅ | Because 1.20.0 is the latest, 1.19.0 was used instead. After fetching and switching tags, `.env` and the override remained; with 1.19.0, `config` also returned exit code 0, there were 5 mounts, and `VECTOR_STORE` was passed to api. Afterwards it was switched back to 1.20.0 |
| E Running outside `dify\docker` | ✅ | `wslc-compose: no compose file found (looked for compose.yaml / ... in this directory and parents)`, exit code 1 (as documented in the guide) |
| F `setup.cmd` (first run) | ✅ | All items `[OK]`: wslc, git, wslc-compose, Dify (1.20.0), override copy, `.env` creation, `settings.psd1`, ports 80 / 443 / 5003, `config`, 5 mounts, vector store |
| F `setup.cmd` (second run) | ✅ | "Already placed (up to date)" and "Already created (not changed)" |
| F `dify.cmd` | ✅ | `help` displays the usage. `--dry-run up` plans 16 containers. `--dry-run open` only displays the URL and does not open a browser. For `down -v`, entering anything other than `DELETE` at the confirmation prints "Aborted" (exit code 1) |
| F `settings.psd1` | ✅ | Set `HttpPort = 8080` and `Env.CONSOLE_API_URL`, and ran `--dry-run up` with a fingerprint different from the previous one. The change was detected and nginx became `-p 8080:80` |
| F-3 The one-liner that applies the settings to environment variables | ✅ | `EXPOSE_NGINX_PORT=8080`, `CONSOLE_API_URL=http://dify.example.local`, and `ENDPOINT_URL_TEMPLATE=http://localhost:8080/e/{hook_id` (a value that already includes the workaround for the wslc-compose bug) were set |
| F Running `.ps1` directly under RemoteSigned | ✅ | Ran `dify.ps1 --dry-run up` from `pwsh -ExecutionPolicy RemoteSigned`; it planned 16 containers |
| G-1 Route check command | ✅ | Ran successfully (the verification machine has no VPN, so the 6 routes displayed were WSL and Hyper-V routes) |
| G-4 Allowlist | ✅ | `SSRF_PROXY_ALLOW_PRIVATE_IPS=172.20.10.0/24,10.1.2.3` in `.env` was passed to ssrf_proxy |
| G-5 Reverting plugin_daemon | ✅ | Writing `PLUGIN_DAEMON_HTTP_PROXY=` / `PLUGIN_DAEMON_HTTPS_PROXY=` in `.env` passed empty values (Dify's standard direct communication) |
| G-6 Upstream (chained) proxy | ✅ (argument passing) | `SSRF_UPSTREAM_PROXY_HOST=proxy.example.co.jp` / `_PORT=8080` in `.env` was passed to both ssrf_proxy and agent_ssrf_proxy |

## 3. Items confirmed outside the dry run (earlier verifications)

Items confirmed on real hardware with temporary containers and networks, as the basis for the design. All of them were deleted after confirmation.

| Item | Result | Related section |
| --- | --- | --- |
| Mount limit (about 15) | Not reproduced on wslc 3.0.5.0 (30 concurrent, 50 cumulative). [wslc-mount-limit-investigation.md](../research/wslc-mount-limit-investigation.md) | Appendix D, override |
| `chown` / `chmod` on Windows folders | Succeeded on virtiofs and persisted when viewed from another container | Appendix D |
| Mounting a path containing a space and Japanese characters | File names and UTF-8 contents were readable | 1-2 |
| Precedence of `-e` and `--env-file` | `-e` takes precedence (passing `weaviate` via `--env-file` and `elasticsearch-ja` via `-e` yields `elasticsearch-ja`) | Appendix A-1, Appendix D (`VECTOR_STORE`) |
| `.env` loses to `.defaults` | In wslc-compose 0.7.1, `A=from_dotenv` in `.env` was overwritten by `A=${A-from_defaults}` in `.defaults` | Appendix A-1 |
| VM `vm.max_map_count` | 65530 (Elasticsearch recommends 262144) | Appendix D (`node.store.allow_mmap=false`) |
| Inheriting the owner of named volumes | New volumes inherited the owner from the image | Appendix D (Elasticsearch data) |
| `-m 2g` (lowercase unit) | Accepted | Elasticsearch memory limit |
| IPAM (`subnet` / `gateway` / `internal`) | wslc-compose accepted them, and containers got `10.250.x.x`. Specifying a subnet later for an existing network stops with `conflicts with the requested settings: ipam.subnet`; it took effect after `down` → `up` | Appendices G-2 and G-3 |
| How plugin_daemon handles proxy settings | Confirmed in the dify-plugin-daemon 0.6.15 source that it does not reference `SSRF_PROXY_*` and uses only `HTTP(S)_PROXY` / `NO_PROXY` | Appendix G-5 |
| Upstream (chained) proxy | Confirmed by setting up a Squid acting as the corporate proxy. Both HTTP and HTTPS were relayed via `FIRSTUP_PARENT`. Destinations that exist only on the intranet were connected to by the stand-in corporate proxy. Destinations resolving to private addresses returned 403, and returned 200 after being added to the allowlist. Traffic to Dify-internal destinations was `HIER_DIRECT`. If the corporate proxy could not be reached right after ssrf_proxy started, the result was `TCP_TUNNEL/500` for a few seconds | Appendix G-6 |
| Running wslc from the AI agent's shell | `wslc run` / `list` / `exec` / `network` / `volume`, and `wslc compose up -d` / `logs` / `down` worked | "Automated execution by an autonomous AI agent" |

## 4. Items to confirm with an actual startup

These cannot be confirmed by a dry run. Record them during the first actual startup (including the checklist items in Chapter 6 of the guide).

- [ ] `wslc compose up -d` finishes with exit code 0 (no failed services)
- [ ] The override's startup process (for nginx and the two Squid instances, copy the configuration files and then run the original startup script) works, and each container stays running
- [ ] `init_permissions` finishes with exit code 0 on named volumes, and `db_postgres` becomes healthy
- [ ] `elasticsearch` is running after the plugins are installed (it starts with `node.store.allow_mmap=false`). `analysis-icu` and `analysis-kuromoji` appear in `bin/elasticsearch-plugin list`. `_analyze` splits Japanese text into words
- [ ] `"Subnet"` in `wslc network inspect dify_default` is `10.250.0.0/24`
- [ ] `api` becomes healthy, and an administrator can be created at `/install`
- [ ] Installing plugins, calling model APIs, and running code nodes (`sandbox`) succeed. `wslc compose logs ssrf_proxy` records traffic to `marketplace.dify.ai` / `pypi.org` / the model APIs
- [ ] When a High Quality knowledge base is created, the index settings include `kuromoji_tokenizer`. In a Retrieval Test with Hybrid Search, Japanese queries return results
- [ ] Operations in the Dify UI match the labels used in the guide (Chunk Settings, Index Method, Hybrid Search, and so on)
- [ ] Data remains after `stop` / `start` / `restart` / `down` / `up`. `down -v` deletes the named volumes
- [ ] After Windows restarts, the services recover automatically via `restart: always`
- [ ] When the port is changed (Appendix A-2 / F-3), collaborative editing (WebSocket) works on the new port
- [ ] A dump can be retrieved with the backup procedure (`pg_dump -Fc` and `wslc cp`)
- [ ] With the 2-3 line written in the real `$PROFILE`, `wslc compose` works from a new PowerShell. The user environment variable saved in 1-2 can be read in a new PowerShell
- [ ] In elevated mode, the check command returns `True`

## 5. Items to confirm in the corporate (Cisco SSE) environment

The personal verification machine does not have Cisco Secure Client, so these are unverified. Bring the setup into the corporate environment to confirm them, and update the guide (mainly Appendix G).

- [ ] While connected to the VPN, check the routes from Appendix G-1 and confirm that they do not overlap with `10.250.0.0/16`
- [ ] While connected to the VPN, the Dify UI opens from Windows, and containers can reach internal hosts
- [ ] The corporate proxy's host name, port, and authentication method (Basic / NTLM / Kerberos / no authentication). With NTLM / Kerberos, the method in Appendix G-6 cannot be used
- [ ] `[override] upstream proxy: ...` appears in `wslc compose logs ssrf_proxy`, and `Connection to corp_upstream failed` does not keep appearing
- [ ] The result of resolving the Azure OpenAI / Microsoft Foundry endpoint names from inside a container (a private address, or unresolvable), and whether an allowlist entry is needed
- [ ] Azure OpenAI (an intranet endpoint) can be registered as a Model Provider, and the ssrf_proxy log shows `FIRSTUP_PARENT` (via the corporate proxy)
- [ ] Whether TLS inspection is in place and whether a root CA certificate is needed (whether errors such as `SSL certificate verify failed` appear)
- [ ] Whether separate corporate proxy settings are needed for pulling images and for downloading the Elasticsearch plugins (`CLI_JAVA_OPTS`, etc.)
- [ ] When an internal API is added to `SSRF_PROXY_ALLOW_PRIVATE_IPS`, it can be called from an HTTP Request node

## 6. Main fixes in earlier revisions (for reference)

Issues found and fixed during verification of earlier versions. They are already reflected in the current guide.

- Incorrect output order of `wslc-compose version`
- Incorrect example of a key that does not take effect in `.env` (`SECRET_KEY` is not in `.defaults` and can be set in `.env`)
- When changing the port, the three URLs that assume port 80 were not updated accordingly. Added a workaround for the wslc-compose bug that appends an extra `}` to the end of a URL
- Added a note that containers are not recreated when environment variables change
- Fixed the loss of `"` in the backup procedure's arguments in PowerShell 5.1
- Workaround for `wslc compose` being passed to the real wslc and failing when PATH is not set (2-3)
- Fixed a failure when calling `.cmd` from PowerShell 7, where 5.1 inherited PowerShell 7's module path
- Incorrect description of the error message when no compose file is found
- Fixed the check command `Select-String 'dify-api-1 '` matching the `Creating dify-api-1 ...` line
- Workaround for `VECTOR_STORE` / `SSRF_PROXY_ALLOW_PRIVATE_*` in `.env` not reaching api or ssrf_proxy (the override's `environment`)
- Workaround for plugin_daemon not going through ssrf_proxy (Appendix G-5)
- Fixed the upstream proxy setup sending even Dify-internal traffic to the corporate proxy (`always_direct`)
- Fixed `dify.cmd --dry-run open` opening a browser

## 7. Artifacts created during verification

Everything is inside the scratchpad and did not affect the project folder, the existing wslc-compose installation, the execution policy, the PowerShell profile, or user environment variables. At the end of the verification, the following was confirmed.

- wslc has 0 containers, networks, or volumes whose names contain `dify`
- The user environment variable `DIFY_WSLC_HOME` is not set
- The CurrentUser execution policy is `Undefined`
- There is no PowerShell profile

The following were created.

- A clone of Dify 1.20.0 (about 187 MB), a copy of `operations\` for verification, `.env`, and the override
- A uv tool environment installed in an isolated location (including Python)
- A temporary profile, a verification script (`verify-all.ps1`), and its execution log

## 8. Time required (for reference)

Command execution times measured during the dry-run verification. For the working time when a person performs the steps, see "Estimated time required" in the guide.

| Step | Measured | Notes |
| --- | --- | --- |
| 2-1 `uv tool install "wslc-compose==0.7.1"` | About 6 seconds | From a state without Python; includes the time for uv to download Python (about 61 MB) |
| Chapter 3 `git clone` | About 22-25 seconds | About 187 MB. Range across three verifications |
| 4-3 `wslc compose config` / `--dry-run up -d` | A few seconds | |
| Appendix F `setup.cmd` | A few seconds to a dozen or so seconds | Through prerequisite checks, override copy, `.env` creation, and configuration checks |

Because a dry run does not pull images or start containers, it does not include Chapter 5 (the first startup, about 24 minutes), which takes the longest, or the UI operations (about 20 minutes). These were measured in "9. Time required (measured)" of the [execution report](Dify-1.20.0-wslc-compose-execution-report.md).

The guide's estimate (about 1 hour 30 minutes in total for the first installation, of which about 60 minutes is human work and about 30 minutes is waiting) was derived from these measurements plus the time for a person to read and type the commands and to reopen PowerShell.
