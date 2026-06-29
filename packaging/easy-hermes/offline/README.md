# Easy-Hermes Windows Offline Bundle

This folder contains the offline packaging framework for the Windows green build.

Layout:

```text
components.manifest.psd1
lib/
  Manifest.psm1
  Paths.psm1
  HermesAdapter.psm1
  EnvInjector.psm1
  Probe.psm1
  VenvEngine.psm1
  Checksum.psm1
orchestrators/
  build.ps1
  launch.ps1
  depmanager.ps1
launcher/
  launch.ps1
  build-launcher.ps1
```

Build smoke test:

```powershell
powershell -ExecutionPolicy Bypass -File .\orchestrators\build.ps1 -OutputRoot C:\EasyHermes-Offline -SmokeTest
```

Build a single component:

```powershell
powershell -ExecutionPolicy Bypass -File .\orchestrators\build.ps1 -OutputRoot C:\EasyHermes-Offline -Only config
```

Launch from an unpacked bundle:

```powershell
powershell -ExecutionPolicy Bypass -File .\orchestrators\launch.ps1 -Root C:\EasyHermes-Offline
```

Open dependency manager:

```powershell
powershell -ExecutionPolicy Bypass -File .\orchestrators\depmanager.ps1 -Root C:\EasyHermes-Offline
```

The launcher EXE should be built from `launcher\launch.ps1` with `launcher\build-launcher.ps1`.

Large binary payloads such as portable Python, Node, Git, ffmpeg, Playwright, the wheelhouse, model files, and the unpacked Electron app must be supplied on the connected Windows build machine, usually through `-PrebuiltRoot` or pre-existing build outputs. The framework keeps dependency definitions, checks, repair paths, and runtime injection in one place.
