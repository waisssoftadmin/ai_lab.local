# run:ai.local

Mac installer for the open-source NVIDIA Run:ai platform. The package installs the `run:ai.local` app. The app shows the local architecture, checks this Mac, installs Docker and the other required tools when they are missing, and then installs the full platform.

## Download

[Download runai-local.pkg](https://github.com/waisssoftadmin/runai-local/releases/latest/download/runai-local.pkg)

## Install

1. Open `runai-local.pkg`.
2. The app opens on the architecture screen.
3. Choose Continue, then Start installation.
4. When installation finishes, the app shows the address, username, and password.

The local interface is `https://runai.localhost`. The certificate is created on this Mac, so the browser may ask to continue to the site.

Delete everything removes Run:ai, Docker Desktop, kind, kubectl, and Helm.

## Build

The build needs the Xcode command line tools.

```bash
./mac/build-installer.sh
```

The package is written to `dist/RunAI-Local.pkg`.
