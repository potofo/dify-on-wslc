# Dify on WSLC — Project Status

Updated: 2026-12-19

## Goal and current judgment

For internal Dify hands-on sessions, we want to reduce the effort of preparing an Ubuntu and container environment for each participant, and reduce interruptions caused by the corporate proxy and endpoint security products.

- **Candidate for validation (leading):** Start Dify from PowerShell using the open-source tool `bacarndiaye/wslc-compose` (developed mainly by an individual developer). Participants do not need to install Ubuntu individually or set up Docker Desktop. These are not Windows-native containers; a supported WSL (3.0.5 or later) and `wslc.exe` are required. [1][2]
  - **On a personal test PC, we confirmed that Dify 1.20.0 starts and that basic usage works.** Following the setup guide, Dify started, and initial setup in the UI, a plugin (OpenRouter), a Japanese knowledge base (Elasticsearch + kuromoji), running a chat, and Hybrid Search all worked. For details, see the [execution report](../operations/Dify-1.20.0-wslc-compose-execution-report.md).
  - **Dify 1.21.0 update and wslc-compose 0.7.2 re-verification (2026-12-19):** Reviewed the `1.20.0..1.21.0` diff under `docker/`, added `worker_external_agents` (`external-agents` profile) to the override, and updated the setup guide, README, scripts, and figures for Dify 1.21.0 and wslc-compose 0.7.2. Verified `config`, `--dry-run up -d` (5 bind mounts, 16 containers, `VECTOR_STORE=elasticsearch-ja`, `1.21.0` / `0.6.17-local` images; 5 mounts also held with `external-agents` combined), `ps`, `up -d`, actual startup, and API health against local `dify/` tag `1.21.0` with wslc-compose 0.7.2 on the personal test PC.
  - It is not fully equivalent to Docker Compose. The differences are absorbed by the override file and the setup guide (see "Verified scope" below).
- **Alternative distribution approach:** Distribute internally a WSL distribution with Docker Engine and Dify already set up, and import it with `wsl --import`. This also assumes WSL is permitted. Not yet validated. [9]
- **Next input for the decision:** Whether the same procedure works on a company PC (Cisco SSE environment). The corporate proxy's authentication method and TLS inspection are the biggest unknowns.

## Deliverables

| Document | Contents |
| --- | --- |
| [Setup guide](../operations/Dify-wslc-compose-setup-guide.md) | Prerequisite software (WSL 3.0.5+, git, uv), installation and operation with `wslc compose` (for Dify 1.21.0), and appendices (configuration changes, corporate network measures, helper scripts). It can also be executed by an autonomous AI agent |
| [Override file](../operations/dify-wslc/docker-compose.override.yaml) | Adds wslc-specific adjustments and corporate-environment measures without modifying Dify's files |
| [Verification report](../operations/Dify-1.20.0-wslc-compose-verification-report.md) | Dry-run verification of every chapter of the setup guide |
| [Execution report](../operations/Dify-1.20.0-wslc-compose-execution-report.md) | Actual startup on the test PC and functional checks performed in the UI by a user |
| [wslc-compose investigation](wslc-compose-support-and-dify-1.20.0-feasibility.md) / [Mount limit investigation](wslc-mount-limit-investigation.md) | Supported scope and limitations of wslc-compose, and a hands-on investigation of the mount limit |

## Verified scope (personal test PC, 2026-12-06)

Test PC: Windows 11 Pro 26300, WSL / wslc 3.0.5.0, wslc-compose 0.7.1, no corporate proxy, no Cisco Secure Client.

