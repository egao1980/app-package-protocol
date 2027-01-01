# app-package-protocol

Describe a Common Lisp application once and package it for an OS: files by role, icons, desktop entries, services; one backend per package format.

A description is plain data. A backend turns it into an install tree in memory and writes that as a package, so a `.deb` can be made on Windows. The executable itself comes from `cl-repo bundle`.

| System | Package | Holds |
|--------|---------|-------|
| `app-package-protocol` | `app-package-protocol` (nickname `stack-app-package`) | description, features, install tree, backend protocol, conditions |
| `app-package-protocol/bundle` | same | `bundle-command`, `bundle-application`: run `cl-repo bundle` |
| `app-package-protocol/runtime` | `app-package-runtime` | what the packaged application loads to find its files; ASDF/UIOP only |

Backends are systems of their own, named `app-package-backend-<target>`. The user also loads a PNG codec (`image-backend-lisp`) when the description has icons, and a process-protocol backend for `/bundle`.

## Describe an application

```lisp
(use-package :app-package-protocol)

(defparameter *hello*
  (make-application
   :name "hello" :version "1.2.3" :vendor "Example Org"
   :payloads (list (make-payload :source #p"dist/hello/" :role :program)
                   (make-payload :source #p"www/" :role :resource
                                 :destination "www/"))
   :entry-points (list (make-entry-point :name "hello" :executable "hello"
                                         :kind :gui))
   :icons (make-icon-set :sources (list #p"icon-512.png"))
   :desktop-entry (make-desktop-entry :categories '("Utility"))
   :services (list (make-service :name "hello-daemon" :entry-point "hello"
                                 :arguments '("--serve")
                                 :restart :on-failure))))
```

A value of the wrong type is a `type-error` at construction. A payload source is a directory (a pathname without a name), a file, or literal content (a string or octets). The first entry point is the primary one.

## Package it

```lisp
(build-package *hello* backend :output-directory #p"packages/")   ; => a package-result
```

`build-package` warns about each feature the backend cannot express (`unsupported-feature`), refuses a description with problems (`invalid-application`) and does not replace an existing package (`package-exists`) unless `:overwrite` is true. A package that is a directory is removed before the new one is written, so no file of the old one stays. `application-features`, `unsupported-features`, `application-problems` and `validate-application` give the same answers without building.

A result has `package-result-path`, `-size`, `-checksum`, `-format`, `-paths`. `sign-package` is part of the protocol; the default method signals `package-unsupported-operation`.

## Write a backend

Subclass `package-backend` and define `backend-format`, `backend-os`, `backend-capabilities`, `role-directory` (for every role in `+payload-roles+`), `package-file-name`, `stage-application` and the primary method of `build-package`:

```lisp
(defmethod stage-application (application (backend my-backend))
  (let ((tree (stage-payloads application backend)))   ; payloads and the layout file
    (tree-add-file tree "META" (application-version application))
    tree))

(defmethod build-package (application (backend my-backend)
                          &key output-directory overwrite)
  (declare (ignore overwrite))       ; the :around method has checked it
  (let ((tree (stage-application application backend))
        (path (merge-pathnames (package-file-name application backend)
                               output-directory)))
    (stack-pathlib:write-bytes
     path (compression-protocol:write-archive-bytes
           (tree-archive-entries tree) :format :tar))
    (make-package-result :path path :application application
                         :backend backend :tree tree)))
```

- A backend's own checks are an `append` method of `application-problems`. Specialise only its backend argument: then they come after the protocol's.
- `entry-point-path` is the path in the package of an entry point's executable (`.exe` with a `:windows` backend).
- `entry-point-bundle` says what `cl-repo bundle` recorded about that executable: console or GUI, libraries, helpers.
- `icon-png` makes any icon size from the one source set; `icon-set-largest-size` says how far to go.

