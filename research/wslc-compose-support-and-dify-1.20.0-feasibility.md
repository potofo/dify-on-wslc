# wslc-compose Support Scope and Whether Dify 1.20.0 Can Run on It

Date of investigation: 2026-12-06
Subjects: `bacarndiaye/wslc-compose` 0.7.1 (commit `b3978df`), `wslc` 3.0.5.0 (WSL 3.0.5.0), and the `docker/` directory of Dify 1.20.0
Environment: Windows 11 Pro 26300. `wslc-compose.exe` was run from the Windows build of Python. No WSL distribution was used.

## Conclusion

**wslc-compose can load the standard Dify 1.20.0 configuration without any changes to the compose files, and it can build the complete startup plan. However, it has not yet been confirmed that Dify actually starts and is usable from a browser.** For now, the verdict is "possibly feasible, with conditions." The decision hinges on the following two points.

1. **Mount limit (not reproduced on real hardware; Addendum (2026-12-06)):** The standard configuration produces `-v` options for 26 bind mounts and 2 named volumes. The author's documentation reports that preview builds of wslc have a limit of "about 15 mounts per WSL session." [1][9] However, a separate investigation on this PC (wslc 3.0.5.0) found no errors with 30 simultaneous bind mounts, or with 50 cumulative bind mounts within the same session. The limit is therefore not expected to be an obstacle, at least at Dify's scale ([wslc-mount-limit-investigation.md](wslc-mount-limit-investigation.md)). That said, the latest WSL source still contains the limit error message (`MessageWslcTooManyVirtioFsShares`), so it is unclear whether the mechanism itself has been removed.
2. **Environment variable precedence (incompatibility confirmed on real hardware):** Dify 1.20.0 is designed on the assumption that Docker Compose v2.35 or later expands `KEY=${KEY-default}` entries written in `.defaults` files using the values from the root `.env`. wslc-compose does not use the root `.env` for this expansion. As a result, **settings written in the root `.env` or in per-service `*.env` files are overwritten by the default values in `.defaults`.** Startup is not affected if you keep the defaults, but customizations such as ports, URLs and passwords do not take effect. [3][4][5]

All other Compose features (`depends_on` conditions, health checks, multiple networks, `internal` networks, `restart: always`, profiles, YAML anchors, and `required: false` in `env_file`) were translated into wslc commands, as far as the standard configuration uses them.

## 1. How wslc-compose Works and Its Prerequisites

- It is a CLI written in Python whose only dependency is PyYAML. It parses compose files and runs commands such as `wslc run / create / network create / volume create` in sequence. It has no daemon and no state file; state is tracked through container labels. With `--dry-run`, it prints the wslc commands it would run, verbatim. [1]
- It is not Microsoft's official Compose support. Microsoft lists Compose support as a top priority on its roadmap ([6], Open as of 2026-12-03), but has not given a delivery date. The request for a Docker Engine-compatible API (`DOCKER_HOST`) is also still Open. [7][8]
- Requirements: Windows 11, a working `wslc`, and Python 3.9 or later (on either the Windows side or the WSL side). `wslc restart` / `cap_add` require wslc 3.0.5 or later. [1]
- Development model: a volunteer project maintained by one individual (MIT license). Since it is in the 0.x series, breaking changes are possible. The author also recommends pinning the version (`==0.7.1`). [1][2]

## 2. Compose Feature Support (0.7.1)

### Main supported features

| Category | Details |
| --- | --- |
| Services | `image`, `build` (local contexts only; `args` / `target` / `secrets`, etc.), `command` / `entrypoint`, `environment`, `env_file` (long syntax and `required: false`), `ports` (both long and short syntax, ranges, UDP), `user`, `working_dir`, `hostname`, `dns*`, `labels`, `stdin_open` / `tty` |
| Dependencies | Startup in topological order based on `depends_on`. Supports `service_healthy`, `service_completed_successfully`, and `required: false` |
| Health checks | `test` (CMD / CMD-SHELL / NONE), `interval`, `timeout`, `start_period`, `retries`, `disable`. `start_interval` is ignored |
| Storage | Named volumes, bind mounts (relative paths, Windows paths, `~`, `:ro`), `tmpfs`. File-sourced `secrets` / `configs` are handled as read-only bind mounts |
| Networking | Multiple networks, aliases, `ipv4_address`, `external`, `driver` / `internal` / IPv4 IPAM (at most one subnet). `host-gateway` is emulated with its own DNAT setup |
| Resources and other | `deploy.replicas` / `scale`, CPU and memory limits, GPU, `shm_size`, `ulimits`, `restart: always` / `"no"` (wslc 3.0.5 or later), `cap_add` / `cap_drop` (wslc 3.0.5 or later) |
| File composition | Layering with `-f`, automatic loading of `compose.override.yaml`, `include`, `extends`, `!reset` / `!override`, `profiles` / `COMPOSE_PROFILES`, `pull_policy` |
| Variable interpolation | Expands `${VAR:-x}` and similar forms using the same syntax as Compose. Nesting and `$$` are also supported |
| Commands | `up` / `down` / `ps` / `logs` / `exec` / `start` / `stop` / `restart` / `pull` / `build` / `config` / `version` |