| Item | Result |
| --- | --- |
| Startup | `wslc compose up -d` started 15 containers (about 24 minutes the first time, mostly pulling about 9 GB of images). api, the DB, Elasticsearch and others were healthy |
| UI and initial setup | An administrator could be created at `http://localhost/install`. For the first 1 to 2 minutes after startup, the UI may time out or the API may return 502 |
| Plugins and models | Installing the OpenRouter plugin, registering an embedding model, and running a chatflow (knowledge retrieval -> LLM -> answer) succeeded |
| Japanese knowledge base | Changed the vector store to `elasticsearch-ja`. kuromoji split Japanese text into words, and the knowledge index was configured with the Japanese analyzer. Hybrid Search worked in Retrieval Test |
| Data persistence | Accounts, knowledge bases, apps and run history were retained after `stop` / `start`, `down` / `up -d`, and a rebuild performed by a user (data is stored in named volumes on the VM's virtual disk) |
| Backup | Data could be extracted with `pg_dump` and `wslc cp` |
| Mount limit | The limit of about 15 mounts did not reproduce on wslc 3.0.5.0 (30 concurrent, 50 cumulative). The override reduces Windows folder mounts from 26 to 5 |
| Execution by an AI agent | An AI agent (Claude Code) ran the commands in the setup guide and completed installation and startup |
| Time required | See "Estimated time required" below |

### Estimated time required

Estimates based on measurements on the test PC. Details are in the setup guide's "Estimated time required" section and in "9. Time required (measured)" of the [execution report](../operations/Dify-1.20.0-wslc-compose-execution-report.md).

| Scenario | Time required | Breakdown and basis |
| --- | --- | --- |
| First-time installation (1 person) | **About 1 hour 30 minutes** | About 60 minutes of hands-on work (reading the setup guide, installing tools, configuration, initial setup in the UI) and about 30 minutes of waiting |
| Of which: first startup | About 25 minutes | Measured at about 24 minutes (1,439 seconds). Most of it is pulling images (about 9 GB in total), which varies greatly with network speed |
| Of which: initial setup in the UI | About 20 to 30 minutes | About 20 minutes for the user who performed it (create administrator -> register plugin and model -> create knowledge base -> run chat) |
| Second and later startups | A few minutes to about 4 minutes + 1 to 2 minutes until the UI responds | `up -d` after `down` measured at about 3 minutes 40 seconds |

**Impact on hands-on session planning:** Most of the time goes to pulling images and initial setup in the UI. If images are pulled on the day, all participants will pull about 9 GB at the same time, which increases load on the corporate network and waiting time. Plan on distributing images in advance or having participants complete installation beforehand (see "Image distribution" under "Risks that affect the adoption decision").

### Differences between wslc-compose and Dify that were absorbed (handled by the override and setup guide)

- **Some keys are not taken from `.env`:** wslc-compose 0.7.2 (like 0.7.1) does not expand `${KEY-default}` in `envs/**/*.defaults` from `.env`. For `VECTOR_STORE`, the SSRF allowlist, `PIP_MIRROR_URL` and others, the override passes the `.env` values through `environment`. Ports and URLs are passed as PowerShell environment variables.
- **`wslc compose` does not work with the default PATH:** Because the real `wslc.exe` is found first, PATH is adjusted in the PowerShell profile.
- **Elasticsearch:** The VM's `vm.max_map_count` is 65530 and cannot be changed, so `node.store.allow_mmap=false` is set.
- **Automatic recovery after a Windows restart:** Designed so that `restart: always` takes effect on wslc 3.0.5 or later (not yet confirmed with an actual restart).

### Measures added for the corporate environment (on the test PC, only the mechanism was confirmed)

- **Fixed network address range:** To avoid conflicts in environments where Cisco Secure Client routes `172.16.0.0/12` to the corporate network, Dify's networks are fixed to `10.250.0.0/24` and onward.
- **Route plugin_daemon traffic through ssrf_proxy:** In Dify 1.20.0, plugin_daemon did not use the SSRF proxy and communicated with external hosts directly (confirmed in the source and on the actual system). `HTTP(S)_PROXY` is set so that SSRF protection and the allowlist apply.
- **Disable automatic PyPI mirror selection:** By default, plugin_daemon connects to Chinese PyPI mirrors (aliyun, Tsinghua University) on every startup and, if they are faster, downloads plugin dependency packages from there. Connections to the mirrors were also observed during the actual startup, so `PIP_MIRROR_AUTO_DETECT=false` is set to pin the source to pypi.org.
- **Chained proxy:** When the corporate proxy is specified in `.env`, ssrf_proxy forwards to the corporate proxy (to reach Azure OpenAI / Microsoft Foundry on the intranet). A Squid instance acting as the corporate proxy was set up, and the relay was confirmed to work.

## Risks that affect the adoption decision (unconfirmed)

- **Corporate proxy authentication method:** Squid can pass only Basic authentication to the corporate proxy. If NTLM / Kerberos is required, the chained-proxy approach cannot be used.
- **TLS inspection:** If Cisco SSE or the corporate proxy decrypts TLS, each container needs the corporate root CA certificate (not yet supported).
- **Image distribution:** The images total about 9 GB. Pulling them from external registries on the day takes time (about 24 minutes on the test PC) and loads the corporate network. Advance distribution with `wslc save` / `wslc load` or similar has not been validated. Elasticsearch downloads the Japanese analysis plugin from the internet every time its container is created.
- **Company PC build and policies:** The WSL version, whether `wslc` can be used, and the execution policy (whether it is restricted by Group Policy).
- **Maintenance of wslc-compose:** An open-source project driven mainly by an individual developer, still in the development stage below version 1.0 (0.x series). Re-validated with 0.7.2, the latest version as of December 19, 2026, and the setup guide pins this version (0.7.1 → 0.7.2 fixes `extra_hosts: host-gateway` to target the Windows host via `host.wslc.internal`). Microsoft's official `wslc compose` is under development, with no release date announced. [1]

## Next step: acceptance criteria on one company PC

Setup guide: [operations/Dify-wslc-compose-setup-guide.md](../operations/Dify-wslc-compose-setup-guide.md). Details of the items to check on a company PC are in chapter 5 of the [verification report](../operations/Dify-1.20.0-wslc-compose-verification-report.md) and in Appendix G-6 of the setup guide.

| Acceptance criterion | Test PC | Company PC |
| --- | --- | --- |
| With approval from the IT department, record the WSL and `wslc.exe` versions, and start Dify with the same standard user privileges as participants | ✅ (WSL 3.0.5.0, non-elevated) | Not yet |
| Try an internal distribution method for the required container images, and start without downloading from external registries on the day | Not yet (pulled from external registries) | Not yet |
| Initialization, mounts and inter-service communication work, and Dify is accessible from a browser on the Windows side | ✅ | Not yet |
| With the standard corporate network settings, complete one exercise that uses the required plugins and model APIs | ✅ (no corporate network; via OpenRouter) | Not yet (Cisco SSE, corporate proxy, intranet Azure OpenAI) |
| After a Windows restart, restart Dify with the same user privileges, and previously created workflows and DB data are retained | Partial (confirmed that data is retained after rebuilding containers; Windows restart not yet performed) | Not yet |

If all of the above pass on a company PC, the WSLC version becomes a distribution candidate. If the corporate proxy's authentication method or TLS inspection blocks progress, either discuss exception settings with the network administrators or consider the WSL image approach bundling Docker Engine and Dify. Neither approach can be used on machines where WSL itself is not permitted.

## Sources

[1] https://github.com/bacarndiaye/wslc-compose
[2] https://pypi.org/project/wslc-compose/0.7.2
[6] https://github.com/langgenius/dify/blob/1.20.0/docker/docker-compose.yaml
[7] https://github.com/langgenius/dify/blob/1.21.0/docker/docker-compose.yaml
[9] https://learn.microsoft.com/windows/wsl/use-custom-distro
