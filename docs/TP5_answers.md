**Team:**
- Nour Imene KHELLOUFI
- Soundes Hiba KORICHI
- Amir El Charif MOHAMMEDI
- Ahmed Ryad BENMECHRI

## Exercise 1

![argocd_synced](screenshots/lab5/01-argocd-synced.png)

(a) In which direction does the connection go?
From the cluster to GitHub. Argo CD runs inside the cluster and pulls the `deploy` branch over HTTPS (every 3 minutes, or when we ask with `refresh`). Nothing on the internet connects into the cluster, which is why a cluster with no public address still deploys what we push.

(b) Compare the credentials.

| Method | Credentials needed |
| ------ | ------------------ |
| GitHub Actions runs `kubectl apply` (push) | A kubeconfig with write access to the cluster, stored as a GitHub secret. The API server must also be reachable from GitHub's runners. |
| Argo CD (pull) | Only read access to the repository. Our repository is public, so it needs no credential at all. The cluster credentials never leave the cluster. |

(c) Which method is the smaller target?
Argo CD (pull). There is no cluster credential stored outside the cluster and no API server exposed to the internet. With the push method, anyone who steals the GitHub secret or compromises a workflow has admin access to the cluster.

## Exercise 2

![selfheal](screenshots/lab5/02-selfheal.png)

(a) Right after `scale --replicas=5` the Deployment showed `1/5`. After 20 seconds it was back to **1 replica** (`1/1`).

(b) `syncPolicy.automated.selfHeal: true` in `cluster/argocd-app.yaml`. Argo CD sees that the live Deployment differs from Git (5 instead of 1) and applies Git again.

(c) A fix made by hand with `kubectl` does not stay: Argo CD undoes it within seconds, because Git still describes the old state. The engineer may think production is repaired while it is not.

(d) Make the fix in Git: commit it (or `git revert` the bad commit) on the `deploy` branch, push, and let Argo CD sync (`refresh` to make it immediate). If a hand fix is really needed in an emergency, they must first turn off auto-sync for the application, and then put the same change in Git afterwards.

## Exercise 3

![error_budget](screenshots/lab5/03-error-budget.png)
![revert](screenshots/lab5/04-revert.png)

(a) Error budget:
30 days = 30 × 24 × 60 = 43 200 minutes.
Budget = (1 − 0.995) × 43 200 = 0.005 × 43 200 = **216 minutes** (3 h 36 min) of total failure per month.

(b) We put the loop of the lab sheet in a small script, `check.sh`, so we can run it again after the revert. We measured `ok=162 err=38`, so the error ratio is 38 / 200 = **0.19**. The metrics agree: `status="2xx"` 162 and `status="5xx"` 38. It is close to 0.2 but not exact, because each request fails at random with probability 0.2. With 200 requests we expect 40 ± 6 errors, so 38 is normal sampling noise.

(c) With a ratio of 0.19 we burn the budget 0.19 / 0.005 = **38 times** faster than allowed.
30 days / 38 ≈ 0.79 days ≈ **19 hours** (same as 216 min / 0.19 ≈ 1137 min). The budget of the whole month is gone in less than one day.

(d) Prometheus alert expression (error ratio of `/scoreboard` over the last 5 minutes above the objective):

```promql
sum(rate(scoreboard_http_requests_total{route="/scoreboard", status="5xx"}[5m]))
/
sum(rate(scoreboard_http_requests_total{route="/scoreboard"}[5m]))
> 0.005
```

A less noisy version alerts on the burn rate, for example 14.4 times the budget over one hour (2 % of the monthly budget in 1 h):

```promql
sum(rate(scoreboard_http_requests_total{route="/scoreboard", status="5xx"}[1h]))
/
sum(rate(scoreboard_http_requests_total{route="/scoreboard"}[1h]))
> 14.4 * 0.005
```

After the `git revert` and the sync, the same test gave `ok=200 err=0` (screenshot above).

## Exercise 4

(a) What record does each one leave?

| Rollback | Record |
| -------- | ------ |
| `git revert` | A new commit in the Git history of `deploy`: who did it, when, and which commit it cancels. Anyone can read it on GitHub, and it can be reviewed in a pull request. |
| `kubectl rollout undo` | Only a new ReplicaSet revision in the cluster (`rollout history`). No author and no reason, it is lost if the cluster is deleted, and the files in Git still say something else. |

(b) Someone runs `kubectl apply -f k8s/` from `main` one minute later:
- After `rollout undo` (lab sheet 4, no Argo CD): the cluster takes whatever `main` says, and nothing puts it back. If the bad change was in the files, it comes back. The undo is silently lost.
- After `git revert` (with Argo CD): the manual apply is just drift. Argo CD sees that the cluster differs from the `deploy` branch, and `selfHeal` puts the `deploy` version back within seconds. The rollback stays, because it is in Git.

## Exercise 5

![canary](screenshots/lab5/05-canary.png)
![canary_rejected](screenshots/lab5/06-canary-rejected.png)

(a) Out of 20 requests (`modes.sh`, the loop of the lab sheet): **14 `decay`** and **6 `static`**.

(b) The number of pods. The Service selects `app: scoreboard`, so it has 4 endpoints: 3 stable pods and 1 canary pod. kube-proxy spreads the connections about equally between the endpoints, so the canary gets about 1/4 = 25 % of the traffic. 6/20 = 30 % is close to that with only 20 requests. There is no traffic weight anywhere, only pod counts.

(c) 9 stable replicas and 1 canary replica (1/10 = 10 %). The other way is a tool that routes by weight and not by pod count (Argo Rollouts, a service mesh, or Gateway API `HTTPRoute` weights). Then 10 % does not need 10 pods.

(d) The canary Deployment is defined in Git and Argo CD has `selfHeal` and `prune`. A `kubectl delete` would be undone: Argo CD would see the missing Deployment and create it again from the `deploy` branch. With `git rm`, the canary leaves the desired state, `prune: true` deletes it from the cluster, and the decision is recorded in a commit. After the sync, 20/20 answers were `decay`.

(e) Automated canary analysis (Argo Rollouts `AnalysisTemplate`, Flagger, Kayenta) compares the canary with the stable version on the error ratio from `scoreboard_http_requests_total` (5xx rate divided by all requests), often also on p99 latency. Rule: during the analysis window, if the canary's error ratio is higher than the stable one's (or higher than the 0.5 % objective), abort and roll back automatically; if it stays at or below it for the whole window, promote the canary step by step to 100 %.
