# CI failures - 2026-12-22

Side log for the day. Entries also belong in `docs/CI-FAILURES.md`; this file is used when that file is being edited by another job at the same time, so no entry is lost.

## 2026-12-22 03:54 UTC - "ReelMix 1.4.0 helper" - run 50967237182 - branch v1.4.0 (2231c74)

- Workflow: `ReelMix 1.4.0 helper` (event: push)
- Job: `run`, job id 157343709202, failed step 3 "Apply the patch and push to main"
- Result: failure, exit code 1, run took 14.0 s
- Log: https://github.com/Tyty97299/reelmix/actions/runs/50967237182

### What failed

`python3 Tools/_apply_patch.py` runs `git apply --check /tmp/mediapics-delta8.patch` and the patch does not apply:

```
error: patch failed: docs/BUILD-LOG.md:38
error: docs/BUILD-LOG.md: patch does not apply
subprocess.CalledProcessError: Command '['git', 'apply', '--check', '/tmp/mediapics-delta8.patch']' returned non-zero exit status 1.
```

The job stopped before it committed or pushed anything, so `main` and `v1.4.0` were not changed by this run. The job's message was `Media Pics 1.0.0 tests: fix gate scroll, trim albums shard, widen layout states`.

### Why

The patch was cut against an older `docs/BUILD-LOG.md` (it expects the file to have more than 38 lines of the old text). The build log on `v1.4.0` has changed since the patch was made, so the context lines no longer match. This is the known helper style of failure: a pre-built patch plus a moving build log.

### How to fix

1. Do not rebase the old patch by hand. Build the change on the current branch tip instead: check out `v1.4.0` and make the edits there.
2. Keep `docs/BUILD-LOG.md` out of hand-made patches. Have the helper append its own log line at the end of the file instead of patching a fixed line range.
3. When a patch must be used, create it with `git diff` from the exact commit the workflow checks out (`2231c74` here), and add `git apply --3way` so a shifted context can still apply.
4. Add a guard in `Tools/_apply_patch.py`: on `--check` failure, print the patch and the current file head, then exit non-zero with a clear message, so the next run is diagnosable from one log read.
