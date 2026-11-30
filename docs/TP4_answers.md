**Team:**
- Nour Imene KHELLOUFI
- Soundes Hiba KORICHI
- Amir El Charif MOHAMMEDI
- Ahmed Ryad BENMECHRI

## Exercise 1
![Kubernetes_pods](screenshots/lab4/01-pods.png)

| Pod              | Purpose                                                    |
| ---------------- | ---------------------------------------------------------- |
| `kube-apiserver` | Receives and processes requests to the Kubernetes cluster. |
| `etcd`           | Stores the cluster's configuration and state.              |
| `kube-scheduler` | Chooses which node should run each new pod.                |

The API server handles cluster requests, etcd stores cluster data, and the scheduler assigns pods to nodes.

## Exercise 2

![scoreboard-v2](screenshots/lab4/02-scoreboard-v2.png)
(a) How does a Service find its Pods?
A Kubernetes Service uses a label selector to identify the Pods that belong to it. It continuously discovers matching Pods and maintains their IP addresses and ports in EndpointSlices.

(b) Why does it find no Pod now?
The Service selector was changed to `app: scoreboard-v2`, but the Deployment's Pods still have the label `app: scoreboard`. Since no Pod matches the selector, the EndpointSlice has no endpoints.
## Exercise 3

(a) After the first change: the new Pod was 0/1 Ready with 0 restarts. The old Pod remained 1/1 Ready and continued serving traffic.
![First_change](screenshots/lab4/03-first_change.png)

(b) after the second change: the new pod reached 4 restarts after approximately 2 minutes.
![Second_change](screenshots/lab4/04-second_change.png)

(c) Which probe checks which endpoint?

| Probe     | Endpoint                                                       | Purpose                                              |
| --------- | -------------------------------------------------------------- | ---------------------------------------------------- |
| Startup   | `/healthz`                                                     | Checks whether the application has started           |
| Liveness  | `/healthz` originally; changed to `/readyz` for the experiment | Determines whether the container should be restarted |
| Readiness | `/readyz`                                                       | Determines whether the Pod should receive traffic    |

(d) Why does the second configuration make the incident worse?
A database outage does not necessarily mean the application process is dead. Using `/readyz` as the liveness check causes Kubernetes to repeatedly restart an application that could otherwise stay running and report that it is not ready. These unnecessary restarts add instability without fixing the database.
## Exercise 4
![rollback](screenshots/lab4/05-rollback.png)

(a) Why did the smoke test pass? Give the status of the new Pod. Name the Deployment behaviour.
- The smoke test passed because the old healthy Pod remained available and continued serving requests.
- The new Pod had status `ImagePullBackOff`, because Kubernetes could not pull the nonexistent image.
- The Deployment uses a RollingUpdate strategy. It creates replacement Pods progressively and preserves the old healthy Pod while the new one is not ready.

(b)  `rollout undo` does not replace Git. What record does it leave?
It leaves a Deployment revision in Kubernetes rollout history.
- The rollback changes the live cluster configuration, but does not modify Git commits or repository files.

(c) `k8s/deployment.yaml` still specifies `replicas: 1` and the valid image from lab sheet 3, `ghcr.io/nourkh2245/devops-lab:96a7989de92ad9d25bb782e889aba304eeff72b9`. The bad image change affected only the live cluster, not the YAML file.
![verification](screenshots/lab4/06-verification.png)
## Part E
After `kubectl scale --replicas=2`, `kubectl diff -f k8s/` showed the replicas difference. We applied the files again, so the cluster went back to one replica and the file keeps `replicas: 1`. `kubectl diff -f k8s/` now prints nothing.
![kubectl diff](screenshots/lab4/07-kubectl-diff.png)

## Exercise 5
(a) None of them. `set env`, `patch`, `set image` and `scale` only changed the live objects in the cluster. They are not in any file and not in the Git history, so a colleague who reads only the repository cannot see them.

(b) Argo CD (GitOps tool): continuously compares the cluster with the configuration in Git and automatically reconciles differences.
