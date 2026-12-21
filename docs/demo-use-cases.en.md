# Demo guide: ai_lab.local

`ai_lab.local` is local infrastructure for a learning lab and a demo. This document describes how each product in that lab is used day to day, and how to demonstrate that use. The lab runs the full NVIDIA Run:ai platform, version `3.0.30`, agentgateway `v1.8.1`, kagent and Agent Substrate `1.1.0`, and Prometheus, on a local Kubernetes cluster named `runai-full` with Kubernetes `v1.37.0`.

The Hebrew version of this guide is [demo-use-cases.he.md](demo-use-cases.he.md).

## Addresses and screens

After installation, the `ai_lab.local` app shows the login details and four open buttons: Open Run:ai, Open agentgateway, Open kagent, and Open Prometheus.

| Product | Address | Why it is opened day to day |
| --- | --- | --- |
| Run:ai | `https://runai.localhost` | Quotas, workspaces, training, and the queue |
| agentgateway API | `https://gateway.runai.localhost/v1/chat/completions` | A model call with a team key |
| agentgateway UI | `https://agentgateway.runai.localhost/ui/` | The gateway, route, model, and policies that are running now |
| kagent | `https://kagent.runai.localhost` | Agents, harnesses, the model, and MCP tools |
| Prometheus | `https://prometheus.runai.localhost/graph` | Monitor targets, GPU capacity, and queries |

| Run:ai field | Value |
| --- | --- |
| Username | `admin@runai.localhost` |
| Password | `RunaiLocal1!` |

| agentgateway key | Value | Budget per minute |
| --- | --- | --- |
| Team A | `demo-team-a` | `100000` tokens |
| Team B | `demo-team-b` | `40` tokens |

The browser may warn about the local certificate on each address. In the demonstration, continue to the site once for each address.

## What this installation includes

| Component | What is installed | Daily use |
| --- | --- | --- |
| Run:ai interface | The full administration interface, including Organization, Workload manager, and settings | GPU quotas, submitting work, watching the queue |
| Cluster | One kind cluster named `runai-full`, with one node `runai-full-control-plane` | The base for every product |
| GPU | 4 simulated `NVIDIA-A10` devices, with 24564 MiB on each device | The scheduler sees them as devices |
| Scheduling | `kai-resource-management` and `karta` | Allocation, waiting, and sharing a device |
| Queue | `q-4500000`, display name `default` | A workload that is waiting for a resource |
| Node pool | `default` | The default when a project is created |
| Monitoring | Prometheus, without Grafana and without Alertmanager | Target checks and queries |
| Login | Local Keycloak, with one admin user | Signing in to Run:ai |
| agentgateway | Gateway `agentgateway-proxy`, route `local-model`, mock model `httpbun`, two keys, and two policies | Model traffic with a key and a token budget |
| kagent | Dashboard, harnesses, model config, and two MCP servers | Defining an agent and its tools |
| Agent Substrate | Worker pool `kagent-default` and sandbox `gvisor-default` | Running the agent in isolation |

The simulated devices appear to the scheduler as GPUs. They make it possible to demonstrate queues, quotas, allocation, and sharing one device. They do not run CUDA computation on the Mac. This Mac has no physical NVIDIA GPU.

On a fresh installation, before a demonstration, Run:ai has no projects and no workloads. kagent has no agent defined yet. The harnesses, the model config, the MCP servers, and the worker pool are present.

## What to say at the start of every demonstration

Suggested opening:

> This is a local installation on one Mac. Run:ai schedules GPUs. agentgateway is the entry point for model calls. kagent defines agents, and Agent Substrate runs them in a sandbox. Prometheus shows that the components are alive. The four GPUs are simulated, and the gateway model is simulated. A live agent conversation needs a real model provider.

Do not present the demonstration as proof of training performance, model runtime, real GPU utilization, or an agent conversation that answers without a model provider.

