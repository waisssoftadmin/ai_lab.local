# Installed configuration: ai_lab.local

This document records what the local learning lab and demo install, and the configuration that was running when the lab was inspected.

Snapshot time: 21 December 2026, 10:58 Asia/Jerusalem.

The lab is one Mac, one kind cluster, and the products below. The four GPUs are simulated. The model behind agentgateway is a local mock. A live kagent conversation needs a real model provider.

## Host

| Item | Value |
| --- | --- |
| Computer | Apple M3 Pro |
| macOS | 27.2.1, build 26B131 |
| Architecture | `arm64` |
| CPUs | 11 |
| Memory | 18 GiB |
| Docker Desktop allocation | 10 CPUs, 15872 MiB |
| Cluster node capacity | 10 CPUs, 15467 MiB, 4 `nvidia.com/gpu` |
| Installer minimum | 8 CPUs, 16 GiB on the Mac, 12 GiB for Docker, 30 GiB free disk |
| Ports used by the lab | `80` and `443` on the Mac, mapped into the kind node |

The node reports architecture `linux/arm64`. The node image is Debian GNU/Linux 13 (trixie), kernel `7.0.14-linuxkit`, container runtime `containerd://2.3.4`.

## Mac app

| Item | Value |
| --- | --- |
| App | `ai_lab.local` |
| Bundle identifier | `com.local.runai.installer` |
| Version installed in `/Applications` | `1.0.25` |
| Publisher shown by the app | WAISSSOFT |
| Installer script inside the app | `Contents/Resources/install-runai-full.sh` |
| Local state directory | `~/.runai-local/full` |
| kubeconfig | `~/.runai-local/full/kubeconfig` |
| Logs | `~/.runai-local/logs` |

The app checks the Mac, installs the lab, shows login details, and can remove the lab. The check screen requires the CPU and memory minimums above before installation.

## Cluster

| Item | Value |
| --- | --- |
| Cluster name | `runai-full` |
| kubectl context | `kind-runai-full` |
| Nodes | 1, `runai-full-control-plane`, role `control-plane` |
| Node status | Ready |
| Kubernetes | `v1.37.0` |
| kind | `v0.33.0` |
| kind node image | `kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5` |
| Node label | `ingress-ready=true` |
| API server publish | `127.0.0.1:53240` to container port `6443` |
| Host ports | container `80` to host `80`, container `443` to host `443` |
| Storage class | `standard`, provisioner `rancher.io/local-path`, reclaim `Delete` |
| CNI | kindnet, image `docker.io/kindest/kindnetd:v20260820-69b56db7` |
| CoreDNS | 2 replicas, image `registry.k8s.io/coredns/coredns:v1.14.6` |
| kube-proxy | `registry.k8s.io/kube-proxy:v1.37.0` |

CoreDNS has an extra zone, `runai.localhost`, that answers `runai.localhost` with the ingress ClusterIP `10.96.113.166`. Names under `*.runai.localhost` resolve on the Mac to `127.0.0.1`.

## Local tools

| Tool | Version on this Mac |
| --- | --- |
| Docker | `29.10.2` |
| kind | `0.33.0` |
| kubectl client | `v1.38.0` |
| Helm | `v4.3.3` |
| jq | `1.8.2` |

The cluster itself runs Kubernetes `v1.37.0`. The kubectl client on the Mac is newer than the cluster.

## Addresses and local login

| Product | Address | Check at snapshot |
| --- | --- | --- |
| Run:ai | `https://runai.localhost` | HTTP 200, version endpoint `3.0.30` |
| agentgateway API | `https://gateway.runai.localhost/v1/chat/completions` | HTTP 401 without a key |
| agentgateway UI | `https://agentgateway.runai.localhost/ui/` | HTTP 200 |
| kagent | `https://kagent.runai.localhost` | HTTP 200 |
| Prometheus | `https://prometheus.runai.localhost/graph` | HTTP 302, redirect to the graph |

| Run:ai field | Value |
| --- | --- |
| Username | `admin@runai.localhost` |
| Password | `RunaiLocal1!` |
| Identity provider | Keycloak `26.8.2`, image `quay.io/keycloak/keycloak:26.8.2` |
| Tenant realm | `runai` |

