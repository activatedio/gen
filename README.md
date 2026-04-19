> ## Gen
>
> This is a library to for code generation using Jennifer
>

[![GitHub Workflow Status](https://img.shields.io/github/actions/workflow/status/activatedio/gen/ci.yaml?branch=main&style=flat-square)](https://github.com/activatedio/gen/actions?query=workflow%3ACI)
[![Go Report Card](https://goreportcard.com/badge/github.com/activatedio/gen?style=flat-square)](https://goreportcard.com/report/github.com/activatedio/gen)

# Gen

`gen` is a thin orchestration layer on top of [dave/jennifer](https://github.com/dave/jennifer).
Jennifer gives you a fluent API for emitting Go code; `gen` adds a type-dispatched
`Registry` so multiple code generators can cooperate on the same entry without
knowing about each other.

The model is simple:

- You describe what you want to generate as a plain Go value (an *entry*).
- You register *handlers* keyed by the entry's type.
- You ask the registry to build a statement, write a file, or populate a directory
  for that entry — every handler registered for that type runs.

There are three handler shapes:

| Handler            | Signature                                                         | Use for                                            |
|--------------------|-------------------------------------------------------------------|----------------------------------------------------|
| `StatementHandler` | `func(*jen.Statement, Registry, any) *jen.Statement`              | Building a fragment (a type, a field, a call, …)   |
| `FileHandler`      | `func(*jen.File, Registry, any)`                                  | Adding declarations to a Jennifer file             |
| `DirectoryHandler` | `func(dirPath string, Registry, any)`                             | Emitting multiple files under a directory          |

## Install

```bash
go get github.com/activatedio/gen
```

Requires Go 1.22+.

## Usage

### 1. Define an entry

Any type can be an entry. If you plan to use `RunFilePathHandler`, the entry must
satisfy `WithPackage` (it must expose `GetPackage() string`) so the generated file
can be given a package name.

```go
type Model struct {
    Package string
    Name    string
    Fields  map[string]string // field name -> Go type
}

func (m Model) GetPackage() string { return m.Package }
```

### 2. Register handlers

Handlers are grouped into `HandlerEntries` and added to a `Registry`. A `Key`
identifies the entry type, optionally with a predicate that decides whether the
handler applies to a given value.

```go
import (
    "github.com/activatedio/gen"
    "github.com/dave/jennifer/jen"
)

entries := gen.NewHandlerEntries().
    AddStatementHandler(gen.NewKey[Model](), func(s *jen.Statement, r gen.Registry, e any) *jen.Statement {
        m := e.(Model)
        return s.Id(m.Name)
    }).
    AddFileHandler(gen.NewKey[Model](), func(f *jen.File, r gen.Registry, e any) {
        m := e.(Model)
        fields := make([]jen.Code, 0, len(m.Fields))
        for name, typ := range m.Fields {
            fields = append(fields, jen.Id(name).Id(typ))
        }
        f.Type().Id(m.Name).Struct(fields...)
    })

registry := gen.NewRegistry().WithHandlerEntries(entries)
```

Use `NewKeyWithTest` when only some values of a type should trigger the handler:

```go
gen.NewKeyWithTest(func(m Model) bool { return strings.HasSuffix(m.Name, "DTO") })
```

### 3. Run the registry

```go
m := Model{
    Package: "models",
    Name:    "User",
    Fields:  map[string]string{"ID": "string", "Email": "string"},
}

// Write a single file. Creates parent directories if needed.
registry.RunFilePathHandler("./out/models/user.go", m)

// Or populate a directory with every registered DirectoryHandler for the type.
registry.RunDirectoryPathHandler("./out/models", m)

// Or build a fragment for composition inside another generator.
stmt := registry.BuildStatement(jen.Empty(), m)
```

`RunFilePathHandler` creates a `jen.File` with the entry's package, invokes every
matching `FileHandler`, and writes the result to disk. `BuildStatement` chains every
matching `StatementHandler`, feeding each the statement returned by the previous one.

### 4. Clone to scope handlers

`Registry.Clone()` returns an independent copy so you can add extra handlers for a
sub-scope without mutating the parent.

### Utilities

- `gen.Set[T]` — generic, thread-safe set with `Add`, `Remove`, `Contains`,
  `Intersect`, `Clone`, `Freeze`, `All`, `Len`. `NewFrozenSet(...)` returns an
  immutable set.
- `gen.Check(err)` / `gen.CheckClose(c)` — panic on error; handy in generators where
  failure should abort the whole build.
- `gen.WithFile(pkg, path, func(*jen.File) { ... })` — create, populate, and write
  a Jennifer file in one call.
- `gen.WritableFile(path)` — open a file for truncated read/write.

## Development

```bash
make fmt     # goimports + gci + go fmt
make clean   # clear the test cache
```

CI runs `go mod tidy` verification and `golangci-lint` (see `.golangci.yml`).

A Nix shell is provided for a reproducible toolchain:

```bash
nix-shell
```