## Limits that decide what can be demonstrated

| Topic | State in this installation | Meaning for the demonstration |
| --- | --- | --- |
| Physical GPU | None | Do not run the training image `kubeflow/pytorch-dist-mnist` as proof of training. That process expects CUDA. |
| Node count | One node | Distributed training across several nodes cannot be demonstrated. |
| Run:ai inference | Knative was not installed | Creating an Inference workload and serving a model are not part of the Run:ai demonstration. The model call in this demo goes through agentgateway to a mock model. |
| NIM | Not installed | There is no NIM demonstration. |
| Grafana | Disabled | Prometheus is available. Grafana is not. |
| kagent model | `default-model-config` is OpenAI `gpt-6.1-terra` | Without a real `OPENAI_API_KEY` at install time, the stored key is a local placeholder and a live conversation cannot answer. |
| Gateway model | `httpbun`, request model name `local-demo` | The mock model returns text. It is not a provider that calls agent tools. |
| Sandbox | gVisor | This Mac has no `/dev/kvm`, so Agent Substrate uses gVisor. |
| agentgateway interface | Read only | The controller pushes configuration to the gateway. A daily change is made on the Kubernetes resources, then read in the interface. |
| Mac resources | At least 8 CPUs and 16 GiB | A weaker Mac stops on the check screen before installation. |
| Network | Required during installation and image pulls | Pull the images used in the demonstration ahead of time. |

## Preparation before a demonstration

1. Confirm that installation finished and that the cluster is Connected.
2. Open `ai_lab.local` and confirm that the four open buttons work.
3. Accept the certificate warning once on each address: Run:ai, the agentgateway UI, the gateway, kagent, and Prometheus.
4. Sign in to Run:ai.
5. Pull the images ahead of time, so the demonstration does not wait on a download:

```bash
export KUBECONFIG="$HOME/.runai-local/full/kubeconfig"
docker pull jupyter/scipy-notebook
docker pull ubuntu:22.04
```

6. Stop any workloads left from an earlier rehearsal.
7. Prepare the interfaces, and a terminal with the kubeconfig above.

A short check that every product answers:

```bash
export KUBECONFIG="$HOME/.runai-local/full/kubeconfig"
kubectl get nodes -o custom-columns='NAME:.metadata.name,GPU:.status.capacity.nvidia\.com/gpu'
curl -sk -o /dev/null -w 'runai %{http_code}\n' https://runai.localhost/
curl -sk -o /dev/null -w 'agentgateway ui %{http_code}\n' https://agentgateway.runai.localhost/ui/
curl -sk -o /dev/null -w 'kagent %{http_code}\n' https://kagent.runai.localhost/
curl -sk -o /dev/null -w 'prometheus %{http_code}\n' https://prometheus.runai.localhost/graph
```

The expected GPU result is `4`. Run:ai, the agentgateway UI, and kagent return `200`. Prometheus returns `302` and redirects to the graph.

The day-to-day check for kagent and Agent Substrate:

```bash
kubectl -n kagent get harnesses,modelconfigs,remotemcpservers
kubectl get workerpools.ate.dev,sandboxconfigs.ate.dev -A
```

The expected result: harnesses named `claude-default`, `codex-default`, and `kagent-default`. A model config named `default-model-config` with provider OpenAI and model `gpt-6.1-terra`. Two MCP servers, `kagent-api` and `kagent-tool-server`, in the Accepted state. Worker pool `kagent-default` with Ready `1`, and sandbox `gvisor-default`.

## Shared resources for the Run:ai scripts

Create these once, before the audience arrives or at the start of the demonstration. On a fresh installation these lists are empty.

### Department

1. Organization → Departments → New department
2. Name: `demo`
3. Cluster: `runai-full`
4. Department GPU quota: `4`

### Two projects

