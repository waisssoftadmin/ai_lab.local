# Demo guide: run:ai.local

This document describes what can be demonstrated with the local NVIDIA Run:ai installation on a Mac, and how to run each demonstration. The installation runs the full Run:ai platform, version `3.0.30`, open-source agentgateway, kagent, and Agent Substrate, on a local Kubernetes cluster named `runai-full`.

The interface is at `https://runai.localhost`. The `run:ai.local` app shows the login details when installation finishes:

| Field | Value |
| --- | --- |
| Address | `https://runai.localhost` |
| Username | `admin@runai.localhost` |
| Password | `RunaiLocal1!` |

The browser may warn about the local certificate. In the demonstration, continue to the site.

The Hebrew version of this guide is [demo-use-cases.he.md](demo-use-cases.he.md).

## What this installation includes

| Component | What is installed |
| --- | --- |
| Run:ai interface | The full administration interface, including Organization, Workload manager, and settings |
| Cluster | One kind cluster named `runai-full`, with one node |
| GPU | 4 simulated `NVIDIA-A10` devices, with 24564 MiB on each device |
| Scheduling | `kai-resource-management` and `karta` |
| Monitoring | Basic Prometheus, without Grafana |
| Login | Local Keycloak, with one admin user |
| agentgateway | Open-source gateway in the same cluster, with a local mock model, two demo API keys, and a token budget |
| kagent | Agent dashboard at `https://kagent.runai.localhost`, with the default harnesses and worker pool |
| Agent Substrate | Runs each agent in a gVisor sandbox. This Mac has no `/dev/kvm`, so the installer uses gVisor rather than a microVM |

The simulated devices appear to the scheduler as GPUs. They make it possible to demonstrate queues, quotas, allocation, and sharing one device. They do not run CUDA computation on the Mac. This Mac has no physical NVIDIA GPU.

## What to say at the start of every demonstration

Suggested opening:

> This is a local Run:ai installation on one Mac. The platform, the interface, and the scheduler are real. The four GPUs are simulated, so we will see scheduling, quotas, and queues. We will not see model training on NVIDIA hardware.

Do not present the demonstration as proof of training performance, model runtime, or real GPU utilization.

## Limits that decide what can be demonstrated

| Topic | State in this installation | Meaning for the demonstration |
| --- | --- | --- |
| Physical GPU | None | Do not run the training image `kubeflow/pytorch-dist-mnist` as proof of training. That process expects CUDA. |
| Node count | One node | Distributed training across several nodes cannot be demonstrated. |
| Inference | Knative was not installed | Creating an Inference workload and serving a model are not part of the Run:ai demonstration. The agentgateway demonstration uses a local mock model, not a Run:ai inference service. |
| NIM | Not installed | There is no NIM demonstration. |
| Grafana | Disabled | The Run:ai dashboard is available. Grafana is not. |
| Mac resources | At least 8 CPUs and 16 GiB | A weaker Mac stops on the check screen before installation. |
| Network | Required during installation and image pulls | Pull the images used in the demonstration ahead of time. |

## Preparation before a demonstration

1. Confirm that installation finished and that the cluster is Connected.
2. Open `https://runai.localhost` and sign in.
3. Accept the certificate warning once in the demonstration browser.
4. Pull the images ahead of time, so the demonstration does not wait on a download:

```bash
export KUBECONFIG="$HOME/.runai-local/full/kubeconfig"
docker pull jupyter/scipy-notebook
docker pull ubuntu:22.04
```

5. Stop any workloads left from an earlier rehearsal.
6. Prepare two windows: the interface, and a terminal with the kubeconfig above if you want to show the Pods behind the interface.

A short check that the cluster sees 4 GPUs:

```bash
kubectl get nodes -o custom-columns='NAME:.metadata.name,GPU:.status.capacity.nvidia\.com/gpu'
```

The expected result is `4`.

## Shared resources for every script

Create these once, before the audience arrives or at the start of the demonstration.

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

## Suggested demonstration order

| Length | What to show |
| --- | --- |
| 15 minutes | Installation or login, 4 GPUs, a project, Jupyter, one allocated GPU |
| 30 minutes | Everything in the 15-minute run, then a quota, a waiting workload, and releasing the resource |
| 60 minutes | Everything in the 30-minute run, then two projects, GPU sharing, stop and resume, a view of the queue, the agentgateway demo, and the kagent dashboard |

## Use case 1: Local installation through the login screen

Goal: show that the system comes up on a Mac with no existing cluster and no physical GPU.

Duration: 2 minutes if installation has already finished. Installation itself takes longer, so in a live demonstration it is better to show the screens than to wait for the full install.

Script:

1. Open `run:ai.local`.
2. On the architecture screen, show the order: Mac, Docker, containers, cluster, Run:ai.
3. Continue. Show Mac CPUs, Mac memory, disk, registries, and ports.
4. If the installation already exists, show Start installation and Delete everything. If nothing is installed, Delete everything is gray.
5. At the end, open the login details and copy the password.

What the audience should see: a check before installation, installation through success, and a login address.

What not to do: do not start a full installation in front of an audience unless there is time and no need for an immediate result.

## Use case 2: Login and a view of the cluster

Goal: show that the local interface is connected to the cluster, and that there are 4 simulated GPUs.

Script:

1. Open `https://runai.localhost`.
2. Sign in as `admin@runai.localhost`.
3. Open the cluster screen and select `runai-full`.
4. Show that the state is Connected.
5. Show the GPU count, or the node list if the screen shows it.
6. If a terminal is open, run the `kubectl` command from the preparation section and show `4`.

Line for the audience: "The number 4 is what the scheduler sees. These are simulated `NVIDIA-A10` devices."

## Use case 3: Dividing resources between teams

Goal: show that an administrator defines a department, projects, and a GPU quota, and that each project receives only its share.

Script:

1. Create the `demo` department with a quota of 4, if it does not already exist.
2. Create `research` with a quota of 2.
3. Create `inference-team` with a quota of 1.
4. In the Projects table, show both quotas and the Allocated GPUs column at 0.
5. Explain that the quotas add up to 3, and that one device remains outside the two projects.

What the audience should see: the same infrastructure divided between two teams, with a different GPU count for each team.

## Use case 4: A workspace with Jupyter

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

## Use case 5: A training workload scheduled onto a GPU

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

## Use case 6: A queue when the quota is used up

Goal: show that an additional workload is not dropped silently. It waits until a GPU is free.

Preparation: `research` has a quota of 2. `lab1` and `train1` are running, and each holds a GPU.

Script:

1. Create another Training workload named `train2`, in the same project, with the same image and 1 GPU.
2. Show that `train2` stays Pending.
3. Open the workload details and show that it is waiting for a resource.
4. Stop `train1`.
5. Show that `train2` moves to Running without being submitted again.

What the audience should see: the quota is enforced, and the next workload starts when the resource is released.

## Use case 7: Two teams on the same 4 devices

Goal: show that one project does not take the whole cluster.

Preparation: `research` holds 2 GPUs. `inference-team` is empty and its quota is 1.

Script:

1. In `inference-team`, create a Training workload named `team-b1` with 1 GPU, image `ubuntu:22.04`, and command `sleep 3600`.
2. Show that `team-b1` runs, even though `research` is already working.
3. Create a second workload in `inference-team` named `team-b2` with 1 GPU.
4. Show that `team-b2` waits, because the project quota is 1.
5. In the Projects table, show the two rows side by side: quota, allocation, and a waiting workload.

Line for the audience: "The second team received its own quota. The first team does not block it, and the second team also cannot go past its quota."

## Use case 8: Sharing one device between two workloads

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

## Use case 9: Stopping and resuming a workspace

Goal: show that a workspace can be stopped to release a GPU, and started again later.

Script:

1. Confirm that `lab1` is Running and holds a GPU.
2. Stop `lab1` from the workload action menu.
3. Show that the state changed, and that the GPU returned to the project.
4. If a workload is waiting in `research`, show that it starts running.
5. Start `lab1` again, and connect to Jupyter again.

What the audience should see: the resource does not stay held when the researcher is not working.

## Use case 10: A workload that asks for more than is available

Goal: show that the scheduler does not start a workload that does not have enough devices.

Script:

1. In the `research` project, create a Training workload named `too-big` with 4 GPUs.
2. Show that the workload does not run, because the project quota is 2.
3. Delete or stop `too-big` at the end of the demonstration, so it does not remain in the queue.

Line for the audience: "The request stays visible as waiting. It does not fail silently, and it does not take devices from another project."

## Use case 11: An operations view of the workloads

Goal: show that an administrator can see who holds a resource, without opening every Pod.

Script:

1. Open Workload manager → Workloads.
2. Filter by the `research` project, then by `inference-team`.
3. Show workload type, state, and GPU count.
4. Open one workload and show the allocation details.
5. Return to the Projects table and show Allocated GPUs against GPU quota.

If the GPU utilization column shows 0 or an empty value: say that this is expected, because the devices are simulated and there is no real GPU computation to measure.

## Use case 12: Another user, with access to one project

Goal: show that an administrator can create a user and give that user access only to their own team.

Script:

1. Create a local user, if the users screen allows creation without an external identity provider.
2. Give that user a role on the `research` project only.
3. Sign out and sign in as that user.
4. Show that the user sees `research` and cannot submit a workload to `inference-team`.
5. Return to the admin user.

If local user creation is not available on the screen: do not improvise in front of the audience. Show the subject list on the project, and explain that access is set there.