| agentgateway key | Value | Budget |
| --- | --- | --- |
| Team A | `demo-team-a` | 100000 tokens per minute |
| Team B | `demo-team-b` | 40 tokens per minute |

These credentials are local to this lab.

## TLS

One certificate, created on this Mac, is used for the local HTTPS addresses.

| Item | Value |
| --- | --- |
| Subject | `CN=runai.localhost` |
| Issuer | `CN=Run:ai local CA` |
| Valid from | 20 December 2026, 15:49:31 UTC |
| Valid until | 24 March 2029, 15:49:31 UTC |
| Names | `runai.localhost`, `*.runai.localhost`, `127.0.0.1` |
| Files | `~/.runai-local/full/certs` |

The browser warns about this certificate until the local site is continued to.

## Ingress

| Item | Value |
| --- | --- |
| Controller | ingress-nginx `v1.12.3` |
| Image | `registry.k8s.io/ingress-nginx/controller:v1.12.3` |
| Manifest | `https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-v1.12.3/deploy/static/provider/kind/deploy.yaml` |
| Service | NodePort `80:31787` and `443:31297`, reached through the kind host port mapping |
| Worker processes | patched to `2` |

| Ingress | Host | Backend |
| --- | --- | --- |
| `runai-backend-ingress` | `runai.localhost` | Run:ai control plane |
| `runai-backend-charts-upload-ingress` | `runai.localhost` | Run:ai chart upload |
| `agentgateway` | `gateway.runai.localhost` | service `agentgateway-proxy`, port 80 |
| `agentgateway-ui` | `agentgateway.runai.localhost` | service `agentgateway-ui`, port 15000 |
| `kagent-ui` | `kagent.runai.localhost` | kagent dashboard |
| `prometheus-ui` | `prometheus.runai.localhost` | service `prometheus-operator-kube-p-prometheus` |
| `job-lab1-url-templt-0` | `research-lab1.runai.localhost` | workspace `lab1`, created during the demonstration |

## Helm releases

| Release | Namespace | Chart | App version |
| --- | --- | --- | --- |
| `runai-backend` | `runai-backend` | `control-plane-3.0.30` | `3.0.30` |
| `runai-cluster` | `runai` | `runai-cluster-3.0.30` | `3.0.30` |
| `fake-gpu-operator` | `gpu-operator` | `fake-gpu-operator-0.2.1` | `0.2.1` |
| `prometheus-operator` | `monitoring` | `kube-prometheus-stack-96.9.1` | `v0.96.0` |
| `agentgateway-crds` | `agentgateway-system` | `agentgateway-crds-v1.8.1` | `v1.8.1` |
| `agentgateway` | `agentgateway-system` | `agentgateway-v1.8.1` | `v1.8.1` |
| `kagent-crds` | `kagent` | `kagent-crds-1.1.0` | |
| `kagent` | `kagent` | `kagent-1.1.0` | |
| `substrate-crds` | `ate-system` | `substrate-crds-1.1.0` | `v1.1.0` |
| `substrate-podcert` | `podcertificate-controller-system` | `substrate-podcert-1.1.0` | `v1.1.0` |
| `substrate-atelet` | `ate-system` | `substrate-atelet-1.1.0` | `v1.1.0` |
| `substrate` | `ate-system` | `substrate-1.1.0` | `v1.1.0` |

Chart sources used by the installer:

| Product | Source |
| --- | --- |
| Run:ai | `https://helm.ngc.nvidia.com/nvidia/runai-oss` |
| Prometheus | `https://prometheus-community.github.io/helm-charts` |
| Simulated GPUs | `oci://ghcr.io/run-ai/fake-gpu-operator/fake-gpu-operator` |
| agentgateway | `oci://cr.agentgateway.dev/charts/agentgateway` and `agentgateway-crds` |
| Gateway API | `https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.7.0/standard-install.yaml` |
| kagent | `oci://ghcr.io/kagent-dev/kagent/helm/kagent` and `kagent-crds` |
| Agent Substrate | `oci://ghcr.io/kagent-dev/substrate/helm/substrate`, `substrate-crds`, `substrate-atelet`, and `substrate-podcert` |