| Project | GPU quota | Purpose |
| --- | --- | --- |
| `research` | `2` | Workspace, scheduled training, stop and resume |
| `inference-team` | `1` | A separate quota, a queue, and blocking an overrun |

For each project:

1. Organization → Projects → New project
2. Cluster: `runai-full`
3. Department: `demo`
4. Node pool: `default`
5. GPU quota from the table
6. Give `admin@runai.localhost` access to the project if the screen asks for a subject

### Compute resource for the demonstrations

If `one-gpu` is not in the gallery:

1. Workload manager → Compute resources, or create it once from the workload form
2. Name: `one-gpu`
3. GPU devices per pod: `1`
4. CPU: `0.1`
5. Memory: at least `1Gi`, because the default of 100 MB is too small for these images on the Mac

For the Jupyter workspace, `2Gi` is better.

## Who uses what day to day

| Role | Product | Daily action |
| --- | --- | --- |
| Platform administrator | Run:ai | Quota, project, and policy |
| Researcher | Run:ai | Opens Jupyter, stops it when finished, and returns the GPU |
| Application developer | agentgateway | Calls the model with the team key |
| Gateway operator | agentgateway UI | Checks that the route and the policies are attached, then changes a Kubernetes resource when needed |
| Agent platform owner | kagent | Checks the harness, the model, and the MCP tools before defining an agent |
| Agent infrastructure | Agent Substrate | Checks that the worker pool is ready and that the agent will run in gVisor |
| Operations | Prometheus | Checks targets, GPU capacity, and that the scheduler and the queue are being scraped |

## Suggested demonstration order

| Length | What to show |
| --- | --- |
| 15 minutes | A morning check of every address, Run:ai login, 4 GPUs, Jupyter |
| 30 minutes | Everything in the 15-minute run, then a quota, a queue, and an agentgateway call without a key and with a key |
| 60 minutes | Everything in the 30-minute run, then two teams, GPU sharing, the agentgateway UI, the kagent dashboard, the worker pool, and a Prometheus query |
| Working day | The script in use case 24: morning operations, researcher work, an application call, an agent-platform check, and close |

## Use case 1: Local installation through the login screen

Goal: show that the system comes up on a Mac with no existing cluster and no physical GPU.

Duration: 2 minutes if installation has already finished. Installation itself takes longer, so in a live demonstration it is better to show the screens than to wait for the full install.

Script:

1. Open `ai_lab.local`.
2. On the architecture screen, show the order: Mac, Docker, containers, cluster, then Run:ai with agentgateway, kagent, and Agent Substrate.
3. Continue. Show Mac CPUs, Mac memory, disk, registries, and ports.
4. If the installation already exists, show the check screen with the component versions. Start installation stays unavailable while every component is installed. If nothing is installed, Delete everything is gray.
5. At the end, open the login details, show the four open buttons, and copy the password.

What the audience should see: a check before installation, installation through success, and an address for every product.

What not to do: do not start a full installation in front of an audience unless there is time and no need for an immediate result.

## Use case 2: A morning check of every product

Goal: show the start of the working day. Before anyone submits work or calls a model, check that every screen answers.

Script:

1. In the app, click Open Run:ai, Open agentgateway, Open kagent, and Open Prometheus.
2. In Run:ai, sign in and show that cluster `runai-full` is Connected.
3. In the agentgateway UI, show that the page loads.
4. In kagent, show that the dashboard loads.
5. In Prometheus, show that the graph opens.
6. In a terminal, run the address check and the GPU check from the preparation section.

Line for the audience: "This is the morning round. Each product opens at its own address. After that, each role continues on its own screen."

## Use case 3: Login and a view of the cluster

Goal: show that the local interface is connected to the cluster, and that there are 4 simulated GPUs.

Script:

1. Open `https://runai.localhost`.
2. Sign in as `admin@runai.localhost`.
3. Open the cluster screen and select `runai-full`.
4. Show that the state is Connected.
5. Show the GPU count, or the node list if the screen shows it.
6. If a terminal is open, run the `kubectl` command from the preparation section and show `4`.

