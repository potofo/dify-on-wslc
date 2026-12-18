![Dify 1.20.0 x wslc compose: starting Dify with wslc compose from PowerShell](images/dify-wslc-header.svg)

# Dify 1.20.0 wslc-compose Setup Guide: Execution Report

Date of execution: 2026-12-06
Target: [setup guide](Dify-wslc-compose-setup-guide.md) (1.20.0 revision at the time of execution)
Executed by: an AI agent (Claude Code). Following the guide's rules for "automated execution by an autonomous AI agent", commands were run in a non-elevated PowerShell.
Location: project folder `D:\Developments\dify-on-wslc` (`$env:DIFY_WSLC_HOME`)

## Conclusion

**Following the setup guide as written, Dify 1.20.0 was successfully started on wslc.** All 15 containers were running, and the following was confirmed:

- The API and the web UI respond (`/install` returns 200)
- Japanese morphological analysis (kuromoji) works in Elasticsearch
- The vector store used by api and worker is `elasticsearch-ja`
- The network subnet is pinned to `10.250.0.0/24`
- plugin_daemon traffic goes through ssrf_proxy
- Backups can be extracted
- Data persists across `stop` / `start` and `down` / `up -d`

During the run, 5 gaps or defects were found in the setup guide and the override. All were fixed, and the behavior after the fixes was verified (see "3. Problems found and fixes").

The initial setup in the Dify web UI was not performed by the AI agent, because the guide designates it as an operation performed by a human.

**Afterwards, the user performed the initial setup and functional checks in the web UI and confirmed that Dify works (addendum).** Creating the administrator account, installing the OpenRouter plugin and registering models, creating a knowledge base (embedding and indexing into Elasticsearch), and creating and running a chatbot (knowledge retrieval -> LLM -> answer) were all completed. See "8. Functional check in the web UI by the user" for details.

## 1. Execution environment