## Namespaces

| Namespace | Role |
| --- | --- |
| `runai-backend` | Run:ai control plane, Keycloak, PostgreSQL, NATS, Thanos, Traefik |
| `runai` | Run:ai cluster services, KAI scheduler, resource management |
| `runai-reservation` | GPU reservation namespace used by the simulated GPU operator |
| `runai-scale-adjust` | Created by the Run:ai cluster install |
| `runai-research` | Project `research`, created during the demonstration |
| `runai-inference-team` | Project `inference-team`, created during the demonstration |
| `gpu-operator` | fake-gpu-operator |
| `monitoring` | Prometheus |
| `ingress-nginx` | Ingress controller |
| `agentgateway-system` | agentgateway controller, proxy, route, and policies |
| `agentgateway-demo` | Mock model `httpbun` |
| `kagent` | kagent controller, dashboard, tools, PostgreSQL, worker pool |
| `ate-system` | Agent Substrate control plane and node agent |
| `podcertificate-controller-system` | Agent Substrate pod certificate controller |
| `local-path-storage` | Local path provisioner |
| `kube-system` | CoreDNS, kindnet, kube-proxy |

## Run:ai control plane

Run:ai open-source control plane `3.0.30`. Every Run:ai service image in this release is tagged `3.0.30` from `nvcr.io/nvidia/runai-oss/`.

Helm settings used for this lab:

| Setting | Value |
| --- | --- |
| `global.domain` | `runai.localhost` |
| `global.ingress.ingressClass` | `nginx` |
| `global.ingress.tlsSecretName` | `runai-backend-tls` |
| `global.customCA.enabled` | `true` |
| `global.management.user` | `admin@runai.localhost` |
| `global.config.kubernetesDistribution` | `kubernetes` |
| `unleashEdge.enabled` | `false` |
| NATS JetStream max memory | `1G` |
| NATS requests | `100m` CPU, `512Mi` memory |
| NATS limits | `500m` CPU, `1Gi` memory |

Supporting images in `runai-backend`:

| Component | Image |
| --- | --- |
| Frontend and backend services | `nvcr.io/nvidia/runai-oss/*:3.0.30` |
| Keycloak | `quay.io/keycloak/keycloak:26.8.2` |
| PostgreSQL | `docker.io/bitnamilegacy/postgresql:16` |
| NATS | `docker.io/bitnamilegacy/nats:2.11.8-debian-12-r0`, 3 replicas |
| Thanos query and receive | `docker.io/bitnamilegacy/thanos:0.38.0-debian-12-r3` |
| Traefik | `docker.io/traefik:v3.7` |

After the chart starts, the installer lowers memory requests so the control plane, kagent, and Agent Substrate fit on this laptop. The running values are the fitted values, not the chart defaults.

## Run:ai cluster

| Item | Value |
| --- | --- |
| Registered cluster name | `runai-full` |
| Control plane URL | `https://runai.localhost` |
| Installer client | `runai-internal.installer` |
| `runai-engine.enabled` | `false` |
| `kai-resource-management.enabled` | `true` |
| `karta.enabled` | `true` |
| Cluster conditions | Reconciled, Deployed, Available |

Scheduler and resource-management images:

| Component | Image |
| --- | --- |
| KAI scheduler, binder, admission, pod grouper, queue controller | `ghcr.io/kai-scheduler/kai-scheduler/*:v0.18.9` |
| KAI resource management | `ghcr.io/kai-scheduler/kai-resource-management/*:v0.18.10` |
| GPU fractioning operator | `ghcr.io/kai-scheduler/gpu-fractioning/operator:v0.1.9` |
| GPU fractioning daemons | `fractiond`, `metricsd`, and `mpsd` at `v0.1.9` |
| karta operator | `ghcr.io/dsx-ai-factory/workload-map/karta-operator:0.2.6` |
| Cluster cache | `docker.io/valkey/valkey:9.0.4` |
| Cluster Prometheus | `quay.io/prometheus/prometheus:v3.17.0` |