Line for the audience: "The number 4 is what the scheduler sees. These are simulated `NVIDIA-A10` devices."

## Use case 4: Dividing resources between teams

Goal: show that an administrator defines a department, projects, and a GPU quota, and that each project receives only its share.

Script:

1. Create the `demo` department with a quota of 4, if it does not already exist.
2. Create `research` with a quota of 2.
3. Create `inference-team` with a quota of 1.
4. In the Projects table, show both quotas and the Allocated GPUs column at 0.
5. Explain that the quotas add up to 3, and that one device remains outside the two projects.

What the audience should see: the same infrastructure divided between two teams, with a different GPU count for each team.

## Use case 5: A workspace with Jupyter

Goal: show a researcher entering a workspace in the browser, without installing Python on their own computer.

Script:

1. Workload manager → Workloads → +NEW WORKLOAD → Workspace.
2. Cluster: `runai-full`. Project: `research`.
3. Start from scratch. Name: `lab1`. CONTINUE.
4. Image URL: `jupyter/scipy-notebook`.
5. If a connection tool is required: +TOOL → Jupyter.
6. Command: `start-notebook.sh`.
7. Arguments: `--NotebookApp.token=''`.
8. Compute: 1 GPU, CPU `0.1`, memory `2Gi`.
9. CREATE WORKSPACE.
10. Wait until Running. The first image pull can take several minutes.
11. CONNECT → Jupyter.
12. In the notebook, run:

```python
print("workspace is running")
```

13. Return to the interface and show that the workspace holds one GPU in the `research` project.

What the audience should see: a live workspace, and entry to it from inside Run:ai.

If the connection fails: do not keep retrying in front of the audience. Show the workload state, and say that the image is still being pulled or that the Pod has not reached Running.

## Use case 6: A training workload scheduled onto a GPU

Goal: show a Training workload that requests a GPU, enters the queue, and receives a device.

Do not use the official MNIST training image here, because it requires CUDA. Use an image that stays running, so the demonstration is about scheduling.

Script:

1. +NEW WORKLOAD → Training.
2. Cluster: `runai-full`. Project: `research`.
3. Architecture: Standard. Start from scratch. Name: `train1`. CONTINUE.
4. Image URL: `ubuntu:22.04`.
5. Command: `sleep`.
6. Arguments: `3600`.
7. Compute: 1 GPU, CPU `0.1`, memory `1Gi`.
8. CREATE TRAINING.
9. Show the move from Pending to Running.
10. In the Projects table, show that `research` now holds one GPU, or two if `lab1` is still running.

Line for the audience: "The scheduler allocated a device to the training workload. The workload here only holds the device, because this computer has no physical GPU that runs the training."

## Use case 7: A queue when the quota is used up

Goal: show that an additional workload stays visible. It waits until a GPU is free.

Preparation: `research` has a quota of 2. `lab1` and `train1` are running, and each holds a GPU.

Script:

1. Create another Training workload named `train2`, in the same project, with the same image and 1 GPU.
2. Show that `train2` stays Pending.
3. Open the workload details and show that it is waiting for a resource.
4. Stop `train1`.
5. Show that `train2` moves to Running without being submitted again.

What the audience should see: the quota is enforced, and the next workload starts when the resource is released.

## Use case 8: Two teams on the same 4 devices

Goal: show that one project does not take the whole cluster.

Preparation: `research` holds 2 GPUs. `inference-team` is empty and its quota is 1.

Script:

1. In `inference-team`, create a Training workload named `team-b1` with 1 GPU, image `ubuntu:22.04`, and command `sleep 3600`.
2. Show that `team-b1` runs, even though `research` is already working.
3. Create a second workload in `inference-team` named `team-b2` with 1 GPU.
4. Show that `team-b2` waits, because the project quota is 1.
5. In the Projects table, show the two rows side by side: quota, allocation, and a waiting workload.

