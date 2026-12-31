---
system: app-package-protocol
test-system: app-package-protocol/tests
brief: ../lane-cl-stack-app-package-win-5d08/docs/capabilities/app-package.md
---

# app-package-protocol 0.1.0: the protocol (cl-stack#1465, first slice)

Implement the three systems of this repository so that `app-package-protocol/tests` passes:

- `app-package-protocol`: the description classes and constructors, `application-features`, the backend base class and generic functions with their protocol-level methods, the install tree, `stage-payloads`, `package-result`, the conditions.
- `app-package-protocol/runtime` (package `app-package-runtime`): the layout lookup. ASDF/UIOP only; it must not depend on `app-package-protocol`.
- `app-package-protocol/bundle`: `bundle-command`, `bundle-application`, on process-protocol.

The brief's sections "The description" to "Conditions" are the specification; the backend sections (`.deb`, macOS, Windows) are other repositories and not part of this slice. `tests/` is the sealed contract. `src/package.lisp`, `src/protocol.lisp`, `src/runtime.lisp` and `src/bundle.lisp` are a skeleton (exports, the base class, the generic functions): keep every exported name and every generic function's lambda list and method combination; you may move the forms, add files and add exports. Update the `.asd` (components, dependency versions as `(:version "name" "x.y.z")` floors of what `cl-repo sync` installs today) and rewrite `README.md` for the real API (the scaffold's text is a placeholder).

## Details the tests rely on (they refine the brief; they do not change it)

- Constructors check types with `check-type` or an equivalent that signals `type-error`: a name that does not match `[a-z0-9][a-z0-9+.-]+`, a missing or non-string version, a role outside `+payload-roles+`, an entry-point kind, a service scope, start or restart, a hook phase or shell outside their sets, a signing identity that is not a `stack-secrets:secret-ref`. A literal payload (string or octets source) without `:destination` is an `error`.
- A payload source is a directory when its pathname has no name component; a string source is literal content, never a path.
- `application-problem` is made with `(make-condition 'application-problem :kind k :subject s :message m)`; `unsupported-feature` with `:name :subject :backend :reason`. Both initarg sets are part of the interface: backends make these objects.
- `application-problems` on `package-backend` returns the target-independent problems in the order of the brief's list. One problem per offending subject. The executable of an entry point is looked up among the files the `:program` payloads will stage.
- `unsupported-features` on `package-backend`: the used features (in `application-features` order) that are not in `backend-capabilities`. The report of an `unsupported-feature` contains the feature's name in lower case and the backend's format; the report of `invalid-application` names the application.
- `validate-application` returns T also when it only warned.
- `build-package`'s `:around` method on `package-backend` calls the primary method with `:output-directory` a directory pathname that exists, after validation and the `package-exists` check (the file name is `package-file-name`). `package-exists-path` is the existing file. With `continue` the primary method runs and replaces the file.
- `tree-add-directory` on a path that is already a directory sets its mode. A file added where a directory or a file is, or a directory where a file is: `duplicate-tree-path`.
- `tree-entry-size` of a pathname-backed entry is the file's length; of a directory, 0.
- `write-tree` creates empty directories too.
- `stage-payloads` writes the layout file with mode `#o644`; `:roles` has an entry for every role, each the role's directory relative to the `:program` directory, ending in `/` unless empty.
- `package-result-checksum` takes `:algorithm` as crypto-protocol's `digest` does (`:sha256`, `:md5`).
- `sign-package` on `package-backend`: `package-unsupported-operation` with operation `:sign`.
- `bundle-command`'s `--output` value is OUTPUT as given when it is a string, else its native namestring. `bundle-application`'s `use-value` returns the given directory as it is.
- `app-package-runtime:resource-path` does not check that the file exists.
- The host architecture string is `"amd64"` on x86-64 and `"arm64"` on ARM64.

## Working rules (workspace)

- Lisp files (`.lisp`, `.asd`) are read and edited with the `lisp-code` MCP tools only (`source-*`, `edit`); paths are relative to the workspace root `D:\work\cl-workspace`, so this repository is `lane-app-package-protocol-app-package-win-5d08/…`. No Edit, Write or sed on Lisp files, no generic grep over them.
- One live image for the loop: `repl-spawn` with a connection name of your own (prefix `app-package-`), `directory` this repository, `command` `cl-repo run -- ros +Q run --`; pass `connection` on every call; `repl-compile` changed forms and rerun the focused test there. Bind `*standard-output*` to a broadcast stream around `asdf:load-system` so compile output does not fill the reply. Disconnect with `kill` before you return.
- Shell commands run through `pwsh D:\work\cl-workspace\scripts\run_cmd.ps1 -- …` (PowerShell, not Git Bash). `cl-repo` is the `.cmd` on PATH. Do not commit, push or open PRs: the coordinator does.
- Own stack first: cl-stack-pathlib for file access where it fits, compression-protocol, crypto-protocol/digest, image-protocol, secrets-protocol/store, process-protocol. Only what those systems export; no `pkg::internal`. No new third-party dependencies. No private archive, digest, image or process code.
- Errors are conditions with the restarts the brief names (skill cl-stack-conditions). Docstrings on every exported function.
- Install nothing on the machine. Do not touch `tests/`, this file or the brief.