Default scheduling objects created by the install:

| Object | Name | Display name | GPU quota |
| --- | --- | --- | --- |
| Department | `default` | | |
| Queue | `q-4500000` | `default` | unlimited (`-1`) |
| Node pool | `default` | | |

## Simulated GPUs

| Item | Value |
| --- | --- |
| Operator | fake-gpu-operator `0.2.1` |
| Product name | `NVIDIA-A10` |
| Device count | 4 |
| Memory per device | 24564 MiB |
| Node pool label | `run.ai/simulated-gpu-node-pool=default` |
| Fake GPU label | `run.ai/fake.gpu=true` |
| Prometheus URL given to the operator | `http://prometheus-operated.monitoring:9090` |
| NVIDIA GPU Operator | disabled |
| NVIDIA DRA driver | disabled |
| Resource reservation namespace | `runai-reservation` |

Node labels at the snapshot include `nvidia.com/gpu.product=NVIDIA-A10`, `nvidia.com/gpu.count=4`, `nvidia.com/gpu.memory=24564`, and `nvidia.com/gpu.present=true`.

These devices are visible to the scheduler. They do not run CUDA on this Mac. There is no physical NVIDIA GPU.

Images:

| Component | Image |
| --- | --- |
| Device plugin used by the fake node | `ghcr.io/run-ai/fake-gpu-operator/kwok-gpu-device-plugin:0.2.1` |
| Status exporter | `ghcr.io/run-ai/fake-gpu-operator/status-exporter:0.2.1` |
| Status updater | `ghcr.io/run-ai/fake-gpu-operator/status-updater:0.2.1` |
| Topology server | `ghcr.io/run-ai/fake-gpu-operator/topology-server:0.2.1` |

## Organization created for the demonstration

A fresh install has no department other than `default`, and no projects. The working-day demonstration created the objects below. They were still present at the snapshot.

| Object | Configuration |
| --- | --- |
| Department `demo` | Queue `q-4500001`, GPU deserved `4`, node pool `default`, priority `100` |
| Project `research` | Parent `demo`, queue `research`, GPU deserved `2`, over-quota weight `2`, node pool `default`, KAI scheduler enforced |
| Project `inference-team` | Parent `demo`, queue `inference-team`, GPU deserved `1`, over-quota weight `1`, node pool `default`, KAI scheduler enforced |
| Workspace `lab1` | Namespace `runai-research`, image `jupyter/scipy-notebook`, 1 GPU, CPU request `100m`, memory request `100Mi`, pod `lab1-c2mff` Running, address `research-lab1.runai.localhost` |

CPU and memory quotas on these queues are unlimited (`-1`).

## agentgateway

| Item | Value |
| --- | --- |
| Version | `v1.8.1` |
| Gateway API | `v1.7.0` |
| Controller image | `cr.agentgateway.dev/controller:v1.8.1` |
| Proxy image | `cr.agentgateway.dev/agentgateway:v1.8.1` |
| Gateway | `agentgateway-proxy`, class `agentgateway`, programmed |
| Listener | HTTP port 80, routes from the same namespace |
| Parameters | `local-gateway`, admin address `0.0.0.0:15000`, service type ClusterIP |
| Route | HTTPRoute `local-model`, path prefix `/v1/chat/completions` |
| Backend | AgentgatewayBackend `local-model` |
| Model protocol | OpenAI-compatible |
| Request model name | `local-demo` |
| Upstream | `httpbun.agentgateway-demo.svc.cluster.local:3090`, path `/llm/chat/completions` |
| Mock image | `sharat87/httpbun`, bind `0.0.0.0:3090` |
| Mock resources | request `20m` CPU and `32Mi` memory |

Policies:

| Policy | Target | Behavior |
| --- | --- | --- |
| `demo-keys` | Gateway `agentgateway-proxy` | API key authentication, mode Strict. Keys are stored as SHA-256 hashes in ConfigMap `demo-keys` |
| `demo-token-budget` | HTTPRoute `local-model` | Team A: 100000 tokens per minute. Team B: 40 tokens per minute |