### Ignored with a warning

- Features with no wslc equivalent: `privileged`, `devices`, `sysctls`, `init`, `pid`, `ipc`, `read_only`, `security_opt`, `logging`
- Partially unsupported: `restart: unless-stopped` / `on-failure`, `bind.propagation`, `volume.nocopy` / `subpath`, `uid` / `gid` / `mode` for `secrets`, `pull_policy: daily`, etc.
- Keys that wslc-compose does not read: `expose`, `platform`, `volumes_from`, `deploy.placement`, etc.

### Stops with an error

Anonymous volumes, Git or URL build contexts, secrets with `environment:` / `external:` sources, IPv6 or multi-subnet IPAM, circular references in `depends_on` / `extends`, and references to undeclared networks or volumes.

### Behavioral differences from Docker Compose (confirmed by reading the source)

| Item | Docker Compose | wslc-compose 0.7.1 |
| --- | --- | --- |
| Source for expanding `${VAR}` inside `env_file` | The project `.env` and the shell environment (Dify on v2.35 or later assumes the root `.env` values take precedence) | **Only lines earlier in the same file and the process environment variables.** It does not consult the root `.env` or other env_files loaded earlier (`read_dotenv_lines` in `loader.py`) [5] |
| `restart` | Native container restart | Emulated with stop and start |
| Port publishing | All interfaces | Published on the **Windows loopback**. `curl localhost` from inside a WSL distro does not reach it |
| Log attachment | Shows logs after `up` | Same (not shown when `-d` is used) |

### Constraints on the wslc side (preview to early GA)

These come from the author's README and MIGRATION.md; whether they still apply in 3.0.5.0 has not been confirmed. [1][9]

- **Mount limit:** About 15 mounts per session (`Too many volumes have been mounted (limit: 15)` / `0x8007000e`). The `wslc build` context also counts toward this quota. Clearing it requires `wsl --shutdown`, which stops all WSL containers and distros.
- **Session isolation:** Sessions are separated per Windows user and per elevation level. Containers and images are not visible between non-elevated and elevated (Run as administrator) terminals. At the same time, ports on `127.0.0.1` are contended between the two.
- **Service hangs:** If a session hangs, `Restart-Service WslService -Force` must be run with administrator privileges. Using `wslc system session terminate` while containers are running can deadlock wslc entirely.
- **Concurrent execution:** Invoking wslc several times concurrently can cause `ERROR_SHARING_VIOLATION`. wslc-compose calls wslc sequentially, so it does not run into this problem.

## 3. Results of Applying It to the Standard Dify 1.20.0 Configuration

### 3.1 Tests performed (this PC, wslc 3.0.5.0)

| Test | Result |
| --- | --- |
| `wslc-compose config` after `.env.example` → `.env` (with `DIFY_AGENT_LOCAL_SANDBOX_AUTH_TOKEN` generated and set) | **Exit code 0.** The only warnings concerned services outside the standard configuration (`expose` in `knowledge_fs`, `init` in `iris`, `privileged` in `opengauss`) |
| `wslc-compose --dry-run up -d` using the real `wslc.exe` | **Exit code 0.** wslc commands were generated for 4 networks, 2 volumes and 16 services |
| Checking env_file precedence with busybox (`A=from_dotenv` in `.env`, followed by `A=${A-from_defaults}` in `x.defaults`) | The value inside the container was **`A=from_defaults`**. Docker Compose v2.35 or later should yield `from_dotenv`, so this contradicts Dify's assumption |
| `chown -R 1001:1001` and `chmod 700` on a Windows-path bind mount (virtiofs) with busybox | **Succeeded.** Viewed from another container, the owner `1001` and permissions `drwx------` were preserved. The requirements of `init_permissions` and of the PostgreSQL data directory are expected to be met |

