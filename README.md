# run:ai.local

Mac installer for the open-source NVIDIA Run:ai platform, published by WAISSSOFT. The current app version is 1.0.12. The check screen requires at least 8 CPUs and 16 GiB of memory before installation starts. The package installs the `run:ai.local` app. The app shows the local architecture, checks this Mac, installs Homebrew, Docker, and the other required tools when they are missing, and then installs the full platform.

## Download

[Download run.ai.local.zip](https://github.com/waisssoftadmin/runai-local/releases/latest/download/run.ai.local.zip)

The zip keeps the package icon. After extracting it, open `run:ai.local.pkg`.

## Install

1. Extract the zip and open `run:ai.local.pkg`.
2. The app opens on the architecture screen.
3. Choose Continue, then Start installation.
4. When installation finishes, the app shows the address, username, and password.

The local interface is `https://runai.localhost`. The certificate is created on this Mac, so the browser may ask to continue to the site.

Delete everything removes Run:ai, Docker Desktop, kind, kubectl, and Helm.

## Demo guide

Use cases and demonstration scripts are in [docs/demo-use-cases.md](docs/demo-use-cases.md) and [docs/demo-use-cases.en.md](docs/demo-use-cases.en.md).

## Build

The build needs the Xcode command line tools.

```bash
./mac/build-installer.sh
```

The package is written to `dist/run:ai.local.pkg`.