The **install tree** holds files with modes on any host: `make-install-tree`, `tree-add-file` (octets, a string as UTF-8, or a pathname read when needed), `tree-add-directory`, `tree-entries`, `tree-entry`, `tree-file-string`, `tree-archive-entries`, `write-tree`. Paths are relative and `/`-separated.

## Find the files at run time

`stage-payloads` puts a layout file, `app-package.sexp`, beside the executable. The application loads `app-package-protocol/runtime`:

```lisp
(app-package-runtime:installed-p)
(app-package-runtime:role-directory :resource)          ; NIL when not installed
(app-package-runtime:resource-path "www/index.html")
(app-package-runtime:resource-path "my-helper" :role :helper)
```

In tests and development, bind `app-package-runtime:*layout-directory*` to the directory of a layout file.

## Build the executable

```lisp
(bundle-application "hello" :directory #p"/src/hello/")   ; runs cl-repo bundle => …/dist/hello/
(bundle-application "hello" :directory #p"/src/hello/" :gui t)   ; a windowed program: no console on Windows
```

It returns the directory that `cl-repo` names, whatever the bundle is called. `:gui t` needs `cl-repo` 0.57.0 or later; without it the system's `.asd` decides.

`cl-repo` 0.57.0 and later describe the bundle in `bundle.sexp` ([the format](https://github.com/egao1980/cl-repository/blob/main/docs/reference.md#what-is-in-the-directory)):

```lisp
(getf (bundle-manifest #p"/src/hello/dist/hello/") :application-type)   ; => :GUI
(getf (bundle-manifest #p"/src/hello/dist/hello/") :helpers)            ; => ("cl-stack-webview-helper.exe")
(entry-point-bundle entry-point application backend)   ; the manifest of the bundle an entry point runs, or NIL
```

**A world for the browser.** With `:target` the program is a [Miser](https://github.com/egao1980/miser) world that runs in a web worker, in place of an executable (`cl-repo` 0.59.0 or later; [what it needs](https://github.com/egao1980/cl-repository/blob/main/docs/reference.md#a-miser-world-for-the-browser)). [`app-package-backend-pwa`](https://github.com/egao1980/app-package-backend-pwa) makes an installable web application from it:

```lisp
(bundle-application "my-app" :directory #p"/src/my-app/"
                             :target "emscripten/wasm32" :miser #p"/src/miser/"   ; a built checkout
                             :work #p"/tmp/my-app-build/")   ; keeps the compiled files for the next time
```

Its manifest has no `:executable` but a `:world`, which is then the `:executable` of the entry point: `(make-entry-point :name "my-app" :executable "app.mir" :kind :gui)`. `:asdf` and `:strip-level` are passed on too.

`bundle-manifest` returns NIL for a directory without one (an older `cl-repo`, another tool): it can be packaged all the same. Helper programs that `cl-repo` copied beside their library are in the `:program` payload already; they need no `:helper` payload.

On Windows `cl-repo` is a `.cmd`, which cannot be started by its bare name: pass `:cl-repo (process-protocol:find-program "cl-repo.cmd")`.

## Conditions

Errors are `app-package-error`; `unsupported-feature` is a `warning`.

| Condition | Restarts |
|-----------|----------|
| `invalid-application` (holds `application-problem` objects) | `continue`: go on |
| `unsupported-feature` | `muffle-warning` |
| `invalid-tree-path` | |
| `duplicate-tree-path` | `continue`: replace the entry |
| `missing-payload-source` | `use-value`: another source; `continue`: leave the payload out |
| `package-exists` | `continue`: replace the file |
| `package-unsupported-operation` | |
| `bundle-failed` | `retry`; `use-value`: a directory that holds the bundle |
| `invalid-bundle-manifest` (a `bundle.sexp` that cannot be read, or of a newer format) | |

## Develop

```sh
cl-repo test                  # install the dependencies, run the Rove suite
cl-repo version --bump minor  # new API: bump the .asd :version
```

`.github/workflows/test.yml` runs the suite. After a merge to `main`, `gh workflow run publish-checkout.yml` publishes the source package.