Line for the audience: "The second team received its own quota. The first team does not block it, and the second team also cannot go past its quota."

## Use case 9: Sharing one device between two workloads

Goal: show a GPU fraction. Two workloads can share one device.

Preparation: stop the `inference-team` workloads, so the quota of 1 is free.

Script:

1. In `inference-team`, create a Training workload named `share-a`.
2. Image: `ubuntu:22.04`. Command: `sleep`. Arguments: `3600`.
3. Compute: GPU devices `1`, then a GPU fraction of 50% of the device memory.
4. Create `share-b` the same way, also at 50%.
5. Show that both workloads are Running in the same project, even though the quota is one device.
6. Create a third workload at 50%. Show that it waits, because the device is already fully shared.

If the fraction screen differs in this version: in the resource form choose GPU devices `1`, enable fractioning, and request 50% of the device memory.

## Use case 10: Stopping and resuming a workspace

Goal: show that a workspace can be stopped to release a GPU, and started again later.

Script:

1. Confirm that `lab1` is Running and holds a GPU.
2. Stop `lab1` from the workload action menu.
3. Show that the state changed, and that the GPU returned to the project.
4. If a workload is waiting in `research`, show that it starts running.
5. Start `lab1` again, and connect to Jupyter again.

What the audience should see: the resource does not stay held when the researcher is not working.

## Use case 11: A workload that asks for more than is available

Goal: show that the scheduler does not start a workload that does not have enough devices.

Script:

1. In the `research` project, create a Training workload named `too-big` with 4 GPUs.
2. Show that the workload does not run, because the project quota is 2.
3. Delete or stop `too-big` at the end of the demonstration, so it does not remain in the queue.

Line for the audience: "The request stays visible as waiting. It does not take devices from another project."

## Use case 12: An operations view of the workloads

Goal: show that an administrator can see who holds a resource, without opening every Pod.

Script:

1. Open Workload manager → Workloads.
2. Filter by the `research` project, then by `inference-team`.
3. Show workload type, state, and GPU count.
4. Open one workload and show the allocation details.
5. Return to the Projects table and show Allocated GPUs against GPU quota.

If the GPU utilization column shows 0 or an empty value: say that this is expected, because the devices are simulated and there is no real GPU computation to measure.

## Use case 13: Another user, with access to one project

Goal: show that an administrator can create a user and give that user access only to their own team.

Script:

1. Create a local user, if the users screen allows creation without an external identity provider.
2. Give that user a role on the `research` project only.
3. Sign out and sign in as that user.
4. Show that the user sees `research` and cannot submit a workload to `inference-team`.
5. Return to the admin user.

If local user creation is not available on the screen: do not improvise in front of the audience. Show the subject list on the project, and explain that access is set there.

## Use case 14: A policy on a project

Goal: show that an administrator can enforce a value, such as runtime or GPU count, instead of relying on the person who submits the workload.

Short script, only if the policy screen appears in this installation:

1. Open the default policy for workspace or training.
2. Set a rule that prevents a request for more than one GPU in the `research` project.
3. Try to create a workload with 2 GPUs.
4. Show that submission is blocked, or that the value is enforced, according to what the screen shows.

If the policy screen does not appear: skip this. Do not present that as a failure of the demonstration.

## Use case 15: An application calls the model with a team key

Goal: show the daily use of an application developer. The code does not call the model directly. It sends the request to agentgateway with the team key.

The gateway sends the request to a local mock model. The model name in the request is `local-demo`.

Script:

1. In the app, show the API address and the Team A key.
2. Run:

```bash
curl -sk https://gateway.runai.localhost/v1/chat/completions \
  -H 'Authorization: Bearer demo-team-a' \
  -H 'Content-Type: application/json' \
  -d '{"model":"local-demo","messages":[{"role":"user","content":"demo"}],"httpbun":{"content":"agentgateway demo response with enough tokens to count"}}'
```

