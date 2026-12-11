**Team:**
- Nour Imene KHELLOUFI
- Soundes Hiba KORICHI
- Amir El Charif MOHAMMEDI
- Ahmed Ryad BENMECHRI

Image used in this lab (built by the run on `main` after the attestation PR was merged):
`IMG=ghcr.io/nourkh2245/devops-lab:9aa5d877979b2df21b32acbaa1f9017b224fc3ba`
digest `sha256:bdf5564ba6740ae09869db9ad106646e707263d71c6f65d2eeca3ebe1a7290a5`

## Exercise 1

![sbom](screenshots/lab6/01-sbom.png)

(a) The three numbers:

| Command | Result |
| ------- | ------ |
| `jq '.packages \| length' sbom.spdx.json` | **126** (syft says 125 packages, the SPDX file also counts the image itself as a package) |
| by type | **87 deb**, **25 python**, **13 binary** |
| `grep -cvE '^\s*(#\|$)' requirements.txt` | **7** declared |

(b) We declared 7 packages but the SBOM finds 126.
- **Python packages (25):** our 7 direct dependencies pull their own dependencies with them (transitive dependencies): for example `starlette`, `pydantic`, `pydantic-core`, `anyio`, `h11`, `click` come with fastapi and uvicorn, and `urllib3`, `idna`, `certifi`, `charset-normalizer` come with requests. There is also `pip` itself, which is in the base image, and `ctf-scoreboard`, our own package installed with `pip install .`.
- **Operating-system packages (87 deb):** everything that comes with the Debian base image of `python:3.12-slim`: `libc6`, `openssl`, `libssl3t64`, `zlib1g`, `bash`, `passwd`... We never wrote them anywhere, they come with `FROM`.
- **Binaries (13):** files that syft recognises by looking inside them, not from a package manager: the Python interpreter itself (1) and 12 small "Simple Launcher" executables that are shipped inside pip.

(c) `pip-audit -r requirements.txt` only sees the **Python** group: it resolves the requirements (so it also sees the transitive Python packages), but it never looks at the Debian packages or the binaries of the image. That is why lab sheet 3 found problems in `zlib1g` that pip-audit could not see.

## Exercise 2

![grype_counts](screenshots/lab6/02-grype-counts.png)
![grype_gate](screenshots/lab6/02-grype-gate.png)

(a) With `--only-fixed`, Grype found 84 matches. **0 critical** and **31 high** lines. Many lines are the same CVE in several packages (one OpenSSL CVE appears 3 times: `openssl`, `libssl3t64`, `openssl-provider-legacy`), so it is **11 different high CVEs**: 9 in OpenSSL 3.5.9 and 2 in glibc (`libc6`, `libc-bin`). `--fail-on high` stops with `exit=2`.
In lab sheet 3, Trivy found **2 high, 0 critical**, both in `zlib1g`. Grype does not show the zlib ones anymore and shows the OpenSSL and glibc ones instead. Both scanners agree that there is no critical.

(b) The two scans are not on the same day and not with the same database: each tool has its own vulnerability database (Trivy uses its own DB, Grype uses the Anchore DB) built from different sources and updated at different times, and they match packages to advisories in different ways (Grype counts one line per package, Trivy groups differently; Grype also checks the Python interpreter that syft found as a binary). Here the image is also newer: the base image was rebuilt since lab 3, so `zlib1g` is now the fixed version (`deb13u1`) and new OpenSSL advisories were published.

(c) The SBOM is the list of what is inside the image at the time of the build. When a new advisory comes out months later, we can just run `grype sbom:./sbom.spdx.json` again with the new database and know in seconds if we are affected, without pulling or rebuilding the image (and even if the image is not in the registry anymore). We can also search the SBOMs of all our releases for the vulnerable package and version.

## Exercise 3

![attestation](screenshots/lab6/03-attestation.png)

(a) The verification succeeded (`exit=0`) for our image and failed for `nginx:latest` (`exit=1`, HTTP 404: no attestation for that digest in our repository). The attestation proves that the image with digest `sha256:bdf5564b…`:
- was built in the repository `NourKH2245/DevOps-Lab`,
- by the workflow `.github/workflows/ci.yml` on `refs/heads/main`, triggered by a `push`,
- from commit `9aa5d877979b2df21b32acbaa1f9017b224fc3ba`,
- in a specific run (run 48847558091) on a GitHub-hosted runner,
- and that the signature comes from the GitHub OIDC issuer `https://token.actions.githubusercontent.com` (SLSA provenance v1).

