# Hands-on Investigation of the wslc Volume Mount Limit (15 Mounts)

- Date: 2026-12-06
- Target: WSL containers CLI `wslc` (WSL 3.0.5.0)
- Goal: Before starting Dify with `wslc-compose`, confirm whether the "about 15 mounts per session" limit still exists

---

## 1. Background

Dify's standard configuration (docker-compose) has **28 mounts** (26 shared folders/files and 2 volumes).

The wslc preview was reported to have a limit of about 15 mounts per session. If this limit is still in place, containers such as nginx, which serves as Dify's entry point, cannot start, and Dify cannot be opened in a browser.

### What public information confirms

| Source | Content |
|---|---|
| wslc-compose README (PyPI / GitHub, latest 0.7.1, published 2026-11-16) | Lists a limit of about 15 mounts per session as a "limitation of the current preview". The error is `Too many volumes have been mounted (limit: 15)` / `0x8007000e`. `wslc build` also mounts the build context, so it counts toward the limit. The workaround is resetting the session with `wsl --shutdown`. It says "Microsoft says it will fix this", but gives no source |
| microsoft/WSL issue #40948 (Compose support in WSLc) | Community comments say that `wslc build` also fails because of the limit of about 15, and that a stuck session does not recover unless WslService is restarted |
| Official Microsoft blog "WSLC Architecture deep dive" (2026-09-29) | Explains only how mounts work (a virtiofs share is created under `/mnt` inside the VM and bind-mounted into the container). Does not mention any limit on the number of mounts |
| WSL 3.0.5 release notes | No mention of the limit or `0x8007000e` |

**Public information alone was not enough to determine whether this limit had been relaxed in the GA release or in 3.0.x**, so I decided to verify it on a real machine.

---

## 2. Test Environment

- OS: Windows (PowerShell 5.x)
- WSL / wslc: 3.0.5.0
- Test image: `alpine:latest`
- Mount sources: folders and files under `C:\wslc-mnt-test\`

> Note: The output of `wsl --version` was not recorded this time. If you repost this in an issue or elsewhere, obtain it and add it.

---

## 3. Tests and Results

### Test 1: Mount 20 directories at the same time

Mounted one directory per container and started 20 containers one after another.

```powershell
mkdir C:\wslc-mnt-test -Force | Out-Null
for ($i = 1; $i -le 20; $i++) {
  mkdir "C:\wslc-mnt-test\d${i}" -Force | Out-Null
  wslc run -d --name "mt${i}" -v "C:\wslc-mnt-test\d${i}:/data" alpine sleep 600
  if ($LASTEXITCODE -ne 0) { "Failed at: ${i}"; break }
}
wslc container list
```

**Result: Success.** All 20 containers were `Up`, and no error occurred after passing the 15th mount.

### Test 2: After recreating, mount 30 at the same time (50 cumulative)

After deleting the containers from Test 1, mounted the next 30 in the same session.

- 20 directories (written to from inside the container)
- 10 single files (read from inside the container)

```powershell
for ($i = 1; $i -le 20; $i++) { wslc rm -f "mt${i}" 2>$null }

for ($i = 1; $i -le 30; $i++) {
  if ($i -le 20) {
    mkdir "C:\wslc-mnt-test\d${i}" -Force | Out-Null
    $src = "C:\wslc-mnt-test\d${i}"; $dst = "/data"
    $cmd = "echo ok${i} > /data/hello.txt; sleep 600"
  } else {
    Set-Content "C:\wslc-mnt-test\f${i}.conf" "conf${i}"
    $src = "C:\wslc-mnt-test\f${i}.conf"; $dst = "/etc/test.conf"
    $cmd = "cat /etc/test.conf; sleep 600"
  }
  wslc run -d --name "mt${i}" -v "${src}:${dst}" alpine sh -c $cmd | Out-Null
  if ($LASTEXITCODE -ne 0) { "Failed at: ${i}"; break }
}

(wslc container list | Select-String "mt\d+").Count
Get-Content C:\wslc-mnt-test\d20\hello.txt
wslc logs mt30
```

**Result: Everything as expected.**

| Check | Expected | Result |
|---|---|---|
| Number of running test containers | 30 | **30** |
| Write through a directory mount (container to Windows) | `ok20` | **ok20** |
| Read through a file mount (Windows to container) | `conf30` | **conf30** |

---

## 4. Conclusion

**With wslc in WSL 3.0.5.0, the "about 15 mounts per session" limit did not reproduce.**

- Mounting 30 at the same time (20 directories + 10 single files) succeeded. This exceeds the 28 mounts of Dify's standard configuration.
- Mounting 50 cumulatively (20 + 30) in the same session produced no limit error. Within this range, there was also no sign of the available slots shrinking with each recreation.
- For both directories and single files, content was correctly exchanged between Windows and the container.

The "limit of about 15" in the wslc-compose README is probably a statement from the preview period that has not been updated. **I conclude that the number of mounts is not an obstacle to starting Dify with wslc-compose.**

---

## 5. Untested Items and Caveats

- **Mounting 15 or more into a single container was not tested.** In these tests, every container had exactly one mount. Dify spreads its mounts across multiple containers, with only a few per container, so the impact is expected to be small.
- **Named volumes with the VHD driver (`wslc volume create --driver vhd`) were not tested.** It was not confirmed whether they count against the same quota as bind mounts.
- **Long-running operation was not tested.** Behavior after more than 50 cumulative recreations was not confirmed.
- No official Microsoft announcement or release note about relaxing the limit has been found. The behavior may change in future versions.

---

## 6. Cleanup

```powershell
for ($i = 1; $i -le 30; $i++) { wslc rm -f "mt${i}" 2>$null }
Remove-Item C:\wslc-mnt-test -Recurse -Force
```

---

## 7. Note: Writing `-v` in PowerShell

Writing `:` immediately after a variable, as in `-v "C:\path\d$_:/data"`, causes a parse error (because `$_:` is interpreted as a "drive-qualified variable", like `$env:`).

```
Variable reference is not valid. ':' was not followed by a valid variable name character.
```

Enclose variable names in `{}`, as in `${i}` / `${_}`.

---

## 8. References

- wslc-compose (PyPI): https://pypi.org/project/wslc-compose/
- microsoft/WSL issue #40948 Compose support in WSLc: https://github.com/microsoft/WSL/issues/40948
- WSLC Architecture deep dive (Microsoft Command Line Blog): https://devblogs.microsoft.com/commandline/wslc-architecture-deep-dive/
- WSL 3.0.5 release: https://github.com/microsoft/WSL/releases/tag/3.0.5
- Where to report wslc issues: https://github.com/microsoft/WSL/issues (an issue template for WSLC is available)