A request with no key returns 401. Team A can call the mock model. Team B returns 429 after its small budget is used. The mock returns text. It does not call agent tools.

The agentgateway UI is read from the running configuration. A daily change is made on the Kubernetes resources.

## kagent

| Item | Value |
| --- | --- |
| Version | `1.1.0` |
| Controller | `ghcr.io/kagent-dev/kagent/controller:1.1.0` |
| Dashboard | `ghcr.io/kagent-dev/kagent/ui:1.1.0` |
| Tools | `ghcr.io/kagent-dev/kagent/tools:0.3.2` |
| Database | `postgres:18-alpine`, service `postgres.kagent.svc:5432`, database `kagent` |
| Helm values | gRPC reflection on, substrate client certificate on, worker pool created, harnesses enabled |
| Worker image | `ghcr.io/kagent-dev/substrate/ateworker-gvisor:v1.1.0` |
| Namespace label | `ate.dev/api-access=true` |

Objects present at the snapshot:

| Kind | Name | Configuration |
| --- | --- | --- |
| Harness | `claude-default` | Installed with the chart |
| Harness | `codex-default` | Installed with the chart |
| Harness | `kagent-default` | Installed with the chart |
| ModelConfig | `default-model-config` | Provider OpenAI, model `gpt-6.1-terra`, secret `kagent-openai`, key `OPENAI_API_KEY` |
| RemoteMCPServer | `kagent-api` | `http://kagent-controller.kagent.svc.cluster.local:8083/mcp`, Accepted |
| RemoteMCPServer | `kagent-tool-server` | `http://kagent-tools.kagent.svc.cluster.local:8084/mcp`, Accepted |
| Agent | none | No agent had been defined |

The stored OpenAI key is the installer placeholder `local-demo-unused`, because `OPENAI_API_KEY` was not set at install time. The dashboard, harnesses, model config, and MCP servers can be shown. A live conversation cannot answer until a real key is stored.

## Agent Substrate

| Item | Value |
| --- | --- |
| Version | `1.1.0` |
| API server | `ghcr.io/kagent-dev/substrate/ateapi:v1.1.0` |
| Controller | `ghcr.io/kagent-dev/substrate/atecontroller:v1.1.0` |
| Identity server | `ghcr.io/kagent-dev/substrate/ate-idp-server:v1.1.0` |
| Node agent | DaemonSet `atelet`, image `ghcr.io/kagent-dev/substrate/atelet:v1.1.0` |
| Credential provider | `ghcr.io/kagent-dev/substrate/kubernetes-secrets:v1.1.0` |
| Pod certificate controller | `ghcr.io/kagent-dev/substrate/podcertcontroller:v1.1.0` |
| Object store | RustFS `rustfs/rustfs:1.0.3`, S3 endpoint `http://rustfs.ate-system.svc:9000`, path style |
| Egress and router | `cr.agentgateway.dev/agentgateway:v0.0.0-alpha.9dcde506` |
| Worker pool | `kagent-default` in namespace `kagent`, desired 1, ready 1 |
| Sandbox | `gvisor-default`, class `gvisor`, default class |
| Preview features | `PerTemplateSnapshotLocation`, `GoldenEgressPolicy` |

This Mac has no `/dev/kvm`, so the worker runs in gVisor. The sandbox config points at gVisor release bundles, including the `aarch64` bundle used on this node.

Substrate authentication trusts the Kubernetes issuer, with audience `api.ate-system.svc`. The kagent controller service account is a bootstrap owner of the Substrate API.

## Prometheus

| Item | Value |
| --- | --- |
| Chart | `kube-prometheus-stack` `96.9.1` |
| Prometheus | `v3.17.0-distroless` |
| Operator | `v0.96.0` |
| kube-state-metrics | `v2.21.0` |
| Retention | 10 days |
| Replicas | 1 |
| Grafana | disabled |
| Alertmanager | disabled |
| node-exporter | disabled |
| ServiceMonitor and PodMonitor selection | all monitors, not only the Helm release labels |
| UI | `https://prometheus.runai.localhost/graph` |

