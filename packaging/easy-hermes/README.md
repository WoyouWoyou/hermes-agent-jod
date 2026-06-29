# Easy-Hermes Internal Distribution

Easy-Hermes is the internal desktop distribution of Hermes Agent with CMCC
Moma-AI as the first-run default model provider.

## MVP Scope

- Desktop product name: `Easy-Hermes` for filenames and executables,
  `Easy—Hermes` for in-app display.
- Bundle id / AppUserModelID: `cn.cmcc.easy-hermes`.
- Protocol scheme: `easy-hermes://`.
- Default provider: `cmcc-ai`.
- Display name: `CMCC- Moma-AI`.
- Base URL: `https://moma.cmecloud.cn/v1`.
- API key env var: `CMCC_MOMA_API_KEY`.
- Base URL override env var: `CMCC_MOMA_BASE_URL`.
- No API keys or user credentials are bundled.

## Default Models

The first-run model picker should show these static fallback models even when
the provider `/models` endpoint is unavailable:

- `qwen/qwen3.7-max`
- `ZHIPU/GLM-5.2`
- `minimax/minimax-m3`
- `deepseek-v4-flash`

## Dependency Bundle Strategy

Do not eagerly add every optional dependency before product smoke tests. The
first internal test pass should verify the real workflows the company cares
about, then the bundle should be expanded to cover observed gaps.

Baseline bundle candidates:

- Hermes Agent runtime source at the pinned release commit.
- Python runtime compatible with `pyproject.toml` (`>=3.11,<3.14`).
- `uv` for the target platform.
- Python wheelhouse for core dependencies and the extras needed by tested
  workflows.
- Root npm workspace cache for `apps/desktop`, `apps/shared`, and browser
  tools used by the selected workflows.
- `node-pty` native payload staged by `apps/desktop/scripts/stage-native-deps.cjs`.
- Node.js 22 LTS.
- `ripgrep`.
- Windows PortableGit.
- `ffmpeg` only after confirming the selected build license is acceptable.

## Test Workflow Before Expanding Dependencies

Run the first internal build with the smallest practical bundle, then test:

1. Generate a text report.
2. Generate an Excel workbook.
3. Generate a Word document.
4. Open and inspect generated files from the desktop UI.
5. Record missing Python packages, npm packages, binaries, fonts, or OS tools.
6. Add only the missing dependencies to the offline bundle.
7. Regenerate third-party license notices after dependency changes.

## License Checklist

Keep the upstream MIT license. Before distributing installers internally,
generate and ship:

- `LICENSE` from upstream Hermes Agent.
- npm license report.
- Python package license report.
- Electron / Chromium notices.
- Git for Windows notice and source-offer information if bundled.
- ffmpeg license details if bundled.
- A short internal notice that Easy-Hermes is an internal distribution derived
  from Hermes Agent.