## Use case 13: A policy on a project

Goal: show that an administrator can enforce a value, such as runtime or GPU count, instead of relying on the person who submits the workload.

Short script, only if the policy screen appears in this installation:

1. Open the default policy for workspace or training.
2. Set a rule that prevents a request for more than one GPU in the `research` project.
3. Try to create a workload with 2 GPUs.
4. Show that submission is blocked, or that the value is enforced, according to what the screen shows.

If the policy screen does not appear: skip this. Do not present that as a failure of the demonstration.

## Use case 14: agentgateway, an API key, and a token budget

Goal: show that agentgateway sits in the same local cluster, requires an API key, returns a model response, and stops a team after its token budget.

The gateway does not call a paid model. It sends the request to a local mock model named `httpbun`. The demonstration keys are local demo keys:

| Item | Value |
| --- | --- |
| Gateway | `https://gateway.runai.localhost/v1/chat/completions` |
| Team A key | `demo-team-a` |
| Team B key | `demo-team-b` |

Suggested wording:

> Run:ai schedules the workloads. agentgateway is the entry point for model traffic. A request needs an API key. Each team can have a token budget. This local demo uses a mock model, because the GPUs on this Mac are simulated.

Script:

1. After installation, open `run:ai.local` and show the gateway address and the two keys.
2. Click Run gateway demo. The app checks three results: no key returns 401, team A returns 200, and team B returns 429 after the token budget.
3. To show the same calls in a terminal:

```bash
curl -sk https://gateway.runai.localhost/v1/chat/completions \
  -H 'Content-Type: application/json' \
  -d '{"model":"local-demo","messages":[{"role":"user","content":"demo"}]}'
```

The expected status is 401.

```bash
curl -sk https://gateway.runai.localhost/v1/chat/completions \
  -H 'Authorization: Bearer demo-team-a' \
  -H 'Content-Type: application/json' \
  -d '{"model":"local-demo","messages":[{"role":"user","content":"demo"}],"httpbun":{"content":"agentgateway demo response with enough tokens to count"}}'
```

The expected status is 200, and the response contains `agentgateway demo response`.

4. Repeat the team A call with `demo-team-b` until the status becomes 429. Team B has a small token budget for one minute.

If the gateway demo was already run in the same minute, team B may return 429 on the first call. Wait one minute and run it again.

## Use case 15: kagent and Agent Substrate

Goal: show that kagent and Agent Substrate are installed in the same local cluster, and open the agent dashboard.

The dashboard is `https://kagent.runai.localhost`. The browser may warn about the local certificate. Continue to the site.

Script:

1. In the app, click Open kagent, or open `https://kagent.runai.localhost`.
2. Show that the kagent dashboard loads.
3. Say that kagent defines the agent, and Agent Substrate runs it in a gVisor sandbox.
4. A live conversation needs a model provider that can call tools. The local gateway mock is not that provider. Do not present an empty chat as a failed installation.

## Use case 16: Delete and return to a clean Mac

Goal: show that the local installation can be removed.

Script:

1. In the app, click Delete everything.
2. Show that the action removes Run:ai, agentgateway, kagent, Agent Substrate, Docker, and kind, kubectl, and Helm.
3. Homebrew stays on the Mac.
4. After the delete, Check again. If nothing is installed, Delete everything is gray again.

Do not run this in the middle of an interface demonstration. It closes `https://runai.localhost`.

## What not to demonstrate on this installation

| Demonstration | Why not |
| --- | --- |
| MNIST or PyTorch training on a GPU | The official image requires CUDA, and the devices are simulated |
| Measuring training time or GPU utilization | There is no real GPU hardware to measure |
| Distributed training across several nodes | The cluster has one node |
| Inference with Triton or Knative | Knative was not installed, and Triton expects CUDA |
| NIM | The component was not installed |
| Grafana | Disabled in the local installation |
| A cluster across several Macs | The installation builds one local cluster |

## Closing the demonstration

1. Stop or delete every workload that was created.
2. Leave the projects in place if there will be another demonstration the same day.
3. Say again what was real and what was simulated: the interface, the quotas, and the scheduling are real. The GPUs are simulated.

## Common problems during a demonstration

| What you see | What to do |
| --- | --- |
| The browser warns about the certificate | Continue to the site. The certificate was created on this Mac. |
| The workspace stays Pending | Check that the project received a GPU quota, and that a device is free. |
| The image pull takes a long time | Wait. On the first pull this is normal. That is why images are pulled before the demonstration. |
| Jupyter does not open | Check that the workspace is Running, then CONNECT. |
| A workload with 1 GPU does not run in a new project | The project was created without a quota, or without access for the user. |
| The interface does not come up | Open `run:ai.local` and check that installation finished. |