So it proves **where, how and from which source** the image was built, and that nobody changed it after the build (the digest matches).

(b) It does **not** prove that the image is good or safe: the code at that commit can still have bugs or vulnerabilities (Exercise 2 shows 11 high CVEs in this attested image), or even malicious code that someone merged. It proves the origin, not the quality.

(c) With `id-token: write`, the job can ask GitHub for a short-lived OIDC token that says "I am the workflow ci.yml of NourKH2245/DevOps-Lab, run X, commit Y". `actions/attest` sends this token to Sigstore, which gives back a certificate that is valid only a few minutes and is bound to this identity. The attestation is signed with a key that exists only during the run and is then thrown away. To verify, `gh attestation verify` checks the identity in the certificate (repository, workflow), not a key. So there is no long-lived private key to store in a secret, to rotate, or to leak.

## Exercise 4

![digest_deploy](screenshots/lab6/04-digest-deploy.png)

(a) A tag is only a name that points to an image, and anyone who can push to the package can move it: a teammate, our CI token, or an attacker who steals a token can push a different image with the same `:sha` tag, and the cluster would run it at the next pull without any change in Git. A digest is the hash of the image content, so **nobody** can change what it points to: if one byte changes, the digest changes. With the digest, the cluster runs exactly the image we scanned and attested. After the change, `/version` returns `"commit":"9aa5d877979b2df21b32acbaa1f9017b224fc3ba"`.

(b) We can write the tag and the digest together: `image: ghcr.io/nourkh2245/devops-lab:9aa5d87…@sha256:bdf5564b…`. Kubernetes uses the digest and ignores the tag, but a person can read the commit. We also keep the commit in the commit message, and a tool (Renovate, Argo CD Image Updater) can update the digest and write which tag it belongs to.

## Exercise 5

![dora](screenshots/lab6/05-dora.png)

(a) The four DORA numbers:

| Metric | Our number | Where it comes from | Assumption |
| ------ | ---------- | ------------------- | ---------- |
| Deployment frequency | **6 `deploy:` commits in 6 days** (12-06 to 12-11), 8 if we count the 2 reverts. About 1 per day, but only on 3 days (4 on 12-08) | `git log origin/deploy --grep='^deploy:' ... \| uniq -c` | Every commit pushed on `deploy` is one deployment, because Argo CD syncs it automatically, and our kind cluster is "production". |
| Lead time for changes | **About 11 minutes** for the attestation change: commit 19:26:48 → PR merged 19:27:56 → image built 19:29:15 → `deploy:` commit 19:37:33 → new pods 19:37:41 | `git log` dates, `gh run list`, creation time of the new ReplicaSet | The change is "in production" when the new ReplicaSet starts. Only one change, so it is one sample. Most of the time was the manual step (copying the digest). |
| Change failure rate | **2 / 6 = 33 %** | the two `deploy: inject 20% errors` commits were each followed by a `Revert` | A change that is reverted is a failed change. The canary is not counted because it was stopped before it got all the traffic (with it, 3 / 6 = 50 %). CI on `main` was 12/12 success, but that is a build result, not a production failure. |
| Time to restore | **8 min 43 s** (12-06: 10:47:34 → 10:56:17) and **32 s** (12-08: 16:53:54 → 16:54:26) | `git log ... \| grep -E 'deploy:\|Revert'` | The incident starts when the bad commit is pushed and ends when the revert is pushed (plus a few seconds for Argo CD). |

(b) **Change failure rate and time to restore** cannot be measured honestly from this history. The failures were done on purpose: we knew they were bad and we reverted them as soon as we finished measuring, so the times say how fast we typed, not how fast we detect and repair a real problem. Git also only has commit times: it does not say when users started to get errors, when someone noticed, or when the service was really back. Lead time has only one sample. To measure them we should have recorded the incidents (start, detection, end) from monitoring, for example an alert on the error ratio of `/scoreboard` (the Prometheus rule of lab sheet 5) with its firing and resolved times, plus the Argo CD sync history with the time of each deployment.

(c) Two ways to deploy more often and make the software worse:
1. Remove the safety gates to go faster: skip tests, the `pip-audit` / `grype --fail-on high` checks, the review of the pull request or the canary. More deployments, but more bugs and vulnerabilities reach production (and the change failure rate goes up).
2. Cut work into tiny or meaningless deployments, or count reverts and hotfixes as deployments: the number goes up but no more value is delivered, and a lot of "fix the fix" deployments usually means the quality is going down.