| Item | Value |
| --- | --- |
| OS | Windows 11 Pro 10.0.26300 |
| WSL / wslc | 3.0.5.0 |
| wslc-compose | 0.7.1 (previously installed with pipx; see #1 in "3.") |
| uv / git | 0.11.11 / 2.43.0 |
| PowerShell | 7.7.0 (the AI agent's shell) |
| Free disk space | C: 94 GB, D: 280 GB (before execution) |
| VM memory / CPU | 25 GiB / 16 cores |
| Network | No corporate proxy, no Cisco Secure Client |

## 2. Results by chapter

| Chapter | Result | Details |
| --- | --- | --- |
| 1-1 Check prerequisites | ✅ | Non-elevated (the check command returned `False`). WSL 3.0.5.0, git 2.43.0. Ports 80 / 443 / 5003 / 9200 were free |
| 1-2 Register the project folder | ✅ | Registered `DIFY_WSLC_HOME=D:\Developments\dify-on-wslc` both in the current shell and as a user environment variable. `Test-Path` -> `True` |
| 2-1 uv and wslc-compose | ⚠️ -> fixed | uv was already installed (0.11.11), so `winget install` was skipped. `uv tool install "wslc-compose==0.7.1"` stopped with `error: Executables already exist: wslc-compose.exe, wslc.exe` (because 0.7.1 had previously been installed with pipx). Since it was the same version, the pipx installation was used without overwriting it. `wslc-compose version` -> `wslc 3.0.5.0` / `wslc-compose 0.7.1`. Added guidance for this case to the guide |
| 2-2 Execution policy | ✅ | Set CurrentUser to `RemoteSigned` (both PowerShell 7 and 5.1). Because the AI agent's shell uses `Bypass` at process scope, a message said the setting "is overridden by a policy defined at a more specific scope", but the setting was applied |
| 2-3 Enable `wslc compose` | ✅ | Added 1 line to the PowerShell 7 profile (`Documents\PowerShell\Microsoft.PowerShell_profile.ps1`). In a newly started PowerShell, `wslc` pointed to the wrapper and `wslc compose version` worked |
| 3 Get Dify | ✅ | `git clone ... --branch 1.20.0` took about 23 seconds. `git describe --tags` -> `1.20.0` |
| 4-1 / 4-2 Place configuration files | ✅ | Copied the override and created `.env` (`COMPOSE_PROFILES=elasticsearch-ja,postgresql,collaboration`, a 64-character token, `VECTOR_STORE=elasticsearch-ja`, `COMPOSE_PROJECT_NAME=dify`). No files tracked by Dify were changed (`git status` showed only 2 files covered by `.gitignore`) |
| 4-3 Check the configuration | ✅ | `config` exited with code 0 (only the 3 known warnings). 5 mounts. `-e VECTOR_STORE=elasticsearch-ja` is passed to api |
| 5 Start | ✅ | `wslc compose up -d --wait-timeout 600` exited with code 0 in about 24 minutes (mostly image pulls, about 9 GB in total). 16 containers were created in dependency order. No errors and no services were skipped |
| 6 Functional check (containers) | ✅ | 15 containers running. `api` / `db_postgres` / `redis` / `elasticsearch` / `sandbox` / `local_sandbox` are healthy. `init_permissions` exited with code 0. `wslc network inspect dify_default` -> `"Subnet": "10.250.0.0/24"` |
| 6 Functional check (UI and API) | ⚠️ -> fixed | `/console/api/setup` -> 200 (`{"step":"not_started","setup_at":null}`). `http://localhost/` and `/install` timed out after 20 seconds right after startup (web was still getting ready). A little later, `/install` returned 200 (about 2.5 seconds) and `/` redirected to `/install` (307). Added a note to the guide |
| 6 Vector store | ✅ | `VECTOR_STORE=elasticsearch-ja` inside the api and worker containers |
| 6-2 kuromoji | ✅ | `bin/elasticsearch-plugin list` -> `analysis-icu`, `analysis-kuromoji` (downloaded from artifacts.elastic.co at startup). With `_analyze`, a Japanese sample sentence ("I attended an event held in Tokyo") was split into the words Tokyo / metropolis / held / event / attend (matches the example in the guide) |
| 7 Daily operations | ✅ | `logs -n`, `exec -T api python ...` (Python 3.13.18), and `wslc volume list` (8 named volumes) worked |
| 7 `stop` -> `start` | ✅ (`stop` exit code 1) | After `start`, 16 containers were running and the API returned 200. The DB migration revision (`f8b6e2c4a901`) was unchanged and data persisted. The cause of `stop` returning exit code 1 has not been identified (it was confirmed that `stop` on already-stopped containers returns 0, so that is not the reason) |
| 7 `down` -> `up -d` | ✅ | `down` exited with code 0 (about 4 min 20 s), and the 8 named volumes remained. `up -d` exited with code 0 (about 3 min 40 s). The migration revision was unchanged and kuromoji was reinstalled. However, right after `up -d` the API returned `502 Bad Gateway` while api was starting, and returned 200 about 1 minute later (added to the guide) |
| Appendix B Backup | ✅ | Using `pg_dump -Fc` -> `wslc cp`, a 547 KB dump was extracted (it starts with `PGDMP`, so the format is correct) |
| Appendix G-5 plugin_daemon | ✅ | Confirmed `HTTP_PROXY=http://ssrf_proxy:3128` and related variables inside the container. The ssrf_proxy log recorded `CONNECT` requests from plugin_daemon (10.250.0.5) to `pypi.org` and others, showing that traffic goes through ssrf_proxy |

## 3. Problems found and fixes

| # | Problem | Fix | Verification after the fix |
| --- | --- | --- | --- |
| 1 | **2-1:** If wslc-compose was previously installed with pipx or similar, `uv tool install` stops with `Executables already exist`. The guide did not cover this case | Added to 2-1 and Appendix E of the guide: if the existing version is 0.7.1 it can be used as is; if it is a different version, uninstall it or overwrite it with `--force` | — |
| 2 | **Chapter 6:** Right after startup, the UI may time out or the API may return 502. The guide did not mention this | Added a note to chapter 6 and 1 line to Appendix E (wait until `dify-api-1` becomes `(healthy)`) | — |
| 3 | **plugin_daemon connects to PyPI mirrors in China.** By default (`PIP_MIRROR_AUTO_DETECT=true`), dify-plugin-daemon 0.6.15 makes trial connections to `mirrors.aliyun.com` and `pypi.tuna.tsinghua.edu.cn` at every startup, and if one is more than 10% faster than the official pypi.org, it fetches plugin dependency packages from that mirror (confirmed in the source, `cmd/server/main.go`). Dify's configuration files do not include this setting. The ssrf_proxy log recorded connections to both mirrors (no mirror was selected this time) | At the user's instruction, added `PIP_MIRROR_AUTO_DETECT: ${PIP_MIRROR_AUTO_DETECT:-false}` to plugin_daemon in the override. Also made `PIP_MIRROR_URL` (for an internal mirror) pass through from `.env` (otherwise it is overridden by `.defaults` and has no effect). Documented in Appendix G-5 of the guide | Only plugin_daemon was recreated, with `PIP_MIRROR_AUTO_DETECT=false` inside the container. After recreation, there were no more connections to the mirrors and no trial connections to pypi.org |
| 4 | **plugin_daemon's in-cluster health checks are sent to ssrf_proxy and denied.** Right after plugin_daemon was recreated, health checks against the old node (such as `http://10.250.0.5:5002/health/check`) followed `HTTP_PROXY`, were sent to ssrf_proxy, and got `TCP_DENIED/403`. This is a side effect of the Appendix G-5 countermeasure (setting `HTTP_PROXY`) | Added `plugin_daemon,10.250.0.0/24,10.250.1.0/24` (the networks plugin_daemon belongs to) to `NO_PROXY` for plugin_daemon in the override. Also documented in Appendix G-5 of the guide | After recreation, 0 requests to ssrf_proxy (and no denials) over 90 seconds. The cluster has 1 node and the health check returns `"status":"ok"` |
| 5 | **dry-run output:** Even when containers are already running, `wslc compose --dry-run up -d` shows "Creating" for all containers. The actual `up -d` recreated only the ones with changes (plugin_daemon in this case) | Added this behavior to the "What enables automated execution" section of the guide | — |

The fixed override has been applied both to the original (`operations\dify-wslc\docker-compose.override.yaml`) and to the running environment (`dify\docker\`).

## 4. State after execution

**Containers (15 running)**

| Container | State |
| --- | --- |
| dify-api-1 / dify-db_postgres-1 / dify-redis-1 / elasticsearch / dify-sandbox-1 / dify-local_sandbox-1 | Running (healthy) |
| dify-api_websocket-1 / dify-worker-1 / dify-worker_beat-1 / dify-web-1 / dify-nginx-1 / dify-plugin_daemon-1 / dify-ssrf_proxy-1 / dify-agent_ssrf_proxy-1 / dify-agent_backend-1 | Running |
| dify-init_permissions-1 | Exited (exit code 0; normal) |

**Published ports (Windows localhost only):** 80, 443 (nginx), 5003 (plugin_daemon remote debugging), 9200 (Elasticsearch)

**Named volumes (8):** `dify_dify_db_postgres`, `dify_dify_redis`, `dify_dify_es01_data`, `dify_dify_app_storage`, `dify_dify_plugin_daemon`, `dify_dify_sandbox_dependencies`, `dify_dify_agent_local_sandbox_home`, `dify_dify_agent_local_sandbox_workspace`

**Images (about 9 GB in total):** dify-api 2.83 GB, dify-plugin-daemon 1.75 GB, elasticsearch 1.24 GB, dify-agent-backend 940 MB, dify-sandbox 585 MB, dify-agent-local-sandbox 540 MB, dify-web 445 MB, postgres 292 MB, ubuntu/squid 205 MB, nginx 163 MB, redis 28 MB, busybox 4 MB

**Changes made to the PC (by the guide's operations)**

| Change | Details | How to revert |
| --- | --- | --- |
| User environment variable | `DIFY_WSLC_HOME=D:\Developments\dify-on-wslc` | `[Environment]::SetEnvironmentVariable('DIFY_WSLC_HOME', $null, 'User')` |
| Execution policy | CurrentUser set to `RemoteSigned` (PowerShell 7 and 5.1) | `Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy Undefined` |
| PowerShell 7 profile | Added the line `$env:PATH = "$env:USERPROFILE\.local\bin;$env:PATH"` (file newly created) | Delete that line from the profile |
| Project folder | `dify\` (clone of Dify 1.20.0), `dify\docker\.env`, `dify\docker\docker-compose.override.yaml` | Run `wslc compose down -v`, then delete the `dify` folder |

`.env` contains the token for the Agent sandbox. Do not commit it to the repository (it is covered by Dify's `.gitignore`).

## 5. Remaining tasks for a human

These are tasks the guide designates as operations performed by a human. The AI agent did not perform them.

Checked items were performed by the user and verified by the AI agent from the state of the database and other components (see "8.").

- [x] Open `http://localhost/install` in a browser and create the Dify administrator account
- [x] In Settings -> Model Provider, register an embedding model (`openai/text-embedding-3-large` via OpenRouter). No rerank model registered
- [x] Install the plugin (`langgenius/openrouter:0.4.0`)
- [ ] Confirm from the logs that traffic during plugin installation went through ssrf_proxy (not confirmed because the logs were lost when the containers were later recreated; the route itself was confirmed by the test request in "8.")
- [x] Create a High Quality knowledge base and confirm that the Elasticsearch index settings include `kuromoji_tokenizer` (step 3 of 6-2 in the guide)
- [x] In Retrieval Test, set the retrieval method to Hybrid Search and try a Japanese query (performed by the user without saving the setting; see addendum 2 in "8."). The retrieval setting saved in the knowledge base remains Vector Search
- [ ] ~~Run a workflow that uses a code node (sandbox)~~ (out of scope this time, at the user's discretion; the sandbox container itself is healthy)
- [ ] Confirm automatic recovery after restarting Windows (`restart: always`)
- [ ] Verification on the corporate network (Cisco SSE environment) (chapter 5 of the [verification report](Dify-1.20.0-wslc-compose-verification-report.md))

## 6. How to stop and remove

Run from a non-elevated PowerShell in `D:\Developments\dify-on-wslc\dify\docker`.

```powershell
wslc compose stop        # Stop (data is kept). Resume with wslc compose start
wslc compose down        # Remove containers and networks (data is kept)
wslc compose down -v     # Remove everything, including data (cannot be undone)
```

## 7. Execution logs

The logs are saved in the scratchpad (they may be lost, e.g. when the PC restarts).

- First startup (`up -d`): `up.log`
- `down` -> `up -d`: `down-up.log`

## 8. Functional check in the web UI by the user (addendum)

After the AI agent started the environment, the user performed the initial setup and functional checks in a browser and reported that "it works". The AI agent verified the results by reading the state of the Dify database, Elasticsearch, and the containers. Only read operations were performed, and no personal information (such as email addresses) was displayed.

**Sequence of operations** (times in JST)

| Time | Operation | State confirmed |
| --- | --- | --- |
| 09:36 JST | Create the administrator account (`/install`) | `/console/api/setup` -> `{"step":"finished"}`. 1 account, 1 workspace |
| 09:38 JST | Install the plugin | `langgenius/openrouter:0.4.0` |
| 09:41 JST | Register the model provider | OpenRouter credentials registered |
| 09:45 - 09:47 JST | Create the knowledge base and ingest | 1 knowledge base (Index Method: High Quality, embedding: `openai/text-embedding-3-large`). 1 document `completed`, 193 chunks |
| 09:53 - 09:55 JST | Create and run a chatbot (chatflow) | 2 apps (`advanced-chat`). 1 workflow run `succeeded`. Executed nodes: Start -> Knowledge Retrieval -> LLM -> Answer (all `succeeded`). 1 message |
| 09:58 JST | Recreation of all containers | 15 containers were recreated (creation time equals start time). This was not done by the AI agent, so it is presumably an `up -d` or similar by the user. All of the data above remained after the recreation |

**Findings from this check**

- **The end-to-end pipeline works:** The flow from knowledge retrieval to the LLM to the answer succeeded. This means the following actually work:
  - plugin_daemon called an external API through the plugin (OpenRouter)
  - Embedding vectors and text were indexed into Elasticsearch (`elasticsearch-ja`) and could be searched
- **kuromoji is in use:** The settings of the Elasticsearch index (`vector_index_..._node`) included `kuromoji_tokenizer`. This means Dify created the index with the Japanese analyzer (`ja_analyzer`).
- **Data persists after recreation:** After the recreation at 09:58 JST, the account, plugin, credentials, knowledge base, apps, and run history all remained. This confirmed, with real usage data, that data stored in named volumes is preserved.
- **plugin_daemon traffic route:** Because the recreation cleared the ssrf_proxy log, no record of the installation remains. Therefore, a test request was sent from the plugin_daemon container to `https://openrouter.ai`. ssrf_proxy recorded `10.250.0.5 TCP_TUNNEL/200 CONNECT openrouter.ai:443`, confirming that plugin traffic is routed through ssrf_proxy.

**Not yet confirmed**

- The retrieval setting saved in the knowledge base remains Vector Search (`semantic_search`). Hybrid Search was tried in Retrieval Test (without saving) and confirmed to work (addendum 2).
- Workflows that use a code node (sandbox) will not be checked this time, at the user's discretion.

**Addendum 2 (report from the user and check of the environment's records)**

The user reported: "The plugin installed, and hybrid search worked too. I will skip checking the code node for now."

- **Plugin installation:** Completion already confirmed (`langgenius/openrouter:0.4.0`, 09:38 JST).
- **Code node:** Excluded from this check at the user's discretion.
- **Hybrid Search:** On the Retrieval Test screen, the user changed the retrieval method to Hybrid Search (without saving the setting), tried a Japanese query, and got results.
  - Dify's records contained 1 retrieval test at 09:48 JST (`source=hit_testing`). Because an unsaved retrieval method is not recorded by design, the records cannot show whether it was hybrid. The user's report was taken as authoritative.
  - The retrieval setting saved in the knowledge base remains Vector Search (`semantic_search`). The chatflow's Knowledge Retrieval node also remains at Weighted Score settings of vector 1.0 / keyword 0. To use Hybrid Search in chat as well, change and save either of these.
  - In addition, the AI agent queried Elasticsearch directly and confirmed that the full-text search part of Hybrid Search works with kuromoji (document contents were not displayed).

| Item checked | Result |
| --- | --- |
| Analyzer of the text field (`page_content`) in the knowledge base index | `ja_analyzer` (Dify's Japanese analyzer, which uses kuromoji) |
| Interpretation of a full-text search query (`_validate/query?explain`) | A Japanese sample sentence ("I attended an event held in Tokyo") was expanded into `page_content:` term queries for the words Tokyo / metropolis / held / event / attend (split into words by kuromoji, with particles and similar words removed) |

## 9. Time required (measured)

The "estimated time required" in the guide was based on these measurements. Because the AI agent spends almost no time reading and typing commands, refer to the guide's estimates for the time a human needs.

**Execution by the AI agent (command execution time)**

| Step | Measured | Notes |
| --- | --- | --- |
| Chapter 1 Check prerequisites and register the folder | A few seconds | |
| 2-1 `uv tool install "wslc-compose==0.7.1"` | Less than 1 second (stopped due to conflict with existing files) | In the verification (isolated environment), about 6 seconds including fetching Python |
| Chapter 3 `git clone` | About 23 seconds | About 190 MB |
| 4-3 `config` / dry-run | A few seconds | |
| Chapter 5 First `wslc compose up -d` | **About 24 minutes (1,439 seconds)** | Mostly pulling images (about 9 GB in total). Includes creating 16 containers and waiting on dependencies |
| Chapter 6 Until the UI responds | About 1 - 2 minutes after `up -d` finishes | `/install` timed out right after startup |
| Chapter 7 `stop` -> `start` -> check API response | About 6 minutes (372 seconds) | Includes a 60-second wait for the response |
| Chapter 7 `down` | About 4 min 20 s (258 seconds) | Removing 16 containers and 4 networks |
| Chapter 7 `up -d` after `down` | About 3 min 40 s (about 222 seconds) | Images already pulled. Includes re-downloading the Elasticsearch plugins. After it finished, about 1 minute until api started accepting requests |
| Applying the Appendix G-5 configuration change (recreating only plugin_daemon) | Less than 1 minute | `wslc compose up -d` recreated only the containers with changes |

**Operations in the web UI by the user (times in JST)**

| Operation | Time | Duration |
| --- | --- | --- |
| Create administrator account -> install plugin -> register model | 09:36 -> 09:41 JST | About 5 minutes |
| Create knowledge base and ingest (1 document, 193 chunks) | 09:45:22 -> 09:47:24 JST | About 2 minutes (ingestion processing time) |
| Retrieval Test | 09:48 JST | — |
| Create and run chatflow | 09:53 -> 09:55 JST | About 2 minutes |
| **From creating the administrator to running the chat** | 09:36 -> 09:55 JST | **About 20 minutes** |
