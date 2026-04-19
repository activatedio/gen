# CLAUDE.md

Guidance for Claude Code when working in this repository.

## What this is

`github.com/activatedio/gen` is a small Go library that wraps
[`github.com/dave/jennifer`](https://github.com/dave/jennifer) with a
type-dispatched handler registry for code generation.

Consumers describe *what* to generate as plain Go values ("entries") and register
handlers keyed by the entry's `reflect.Type`. The registry looks up and runs every
handler that matches.

## Core abstractions (all in the root `gen` package)

- **`Registry`** (`jen.go`) — central dispatcher. `NewRegistry()` returns one;
  `WithHandlerEntries(...)` merges handlers in; `Clone()` returns an independent
  copy. Not concurrency-safe for mutation after handlers are wired.
- **`HandlerEntries`** (`jen.go`) — thread-safe builder for a bundle of handlers.
  Mutex-guarded; fluent `AddDirectoryHandler` / `AddFileHandler` /
  `AddStatementHandler` methods return the receiver.
- **`Key`** (`jen.go`) — pairs a `reflect.Type` with a predicate. Build with
  `NewKey[E]()` (always matches) or `NewKeyWithTest[E](func(E) bool)` (matches
  conditionally). Handlers are stored per `reflect.Type`; the predicate filters
  individual entries at dispatch time.
- **Three handler shapes**:
  - `StatementHandler = func(*jen.Statement, Registry, any) *jen.Statement` —
    chained by `BuildStatement`; each receives the previous one's output.
  - `FileHandler = func(*jen.File, Registry, any)` — run against a Jennifer file.
  - `DirectoryHandler = func(dirPath string, Registry, any)` — run with a
    filesystem path that the registry guarantees exists.
- **`WithPackage` interface** (`jen.go`) — `GetPackage() string`. Required for
  entries passed to `RunFilePathHandler`; the registry panics otherwise.
- **`Set[T comparable]`** (`set.go`) — generic mutex-guarded set. `Freeze()` makes
  it immutable (subsequent `Add`/`Remove` panic). `NewFrozenSet(...)` constructs
  one already frozen.
- **Utilities** (`util.go`) — `Check` / `CheckClose` panic on error;
  `WritableFile` opens with `O_TRUNC|O_CREATE|O_RDWR`; `WithFile(pkg, path, fn)`
  creates a Jennifer file, runs `fn`, and writes the result — falling back to
  `NoFormat = true` on an initial write failure.

## Dispatch semantics

- Handlers are keyed by `reflect.TypeOf(entry)`. An entry of type `Foo` will not
  match a handler registered for `*Foo` or vice versa — keep the pointerness
  consistent between `NewKey[E]` and the value you pass in.
- `BuildStatement` applies every matching `StatementHandler` in registration order,
  threading the statement through. Order matters.
- `RunFilePathHandler` ensures the parent directory exists, then routes through
  `WithFile` using the entry's package. Panics if the path exists and is a
  directory, or if the entry doesn't implement `WithPackage`.
- `RunDirectoryPathHandler` creates the directory (0750) if missing, panics if the
  path exists and isn't a directory.
- Failure mode is panic, not error return — this is a generator-at-build-time
  library, not a runtime library.

## Conventions

- Go 1.22, module path `github.com/activatedio/gen`. Sole runtime dep is
  `github.com/dave/jennifer`.
- Exported identifiers carry GoDoc comments; keep that when adding new public API.
- Linting is strict (`.golangci.yml`): `revive`, `gocritic`, `gosec`, `gocyclo`
  min complexity 10, `goconst` min 3 chars / 5 occurrences, and many more.
  Run `make fmt` before committing to apply `goimports` + `gci` + `go fmt`.
- `gci` import ordering: standard → default → `github.com/crossplane` →
  `github.com/crossplane-contrib` → blank → dot.
- CI (`.github/workflows/ci.yaml`) enforces `go mod tidy` cleanliness and
  `golangci-lint v2.2.2`. There is no test job yet — there are currently no
  `_test.go` files in the repo.

## Commands

```bash
make fmt       # goimports + gci + go fmt ./...
make clean     # go clean -testcache
go build ./...
go vet ./...
golangci-lint run
```

A `default.nix` provides a shell with `go` and `gnumake` (`nix-shell`).

## When making changes

- Prefer extending `HandlerEntries` / `Registry` over adding parallel dispatch
  mechanisms — the whole point of the library is a single dispatch model.
- Adding a new handler shape means touching all of: the function type alias, the
  field on `HandlerEntries`, the `Add…Handler` method, the field on `registry`,
  `Clone`, `WithHandlerEntries`, and a `Run…` / `Build…` method on `Registry`.
  Mirror the existing pattern.
- `registry.Clone` deep-copies both the map and each handler slice so the clone
  can be extended via `WithHandlerEntries` without mutating the parent. Preserve
  that when adding new fields.
