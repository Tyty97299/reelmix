# CI failures - 2026-12-22g (runs 51179689617 and 51180010333)

## 2026-12-22 - branch v1.0.1-release, workflow "Apply v1.0.1 patch"

### Run 51179689617 (commit 4d17ef6, finished 21:54:25 UTC)

- Failed job: `apply` (job 158070636383). Failed step: "Apply the patch and push".
- Error: `cat: Tools/v101_patch_3.b64: No such file or directory` and `cat: Tools/v101_patch_4.b64: No such file or directory`, then `Process completed with exit code 2`.
- Cause: the patch was split into `Tools/v101_patch_1.b64` through `Tools/v101_patch_4.b64`, but only parts 1 and 2 were committed. The step joins all four before decoding, so it stops at the missing parts.
- Fix: commit every part before running the workflow, and make the step join only parts that exist, for example `cat Tools/v101_patch_*.b64 | sort -V`.

### Run 51180010333 (commit 5c801fe, finished 21:56:00 UTC)

- Failed job: `apply` (job 158071752948). Failed step: "Apply the patch and push".
- Error: `_lzma.LZMAError: Corrupt input data` while decompressing the joined base64 payload, then `Process completed with exit code 1`.
- Cause: all four parts were present this time, but the joined base64 does not decode back to the original lzma payload. The parts were split or re-committed inconsistently (wrong order, a copy that wrapped or dropped characters, or parts from two different builds of the patch).
- Fix: keep the patch as one file instead of splitting base64 by hand. Put the real archive in the repo (`Tools/v101.patch.xz`) and decode it with `unxz` / `tar -xf`, or split a binary with `split -b` and join with `cat` in the same order. Before decompressing, check the joined payload against a recorded SHA-256 with `sha256sum -c`, and re-generate every part from the same source file.

_Logged automatically from the GitHub email notices; both emails were then deleted._
