# app-package-protocol

Describe a Common Lisp application once and package it for an OS: files by role, icons, desktop entries, services; one backend per package format

A CLOS protocol: generic functions (`src/protocol.lisp`), conditions with
restarts (`src/conditions.lisp`) and an in-memory reference backend
(`src/memory.lisp`).

```lisp
(asdf:load-system "app-package-protocol")
(let ((backend (app-package-protocol:make-memory-backend)))
  (app-package-protocol:store backend "a" 1)
  (app-package-protocol:fetch backend "a")) ; => 1
```

Backends that need other libraries go in their own systems and
repositories, named `app-package-backend-<name>`, each depending on
`app-package-protocol`.

## Develop

```sh
cl-repo test                  # install the dependencies, run the Rove suite
cl-repo version --bump minor  # new API: bump the .asd :version
```

## Publish

`.github/workflows/test.yml` runs the suite on Linux, macOS and Windows.
After a merge to `main`, publish the source package:

```sh
gh workflow run publish-checkout.yml
```