3. Show status 200, and that the response contains `agentgateway demo response`.

Line for the audience: "Day to day, the application holds a team key. The gateway checks the key, then forwards the request to the model."

## Use case 16: A call with no key is stopped

Goal: show that the gateway requires a key before it forwards a request to the model.

Script:

1. Call the same address with no Authorization header:

```bash
curl -sk -o /dev/null -w '%{http_code}\n' https://gateway.runai.localhost/v1/chat/completions \
  -H 'Content-Type: application/json' \
  -d '{"model":"local-demo","messages":[{"role":"user","content":"demo"}]}'
```

2. Show that the status is 401.
3. In the app, Run gateway demo can also be used. It checks 401 with no key, 200 for team A, and 429 for team B.

What the audience should see: without a key, the request stops at the gateway.

## Use case 17: A team that reaches its token budget

Goal: show that a token budget is enforced on the team, even when the key is valid.

Team B has 40 tokens per minute. The long demonstration response fills that budget quickly.

Script:

1. Repeat the call from use case 15 with `demo-team-b` instead of `demo-team-a`.
2. Show that the first call can succeed.
3. Repeat the call until the status becomes 429.
4. Explain that the budget resets after one minute.

If the gateway demo was already run in the same minute, team B may return 429 on the first call. Wait one minute and run it again.

Line for the audience: "Each team can have its own budget. Team A keeps working while team B is stopped."

## Use case 18: The gateway operator reads the live configuration

Goal: show the day-to-day screen of the person who operates agentgateway. The interface shows what the gateway received. It is read only, because the controller pushes configuration from Kubernetes resources.

Script:

1. Open `https://agentgateway.runai.localhost/ui/`, or click Open agentgateway.
2. Show that the interface loads, and that it shows the active gateway configuration.
3. In a terminal, show the same resources:

```bash
export KUBECONFIG="$HOME/.runai-local/full/kubeconfig"
kubectl -n agentgateway-system get gateway,httproute,agentgatewaybackend,agentgatewaypolicy
```

4. Show:
   - Gateway `agentgateway-proxy` in the PROGRAMMED state
   - HTTPRoute `local-model`
   - Backend `local-model` in the Accepted state
   - Policy `demo-keys` and policy `demo-token-budget`, both Accepted and Attached
5. Show the budgets on the policy:

```bash
kubectl -n agentgateway-system get agentgatewaypolicy demo-token-budget -o jsonpath='{.spec.traffic.rateLimit}{"\n"}'
```

6. Say that a daily change, such as a different budget, is made on the `AgentgatewayPolicy` resource. After the controller updates the gateway, the interface shows the new value.

What the audience should see: the interface and kubectl describe the same gateway. The interface is a window onto the live state.

If the interface does not load: check that the address ends with `/ui/`. The path `/config_dump` is not published, and it returns 404.

## Use case 19: Starting the day on the agent platform

Goal: show what the agent platform owner checks before defining an agent.

Script:

1. Open `https://kagent.runai.localhost`, or click Open kagent.
2. Show that the dashboard loads.
3. In the dashboard, if the screens appear, open the harness list, the model configuration, and the MCP servers.
4. In a terminal, show the same objects:

```bash
export KUBECONFIG="$HOME/.runai-local/full/kubeconfig"
kubectl -n kagent get harnesses,modelconfigs,remotemcpservers
```

5. Show three harnesses: `kagent-default`, `claude-default`, and `codex-default`.
6. Show that `default-model-config` points to OpenAI and the model `gpt-6.1-terra`.
7. Show that both MCP servers, `kagent-api` and `kagent-tool-server`, are Accepted.
8. Say that this installation does not yet have an agent defined. The day starts from these resources, and then an agent is created that uses them.

