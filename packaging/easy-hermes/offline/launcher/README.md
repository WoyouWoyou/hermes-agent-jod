# Easy-Hermes Offline Launcher

This folder is the standalone launcher package for the Windows green/offline build.

Expected runtime layout:

```text
EasyHermes-Offline/
  Launcher.exe
  packaging/easy-hermes/offline/
    launcher/
      launch.ps1
    orchestrators/
      launch.ps1
      depmanager.ps1
      build.ps1
    lib/
    components.manifest.psd1
  app/
    Easy-Hermes.exe
  hermes-agent/
    hermes_cli/main.py
    venv/
  runtime/
    python/
    node/
    git/
    bin/
  node-tools/
  wheelhouse/
  models/
  playwright/
  config/
```

Run from source:

```powershell
powershell -ExecutionPolicy Bypass -File .\launch.ps1
```

Build `Launcher.exe` on a connected Windows build machine:

```powershell
Install-Module ps2exe -Scope CurrentUser
powershell -ExecutionPolicy Bypass -File .\build-launcher.ps1
```

The launcher delegates to `orchestrators\launch.ps1`. That orchestrator resolves `HERMES_HOME`, injects the offline environment, mirrors `node-tools` to `node`, seeds missing config files, repairs the embedded venv from `wheelhouse` when needed, writes the bootstrap marker, then starts `app\Easy-Hermes.exe`.
