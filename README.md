# ai_lab.local

<img src="mac/ai-lab-icon.png" alt="ai_lab.local" width="96" />

`ai_lab.local` is local infrastructure for a learning lab and a product demo. It installs one Mac lab with the open-source NVIDIA Run:ai platform, agentgateway, kagent, Agent Substrate, and Prometheus, published by WAISSSOFT.

The current app version is 1.0.25. The package installs the `ai_lab.local` app. The app shows the lab architecture, checks this Mac, installs Homebrew, Docker, and the other required tools when they are missing, and then installs the lab.

## What the lab installs

| Part | What it is for |
| --- | --- |
| Run:ai `3.0.30` | GPU quotas, workspaces, training jobs, and the queue |
| Simulated GPUs | 4 `NVIDIA-A10` devices for scheduling practice. They do not run CUDA on the Mac |
| agentgateway `v1.8.1` | Model API keys, a token budget, and a local mock model |
| kagent `1.1.0` | Agent dashboard, harnesses, model config, and MCP tools |
| Agent Substrate `1.1.0` | Runs each agent in a gVisor sandbox |
| Prometheus | Lab metrics, without Grafana |

The login details screen has a Back button and open buttons for Run:ai, agentgateway, kagent, and Prometheus. The check screen shows the installed version of each component. The check screen requires at least 8 CPUs and 16 GiB of memory before installation starts.

## Download

[Download ai_lab.local.zip](https://github.com/waisssoftadmin/ai_lab.local/releases/latest/download/ai_lab.local.zip)

The zip keeps the package icon. After extracting it, open `ai_lab.local.pkg`.

The package is signed with Developer ID and notarized by Apple.

## Install

1. Extract the zip and open `ai_lab.local.pkg`.
2. The app opens on the architecture screen.
3. Choose Continue, then Start installation.
4. When installation finishes, the app shows the Run:ai login, the agentgateway demo keys, and the addresses of the lab screens.
5. Click Open Run:ai, Open agentgateway, Open kagent, or Open Prometheus.
6. Click Run gateway demo to check the API key, the local model response, and the token budget.

The local interface is `https://runai.localhost`. The agentgateway UI is `https://agentgateway.runai.localhost/ui/`. The gateway demo is `https://gateway.runai.localhost/v1/chat/completions`. The kagent dashboard is `https://kagent.runai.localhost`. Prometheus is `https://prometheus.runai.localhost/graph`. Agent Substrate runs each agent in a gVisor sandbox. The certificate is created on this Mac, so the browser may ask to continue to the site.

A live agent conversation needs a model provider. The local gateway mock does not answer agent tool calls. If `OPENAI_API_KEY` is set before installation, the installer stores that key for kagent.

When every component is already installed, Start installation stays unavailable. Delete everything asks for confirmation, then removes Run:ai, agentgateway, kagent, Agent Substrate, Docker Desktop, kind, kubectl, and Helm.

## Demo guide

Day-to-day use cases for the learning lab and demo are in [docs/demo-use-cases.he.md](docs/demo-use-cases.he.md) and [docs/demo-use-cases.en.md](docs/demo-use-cases.en.md).

The installed versions and configuration of this lab are in [docs/installed-configuration.en.md](docs/installed-configuration.en.md).

## Build

The build needs the Xcode command line tools.

```bash
./mac/build-installer.sh
```

The package is written to `dist/ai_lab.local.pkg`.