What the audience should see: kagent already holds the agent's working environment: how it runs, which model it calls, and which tools are available to it.

## Use case 20: What an agent needs in order to answer

Goal: show the limit of a live conversation, without presenting an empty dashboard as a failure.

Script:

1. Leave the kagent dashboard open.
2. Say that a live conversation needs a model provider that can call tools.
3. Show that the agentgateway mock model returns fixed text, so it does not fill that role.
4. If installation ran without `OPENAI_API_KEY`, say that the stored key is a local placeholder, and that the conversation will not answer.
5. If a real `OPENAI_API_KEY` was set before installation, one conversation can be tried. If it does not answer, stop and show the model config and the harness state.

Line for the audience: "The installation prepares kagent and the tools. The agent's answer depends on the model provider."

## Use case 21: Agent Substrate runs the agent in a sandbox

Goal: show the runtime layer. kagent defines the agent. Agent Substrate holds a worker pool and runs each agent in a sandbox.

Script:

1. Run:

```bash
export KUBECONFIG="$HOME/.runai-local/full/kubeconfig"
kubectl get sandboxconfigs.ate.dev
kubectl -n kagent get workerpools.ate.dev
kubectl -n ate-system get pods
kubectl -n kagent get pods
```

2. Show the sandbox named `gvisor-default`.
3. Show the worker pool named `kagent-default`, with Desired `1` and Ready `1`, and that its sandbox is `gvisor-default`.
4. In `ate-system`, show that the control pods are running: `ate-api-server`, `ate-controller`, `atelet`.
5. In `kagent`, show that `kagent-controller`, `kagent-ui`, and a worker-pool pod are running.
6. Say that this Mac has no `/dev/kvm`, so the sandbox is gVisor.

If `kubectl ate` is available after installation, this can be added:

```bash
export PATH="$HOME/.runai-local/full/bin:$PATH"
kubectl ate --help
```

That command only shows that the Agent Substrate tool is installed. The pool state is shown with `kubectl get`.

Line for the audience: "Day to day, the check is that the pool is ready. When an agent runs, it runs on a worker from that pool, inside the sandbox."

## Use case 22: Prometheus at the start of the shift

Goal: show how operations checks that monitoring is scraping the components.

Script:

1. Open `https://prometheus.runai.localhost/graph`, or click Open Prometheus.
2. Open the Targets page.
3. Show that the Run:ai targets are up: `runai-scheduler-default`, `queue-controller`, `project-controller`, `nodepool-controller`, `runai-agent`.
4. Show that `nvidia-dcgm-exporter`, `kubelet`, and `kube-state-metrics` are up.
5. If `kube-scheduler`, `kube-controller-manager`, `kube-etcd`, or `kube-proxy` appear down: say that on this local kind cluster those targets are not opened for scraping. The platform targets are the day-to-day check.

On the live check there were 28 active targets, and 24 of them were up.

The same count can be shown from the API:

```bash
curl -sk https://prometheus.runai.localhost/api/v1/targets \
  | python3 -c 'import json,sys; ts=json.load(sys.stdin)["data"]["activeTargets"]; print(len(ts), "targets", sum(t["health"]=="up" for t in ts), "up")'
```

## Use case 23: A GPU query in Prometheus

Goal: show that operations can ask Prometheus for the capacity the scheduler sees, and for the GPU series the exporter reports.

Script:

1. In the query box, run:

```promql
kube_node_status_capacity{resource="nvidia_com_gpu"}
```

2. Show that the value is 4, on node `runai-full-control-plane`.
3. Run:

```promql
DCGM_FI_DEV_GPU_UTIL
```

4. Show 4 series, with `modelName="NVIDIA-A10"`.
5. Say that the series show that the exporter is reporting. They do not show utilization of real computation, because the devices are simulated.

After use case 6, return to Prometheus and show that the scheduler and queue targets are still up while the workload is running. That is an operations check, not a performance measurement.

