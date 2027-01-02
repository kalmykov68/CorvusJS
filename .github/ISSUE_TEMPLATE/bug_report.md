---
name: Bug report
about: Report a reproducible bug, spec mismatch, crash, or build issue in CorvusJS
title: '[Bug]: '
labels: bug
assignees: ''
---

### Describe the bug
A clear and concise description of what the bug is (e.g., wrong JS evaluation result, memory leak, access violation, or compilation error).

### Reproduction
Please provide a minimal, self-contained snippet that reproduces the issue.

**JavaScript snippet (if applicable):**
```js
// Paste minimal JS code here
```

**Host Pascal snippet (if embedding `TJSEngine` / `TJSWorker` / `TJSEngineRunner`):**
```pascal
// Paste minimal FPC/Lazarus host code here (if relevant)
```

### Expected vs. Actual behavior
* **Expected behavior:** What should happen (e.g., according to ECMAScript spec / Node.js / host API contract).
* **Actual behavior:** What actually happened (include error message, exit code, or stack trace).

### Execution mode
How was the code executed?
- [ ] CLI script (`./JScript file.js` or `-e`)
- [ ] CLI module mode (`./JScript --module file.mjs`)
- [ ] CLI debugger (`./JScript --debug file.js`)
- [ ] Embedded in Pascal/Lazarus (`TJSEngine` / `TJSEngineRunner` / `TJSWorker`)
- [ ] LCL UI example (`ui/CorvusJSui`)
- [ ] Build / compilation issue (`compile.sh` / `compile_windows.sh` / `lazbuild`)

### Environment
* **OS & Architecture:** (e.g., Ubuntu 24.04 x86_64, Windows 11 x64)
* **Free Pascal version:** (e.g., FPC 3.2.2)
* **Lazarus version (if applicable):** (e.g., Lazarus 3.6)
* **CorvusJS commit / release:** (e.g., `main` @ commit hash or release tag)

### Additional context
Add any other context, compiler flags (e.g., `-dDEBUG_GC`, `-gh` heaptrc output), or Test262 test path if applicable.