### 3.2 Compose features used by the standard configuration and their support status

The profiles of the standard configuration are `weaviate,postgresql,collaboration`.

| How Dify uses it | Supported | Notes |
| --- | --- | --- |
| YAML anchors (`x-shared-*` and `<<:`) | Yes | Expanded |
| Long `env_file` syntax with `required: false`, and `${VECTOR_STORE:-weaviate}` in paths | Yes | Optional files that do not exist are skipped |
| Mechanism that gives the root `.env` precedence via `${KEY-default}` inside `env_file` | **No** | See 3.3 |
| `depends_on` (`service_completed_successfully` / `service_healthy` / `required: false`) | Yes | Dependencies in unselected profiles (`db_mysql`, `oceanbase`, etc.) are not waited for (`dependencies.py`) |
| `healthcheck` (including `disable: ${...:-true}`) | Yes | worker and worker_beat get `--no-healthcheck` |
| Multiple networks and `internal: true` | Yes | Order is `create` → `network connect` → `start`. `ssrf_proxy_network` and others are created with `--internal` |
| `restart: always` | Yes | `--restart always` on wslc 3.0.5 or later |
| Ports 80 / 443 / 5003 | Yes | Published on the Windows loopback. Conflicts if IIS or similar is using port 80 |
| Single-file bind mounts (nginx and squid templates) | Partial | The generated commands are correct. The actual mounts have not been verified |
| `$$` and multi-line shell in `entrypoint` / `command` | Yes | Converted to `$` and passed to the container |

### 3.3 Environment variable precedence incompatibility (confirmed)

For each service, Dify 1.20.0 loads env_files in the order `[optional *.env] → ./.env → *.defaults`. The contents of `*.defaults` take the form `MIGRATION_ENABLED=${MIGRATION_ENABLED-true}`. Docker Compose v2.35 or later expands this `${...}` using the values from the root `.env`, so the root `.env` values survive even though `.defaults` is read afterward. [3][4]

wslc-compose 0.7.1 expands this `${...}` using only the process environment variables and lines in the same file. As a result, the default values are written out as-is from `.defaults`. Since wslc's `--env-file` gives precedence to whichever is specified later (confirmed with busybox), the outcome is as follows.

- **Running with the defaults is fine.** For example, the DB password resolves to the same default value on both the api side and the db_postgres side, so they stay consistent.
- **Customizations written in the root `.env` or in per-service `*.env` files do not take effect for keys that exist in `.defaults`.** Examples: `SECRET_KEY`, public URLs (`CONSOLE_API_URL`, etc.), DB and Redis passwords, log level.
- **Workaround:** Pass the values you want to change as environment variables in the PowerShell session that runs `wslc-compose` (for example, `$env:SECRET_KEY = '...'`). Process environment variables take top precedence during expansion. Another option is to edit `.defaults` directly for distribution, but that requires managing the diff every time Dify is updated.
- Addendum (2026-12-06): Passing values through environment variables has two further caveats.
  - Whether a container needs to be recreated is determined from the contents of the env files themselves, so changing environment variables does not recreate existing containers (`--force-recreate` is required).
  - For a key whose `${KEY-default}` default contains `{...}` (`ENDPOINT_URL_TEMPLATE`), the closing `}` is misdetected, and one extra `}` is appended to the end of the value.
  - The setup guide describes a workaround for each.
- Note: Values referenced as `${...}` in the compose file itself, such as `EXPOSE_NGINX_PORT` and `COMPOSE_PROFILES`, are expanded from the root `.env` and are therefore applied correctly.

### 3.4 Mount count and limit

> **Addendum (2026-12-06):** This section was written assuming the limit still exists. A later investigation on real hardware ([wslc-mount-limit-investigation.md](wslc-mount-limit-investigation.md)) did not reproduce the limit error on wslc 3.0.5.0, even with 30 simultaneous and 50 cumulative mounts. Mounting 15 or more items into a single container has not been tested, but even nginx, which has the most mounts in Dify, has only 9, so there is no impact. The rest of this section is kept for reference in case the limit returns in a future version.

The `-v` options generated by the dry run are as follows.

