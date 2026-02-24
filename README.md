# GHOST-SHELL

## Trinity Architecture (Omega Specification)

This repository now contains a complete reference implementation of the **Trinity Architecture**:

- **XJSON** (`manifest.xjson`) as the law/contract layer.
- **K'UHUL** (`Kuhul.psm1`) as the compute kernel.
- **PowerShell Shell** (`TrinityShell.psm1`) as orchestration/runtime I/O.
- **Unified launcher** (`trinity.ps1`) to validate, compile, start server, or open REPL.

### Quickstart

```powershell
# Validate manifest
./trinity.ps1 validate -Manifest ./manifest.xjson

# Start server
./trinity.ps1 server -Manifest ./manifest.xjson -Port 8080

# Start REPL
./trinity.ps1 repl -Manifest ./manifest.xjson
```

### File map

- `manifest.xjson` — XJSON contract/manifest/schema/security law.
- `Kuhul.psm1` — pure compute kernel + tensor/memory/control plane.
- `TrinityShell.psm1` — orchestration layer (HTTP, auth, routing, lexicon).
- `trinity.ps1` — unified entrypoint.