## Use case 24: A working day that moves across the products

Goal: show the daily flow on the same installation, with each product in its place.

Duration: about 20 minutes, after the Run:ai resources already exist.

Script:

1. Morning: use case 2, then use case 22. Every screen answers, and the Run:ai targets in Prometheus are up.
2. Administrator: use case 4, if the projects do not exist yet.
3. Researcher: use case 5. Jupyter is running, and the `research` project holds one GPU.
4. Operations: use case 12, then use case 23. See who holds a GPU, and Prometheus still reports 4 devices.
5. Application developer: use case 16, then use case 15. No key returns 401. The team A key returns the response.
6. Gateway operator: use case 18. The policy that stopped the call with no key appears in the interface and in kubectl.
7. Agent platform owner: use case 19, then use case 21. The harness, the model, the tools, and the worker pool are ready.
8. Close with use case 20: a live conversation waits for a model provider.

Line for the audience: "This is the same Mac and the same cluster. Run:ai divides the GPUs. agentgateway receives the model calls. kagent and Agent Substrate prepare the agent runtime. Prometheus shows that these parts are alive."

## Use case 25: Delete and return to a clean Mac

Goal: show that the local installation can be removed.

Script:

1. In the app, click Delete everything, then confirm Delete everything in the dialog.
2. Show that the action removes Run:ai, agentgateway, kagent, Agent Substrate, Docker, and kind, kubectl, and Helm.
3. Homebrew stays on the Mac.
4. After the delete, Check again. If nothing is installed, Delete everything is gray again.

Do not run this in the middle of a demonstration. It closes every local address.

## What not to demonstrate on this installation

| Demonstration | Why not |
| --- | --- |
| MNIST or PyTorch training on a GPU | The official image requires CUDA, and the devices are simulated |
| Measuring training time or GPU utilization | There is no real GPU hardware to measure |
| Distributed training across several nodes | The cluster has one node |
| Inference with Triton or Knative | Knative was not installed, and Triton expects CUDA |
| NIM | The component was not installed |
| Grafana | Disabled in the local installation |
| Editing agentgateway from the interface | The interface shows the configuration the controller pushed. The change is made on the Kubernetes resources |
| A kagent conversation with no model provider | The gateway mock does not call tools, and the local key is not an OpenAI key |
| A cluster across several Macs | The installation builds one local cluster |

## Closing the demonstration

1. Stop or delete every workload that was created.
2. Leave the projects in place if there will be another demonstration the same day.
3. Say again what was real and what was simulated: the interfaces, the quotas, the scheduling, the gateway keys, and the kagent and Agent Substrate configuration are real. The GPUs and the gateway model are simulated. A live agent answer depends on a model provider.

## Common problems during a demonstration

| What you see | What to do |
| --- | --- |
| The browser warns about the certificate | Continue to the site. The certificate was created on this Mac. Accept it separately on each address. |
| The workspace stays Pending | Check that the project received a GPU quota, and that a device is free. |
| The image pull takes a long time | Wait. On the first pull this is normal. That is why images are pulled before the demonstration. |
| Jupyter does not open | Check that the workspace is Running, then CONNECT. |
| A workload with 1 GPU does not run in a new project | The project was created without a quota, or without access for the user. |
| The agentgateway interface does not open | Open the address with `/ui/` at the end. |
| Team B returns 429 immediately | The budget for that minute was already used. Wait one minute. |
| The kagent dashboard opens and the agent does not answer | Check the model config. Without a real model provider, that is the limit of this installation. |
| Prometheus shows some control-plane targets down | On a kind cluster this is expected. Check that the Run:ai, kubelet, and DCGM targets are up. |
| The interface does not come up | Open `ai_lab.local` and check that installation finished. |
| `kubectl` cannot find the cluster | Set `KUBECONFIG` to `$HOME/.runai-local/full/kubeconfig`. After Delete everything, that file is gone. |