| Service | Bind mounts | Named volumes |
| --- | --- | --- |
| redis | 1 | |
| init_permissions | 2 | |
| db_postgres | 1 | |
| plugin_daemon | 1 | |
| agent_ssrf_proxy | 3 | |
| api / api_websocket / worker | 1 each | |
| local_sandbox | | 2 |
| nginx | 9 | |
| sandbox | 2 | |
| ssrf_proxy | 3 | |
| weaviate | 1 | |
| **Total** | **26 (22 distinct source locations after removing duplicates)** | **2** |

If the limit counts "one mount per `-v` option" and "accumulates within a session," then in startup order (redis → init_permissions → db_postgres → plugin_daemon → agent_backend → agent_ssrf_proxy → api → api_websocket → local_sandbox → web → nginx → ...) the 15th mount is exceeded **when nginx starts**. wslc-compose skips a failed service and continues with the rest, but nginx is the only entry point to the Dify UI and API, so **Dify would not be usable from a browser**. If the limit is counted per shared folder, the impact would be smaller. Public information did not reveal which counting method is used, or whether the limit was relaxed in 3.0.5.0.

Possible countermeasures if the limit still applies (none verified):

- Reduce nginx's 9 mounts: consolidate the templates into a single directory, drop the certbot and SSL-related mounts, or use a custom image with the templates baked in.
- Consolidate the 3 files of ssrf_proxy / agent_ssrf_proxy into a single directory mount.
- Switch the DB, Redis and Weaviate data from bind mounts to named volumes. Whether named volumes count toward the limit also needs to be checked.
- Run `wsl --shutdown` before every startup. This is awkward as a hands-on procedure.

### 3.5 Other considerations

- **Image size and pre-pulling:** Pulling images such as `dify-api` and `dify-web` on the day itself puts load on the corporate network. Whether they can be distributed with `wslc save` / `wslc load` will be tested separately. According to MIGRATION.md, images are stored per session. [9]
- **Administrator privileges:** If participants mix elevated (Run as administrator) and non-elevated terminals, problems such as "the containers disappeared" or "the port is unavailable" will occur. The setup guide standardizes on non-elevated (standard user) privileges.
- **Local ports:** Ports are published only on the Windows loopback, so other PCs cannot access them. This is fine for hands-on use.
- **Non-standard profiles such as KnowledgeFS:** `expose`, `init` and `privileged` are ignored. Any deviation from the standard configuration needs to be re-checked.

## 4. Assessment and Next Tests

| Item | Assessment |
| --- | --- |
| Loading the configuration and building the startup plan | **Feasible** (confirmed with the real wslc on Windows) |
| Starting with the defaults | **Not yet confirmed, but likely.** The mount limit was not reproduced on 3.0.5.0 (Addendum (2026-12-06)) |
| Customization via `.env` | **Not feasible** (confirmed). Can be worked around by passing PowerShell environment variables or editing `.defaults` |
| As a means of internal distribution | On hold until Dify is actually started and the acceptance criteria are verified |

Next steps (these can be done on this PC before the acceptance criteria on the company PC):

1. In a non-elevated terminal, run `wsl --shutdown`, then actually start the standard Dify 1.20.0 configuration with `wslc-compose up -d`. Record whether a limit error occurs and, if so, in which service.
2. If the limit is hit, create an override file that consolidates the nginx and ssrf_proxy mounts using the countermeasures in 3.4, and try again.
3. Complete the initial setup at `http://localhost/install`, and get as far as installing a plugin and calling a model API.
4. After restarting Windows, check whether the services recover automatically with `restart: always`, or whether the data persists when `up -d` is re-run.

## Sources

[1] https://github.com/bacarndiaye/wslc-compose (README, 0.7.1 / commit b3978df)
[2] https://pypi.org/project/wslc-compose/0.7.1
[3] https://github.com/langgenius/dify/blob/1.20.0/docker/docker-compose.yaml
[4] https://github.com/langgenius/dify/blob/1.20.0/docker/README.md ("Understand which value takes effect")
[5] https://github.com/bacarndiaye/wslc-compose/blob/v0.7.1/src/wslc_compose/loader.py (`read_dotenv_lines`)
[6] https://github.com/microsoft/WSL/issues/40948
[7] https://github.com/microsoft/WSL/issues/40976
[8] https://blogs.windows.com/windowsdeveloper/2026/09/29/wsl-containers-now-generally-available/
[9] https://github.com/bacarndiaye/wslc-compose/blob/v0.7.1/docs/MIGRATION.md