At the snapshot, Prometheus had 28 active targets and 24 of them were up. The GPU query `count(DCGM_FI_DEV_GPU_UTIL)` returned `4`.

The four targets that were down are control-plane endpoints that this kind node does not expose:

| Job | Address |
| --- | --- |
| `kube-controller-manager` | `https://172.18.0.2:10257/metrics` |
| `kube-etcd` | `http://172.18.0.2:2381/metrics` |
| `kube-proxy` | `http://172.18.0.2:10249/metrics` |
| `kube-scheduler` | `https://172.18.0.2:10259/metrics` |

Run:ai also runs its own Prometheus in namespace `runai`, image `quay.io/prometheus/prometheus:v3.17.0`, for cluster metrics used by the control plane. The demo screen opens the lab Prometheus in namespace `monitoring`.

## What this lab does not install

| Item | State |
| --- | --- |
| Physical NVIDIA GPU | None |
| CUDA workloads | Not supported on this Mac |
| Knative | Not installed |
| Run:ai inference serving | Not part of this install |
| NIM | Not installed |
| Grafana | Disabled |
| Alertmanager | Disabled |
| node-exporter | Disabled |
| A second Kubernetes node | The cluster has one node |
| AgentMinder | Not installed |
| A defined kagent Agent | None at the snapshot |

## Limits for a demonstration

| Topic | Meaning |
| --- | --- |
| Simulated GPUs | Queues, quotas, allocation, and sharing can be shown. Training throughput and real GPU utilization cannot. |
| One node | Distributed training across nodes cannot be shown. |
| Mock model | agentgateway can show a key, a model response, and a token budget. It cannot drive agent tool calls. |
| Placeholder model key | kagent can be opened and inspected. A conversation that answers needs a real `OPENAI_API_KEY`. |
| gVisor | Agent Substrate isolation is shown with gVisor, because this Mac has no `/dev/kvm`. |
| Local certificate | Each browser address may ask to continue to the site once. |
| Laptop fit | Some Run:ai memory requests were lowered after install so the other products fit. |

## Files kept on the Mac

| Path | Contents |
| --- | --- |
| `~/.runai-local/full/kubeconfig` | Cluster access |
| `~/.runai-local/full/kind.yaml` | kind cluster definition |
| `~/.runai-local/full/certs` | Local CA and TLS certificate |
| `~/.runai-local/full/credentials` | Addresses and local login values written by the installer |
| `~/.runai-local/full/cluster-uuid` | Registered Run:ai cluster id |
| `~/.runai-local/full/bootstrap-token` | Cluster install token, mode `600` |
| `~/.runai-local/logs` | Installer logs |

## Verification commands

```bash
export KUBECONFIG="$HOME/.runai-local/full/kubeconfig"
kubectl get nodes -o custom-columns='NAME:.metadata.name,GPU:.status.capacity.nvidia\.com/gpu,PRODUCT:.metadata.labels.nvidia\.com/gpu\.product'
helm list -A
curl -sk https://runai.localhost/_version
curl -sk -o /dev/null -w 'runai %{http_code}\n' https://runai.localhost/
curl -sk -o /dev/null -w 'agentgateway ui %{http_code}\n' https://agentgateway.runai.localhost/ui/
curl -sk -o /dev/null -w 'kagent %{http_code}\n' https://kagent.runai.localhost/
curl -sk -o /dev/null -w 'prometheus %{http_code}\n' https://prometheus.runai.localhost/graph
kubectl -n kagent get harnesses,modelconfigs,remotemcpservers
kubectl get workerpools.ate.dev,sandboxconfigs.ate.dev -A
kubectl get queues.scheduling.run.ai
```

Expected results from this snapshot: GPU count `4`, product `NVIDIA-A10`, Run:ai version `3.0.30`, the three product pages answering, Prometheus redirecting, three harnesses, model `gpt-6.1-terra`, two accepted MCP servers, worker pool `kagent-default` ready, and sandbox `gvisor-default`.
