# CI failures — 2026-12-22 (b)

## Run 51004232842 — "ReelMix 1.4.0 helper"

- Repo: Tyty97299/reelmix
- Branch: v1.4.0 (commit bbd7123) -> pushing to main
- Run: https://github.com/Tyty97299/reelmix/actions/runs/51004232842
- Failed at: 2026-12-22 07:51:03 UTC
- Workflow: ReelMix 1.4.0 helper (push), job "run" id 157464413422
- Failed job step: "Apply the patch and push to main" (step 3)

### What failed

`python3 Tools/_apply_patch.py` applied the patch fine ("Media Pics delta 11 applied").
The next push was rejected:

```
! [remote rejected] HEAD -> v1.4.0 (refusing to allow a GitHub App to create or update workflow `.github/workflows/build-ipa.yml` without `workflows` permission)
error: failed to push some refs to 'https://github.com/Tyty97299/reelmix'
```

Media Pics delta 11 changes `.github/workflows/build-ipa.yml` (retry on runner disconnect, add a test timeout, longer unit job limit). The job's `GITHUB_TOKEN` has only `contents: write` and `metadata: read`, so GitHub rejects any push that touches a workflow file. This is the same cause as run 50967237182.

### How to fix

1. Stop sending workflow edits through Actions. Commit `.github/workflows/*` from a normal authenticated session: the Freebuff Code chat's git credentials, or the GitHub integration web flow (editing the file through the API works when the token has `Workflows` write scope).
2. Merge workflow changes first, then send only the non-workflow delta through the helper job.
3. Alternative: give the workflow job a fine-grained PAT with the `Workflows` permission (repo secret), and use that token for the push step.

### Note

Nothing was pushed. `main` and `v1.4.0` are unchanged by this run, so delta 11 still needs to be applied.
