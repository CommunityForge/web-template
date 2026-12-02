This file is the reference for the whole repo; `README.md` is a short human-facing intro and does
not repeat any of it.

Where a unit's file and this one disagree, the unit's file wins inside that unit.

**Doc convention**: `AGENTS.md` holds the content. `CLAUDE.md` beside it is a one-line `@AGENTS.md`
import and must stay that way — never write content into a `CLAUDE.md`.

## Learning more about Effect

Before writing any Effect code, first read `node_modules/effect/AGENTS.md` **completely**, and
follow the links in the file when required.

If you need to learn more about particular Effect apis and concepts that the guide doesn't cover,
search through the source code in `node_modules/effect/src`.

`effect` is a root dev dependency (`catalog:effect`) only so those two paths resolve from the repo
root; every workspace unit declares its own dependency as well.

## Platform skills

Supabase is the platform: `supabase/config.toml` enables Postgres, Auth, Storage and Realtime, and
runs them locally on the stack engine (`[experimental] stack`; see "The local app"). The
repo reaches it through two units only: `packages/supabase` (the supabase-js client, the `Auth`
adapter, and the claim decoding `apps/server` uses) and `packages/db` (Postgres, DDL, exposure
audit, repositories). Storage and Realtime have no binding yet; a change that needs one adds a
module to `packages/supabase`.

Load the routed skills when **planning** a change that touches an area, as well as when writing its
code:

| A change touches                                        | Load                                              |
| ------------------------------------------------------- | ------------------------------------------------- |
| Stored, shared or owned data; tables, policies, queries | `supabase-postgres-best-practices` and `supabase` |
| Sign-in, sessions, tokens, files, live updates          | `supabase`                                        |
| Screens and client state                                | `effect-atom-react`, plus `shadcn` for components |

Where a skill and a unit's `AGENTS.md` disagree, the unit wins. The main case: a schema change is
always a `packages/db` migration, never the Supabase CLI's migration commands.

The skills inform your reasoning. The person you work with hears product language only.

## Commands

Every command in this file assumes the dev shell (`direnv allow`, or `nix develop -c <cmd>`). Node,
pnpm, oxlint, oxfmt, tsgolint and typos all come from Nix rather than npm, so there is one source of
truth for tool versions and no native postinstall to run inside the build sandbox. Consequently
there is no `packageManager` field and no `.nvmrc`.

| Command                    | What it does                                                                                 |
| -------------------------- | -------------------------------------------------------------------------------------------- |
| `nix flake check`          | Every check: `formatting`, `spellcheck`, `actionlint`, `psparse`, and a build of every unit  |
| `bin/align-probe.sh`       | Read-only `key=value` facts about where the project stands; what `/Align` reasons from       |
| `bin/test-align-probe.sh`  | The probe's fixture suite: throwaway repos and a fake `gh`, run by hand like `test-hooks.sh` |
| `bin/test-session-sync.sh` | The new-chat sync hook's fixture suite: throwaway repos with a local "GitHub", run by hand   |
| `nix run .#dev`            | This checkout's whole local app on its own ports; see "The local app"                        |
| `nix build .#<unit>`       | Reproducible build of one unit; its `checkPhase` re-runs check/test/lint                     |

### Formatting

`tsx` is a root dev dependency so `src/bin/*.ts` entry points (`packages/db/src/bin/migrate.ts`,
`apps/server`'s dev launcher) run without a build: `pnpm exec tsx <file>`.

oxfmt is not JS/TS-only — its treefmt module claims `*.md`, `*.yaml`, `*.json`, `*.jsonc`, `*.css`
and `*.html` as well, so Markdown and YAML in this repo are formatted, not free-form. Do not
hand-wrap Markdown; let `nix fmt` do it.

### Git hooks

Entering the dev shell installs two git hooks and writes `.pre-commit-config.yaml`, a link into the
Nix store that describes them. `.pre-commit-config.yaml` is generated and ignored, never committed —
the store path changes with every flake bump and every hook change, so a tracked copy is a dirty
tree in every checkout on a different lock. The hooks are `nix fmt` at commit, and
`bin/pre-push-check.sh` at push. The push gate runs the cheap checks only — formatting, spelling,
workflow lint — ON PURPOSE: `nix flake check` also builds every unit, which CI does on the pull
request anyway and which takes longer on one core than a push can wait. A commit whose files the
formatter changed fails once; stage the reformatted files and commit again.

CI mirrors the split. `check.yml` runs `nix flake check` in one job on every pull request and on
`main`, where it also saves the whole Nix store to the Actions cache that every later Check, Preview
and Deploy job restores from, so a job builds only what its commit changed. `deploy.yml` runs after
Check passes on `main` and, on that same commit, migrates the production database (then audits it)
and deploys; a failed migration or audit stops the deploy.

## The local app

`nix run .#dev`, the `app` entry in `.claude/launch.json`, runs THIS CHECKOUT's whole app: the
screen, the API behind its `/api` proxy, and this checkout's own local Supabase. Several checkouts
(other projects, worktrees) run side by side, each on its own ports. A desktop chat starts it
through `preview_start`, the one route outside the Bash sandbox, which can bind no port and stop no
process.

- **Ports.** The screen takes the port the panel assigns (`autoPort`: 5173 when free, the next free
  one otherwise, handed over in `PORT`); outside the panel, and for the API always, ports are derived
  from the checkout path in 4000-9999, out of the 10000-32767 Supabase takes its own from, so every
  launcher agrees. `nix/local.nix` holds that rule and every value the launchers export. The screen
  and the API bind `127.0.0.1` alone. Sign-in redirects allow any loopback port (`config.toml`'s
  `additional_redirect_urls`).
- **`dev` in the dev shell** is the app itself, on the ports its caller names in `PORT` and
  `API_PORT`; it derives neither and installs nothing. `nix run .#dev` derives this checkout's
  ports and runs `pnpm install` before it. OpenForge's Preview (`openforge.json`) runs `dev` after
  its own install steps, on ports OpenForge assigns.
- **Database.** Supabase's stack engine on the native runtime: every service a host process, no
  Docker. One stack per checkout and git branch, its ports allocated and remembered by the CLI, its
  data in `~/.supabase/stacks/`; services start on first use and stop after a minute idle. The
  launchers read its addresses from `supabase status --env`. `supabase stop` stops it, and
  `supabase stack destroy` deletes it and its data. The first start downloads about 360 MB.
- **Supported hosts.** macOS 14+ on Apple silicon; Linux with glibc 2.35+ (WSL Ubuntu 22.04+).
  Elsewhere the launcher stops and says so: NEEDS YOU, since only the person can change machine.
- **Restart.** Start order: `pnpm install` (`nix run .#dev` alone), platform check, stop this
  checkout's previous run, screen, Supabase, migrations, API. A restart stops only processes of this checkout (pids in
  `.dev-app.pids`, and listeners on its own ports running from inside it), never another project's,
  so calling it again is always safe. A port held by something else is a refused start naming it.
- **Live vs restart.** A screen edit shows at once. An API edit restarts the API by itself, and the
  page shows it after a refresh. A change to the database schema, dependencies or any `.nix` file
  needs the app restarted: `preview_stop`, then `preview_start {name: "app"}`.
- **Logs** carry `[dev]`, `[web]`, `[api]` and `[db]` prefixes; `preview_logs` with `search` picks
  one. `[dev]` names the screen and API ports.
- **Supabase outlives the app** ON PURPOSE: it is the slow piece to bring back, and its idle
  services stop themselves.

`nix run .#frontend-dev` and `nix run .#server-dev` remain the single-unit loops; the API ones need
this checkout's Supabase running and say so when it is not.

## Layout

```
supabase/                Supabase CLI project: `config.toml`, `seed.sql` (auth.* only; DDL is packages/db's)
openforge.json           OpenForge's manifest: the template's name, its Preview, the build Step's instructions
```

The units, each with an `AGENTS.md` recording only what is specific to it:

| Unit                | Is                                                                                                                |
| ------------------- | ----------------------------------------------------------------------------------------------------------------- |
| `packages/domain`   | The contracts a client and the server agree on; depends on `effect` alone                                         |
| `packages/db`       | Postgres client, DDL, exposure audit, repositories, and the tstyche drift gate                                    |
| `packages/supabase` | Effect bindings for `supabase-js`: client, `Auth` adapter, claim decoding                                         |
| `apps/frontend`     | Vite + React SPA, a bundler-built leaf                                                                            |
| `apps/server`       | The HTTP API implementing `domain`: a `tsc`-emitting Node app and the Cloudflare Worker serving the SPA beside it |

`tsconfig.base.json` uses `${configDir}` templating, which is why every leaf tsconfig is six lines
with no path overrides.

## Repo-wide rules

- **Every dependency shared across units resolves through `catalog:`, `catalog:effect`, or
  `workspace:`; unit-local dependencies may pin ordinary ranges** (the frontend's React stack and
  the root's Babel toolchain do). The catalogs are what keep the shared tree coherent as the repo
  grows, and they make `pnpm add <pkg>` the wrong command: edit the manifest — and the catalog in
  `pnpm-workspace.yaml` for a shared dependency — then install. The named `effect` catalog pins the
  whole Effect line to one release so it moves in lockstep; bump every entry together, and keep
  `@effect/vitest`'s vitest peer range satisfied by the `vitest` catalog entry.
- **Never add `eslint`, `eslint-config-next`, or typescript-eslint.** The repo runs `typescript@7`
  (Effect's tsgo build) and typescript-eslint hard-refuses to load against it.
- Notable consequences: `typescript/array-type` is `generic` (`Array<T>`, not `T[]`),
  `typescript/consistent-type-imports` wants inline `type` specifiers, and `eslint/no-console` is an
  error outside `**/test/**` and `**/scripts/**`. `no-explicit-any` being off is not permission to
  use `any`: casts and `any` are avoided by convention, and a rule disabled for generator/namespace
  ergonomics is not an exemption.
- **`.oxlintrc.json` lives only at the root**, and oxlint resolves `overrides.files` globs relative
  to the config file's directory. Per-unit `.nix` files therefore pull `../../.oxlintrc.json` into
  the build sandbox. All lint lanes pass `--disable-nested-config` so oxlint does not discover
  `.repos/effect/.oxlintrc.json`, which declares an uninstalled JS plugin.
- **British spellings fail `nix flake check`.** `typos` runs with `default.locale = "en-us"` over
  everything except `.repos/`, `pnpm-lock.yaml` and `flake.lock`.

## Import style

**Every import binds a namespace: `import * as Name from "specifier"`.** `Name` is PascalCase
derived from the module, not from what it exports — `@/components/ui/dropdown-menu` is
`DropdownMenu`, `@/lib/browser-storage` is `BrowserStorage`, `../theme.ts` is `Theme`. Member access
carries the prefix even when that reads redundantly: `Button.Button`, `Input.Input`, `App.App`. The
prefix is the point — it says where a name came from without a jump to the import block, and it is
what keeps a module free to add exports without colliding with its consumers' locals.

The rule has a consequence worth stating outright: **do not `export default`.** A default import
cannot be namespace-qualified, so a default export puts the module permanently outside the
convention. The one standing exception is a tstyche template (`test/**/*.tst.ts`), which tstyche
reads from the default export — a tool contract, like case 3 below.

Unqualified is correct in four cases, and only these:

1. **Test DSL** — `@effect/vitest` (`describe`/`it`/`expect`), `@effect/vitest/utils`
   (`strictEqual`), `@testing-library/react` (`render`/`fireEvent`/`waitFor`/`within`), and
   `vitest/config` (`defineConfig`/`mergeConfig`). These read as syntax at a call site that is
   nothing but call sites; a prefix on every assertion line buys nothing.
2. **`effect/Function`** — `pipe`, `identity`, `flow`, `dual`, `constVoid`.
3. **Third-party modules that only offer a default export** — `@tailwindcss/vite`,
   `@vitejs/plugin-react`. A namespace object is not callable, so this is a language limit rather
   than a preference.
4. **Bare side-effect imports** — `import "@/index.css"`.

A namespace whose members are all used in type position needs `import type * as Name` —
`typescript/consistent-type-imports` is an error and does not care that the import is a namespace.
`ModeToggle.tsx` is the frontend's worked example.

`vite.config.ts`, `vitest.config.ts`, `vitest.shared.ts` and `vitest.setup.ts` are covered entirely
by cases 1 and 3, so they need nothing.

**`apps/frontend/src/components/ui/**` is exempt.** Those files are vendored shadcn output —
`.oxlintrc.json` already carves them out under a `// Managed by shadcn` override for the same
reason. Leave their internals in upstream form; everything importing _from_ them still does so
qualified.

`tsconfig.base.json`'s `namespaceImportPackages` steers the language service's auto-imports toward
this form. It matches package names only, so the `@/*` alias and relative specifiers are on you.

## Effect code

The four Effect units (`domain`, `db`, `supabase`, `server`) share these, and a new module that
breaks one reads as the odd one out:

- **No mutation.** No `let`, no `for`, no `.push`, no `.forEach`. Build with `pipe` and
  `effect/Array`; a batch of effects is `Effect.forEach`, not a loop. Where a module's name collides
  with a JavaScript built-in, the module takes the plain name and the built-in is written
  `globalThis.X` — `import * as Array from "effect/Array"` alongside `globalThis.Array<T>`.
- **`Effect.fn("<Service>.<method>")` over a returned `Effect.gen`.** `Effect.gen` is fine inside a
  service's `make` or a group's builder; a method may not _return_ a bare `Effect.gen`. `Effect.fn`
  wraps it and names the span in the same stroke; a method built as a pipeline ends with
  `Effect.withSpan("<Service>.<method>")`.
- **Errors are values.** `Schema.TaggedError` for every failure; no `throw`, no `try`/`catch`. A
  promise boundary is `Effect.tryPromise` with a `catch` that maps to a tagged error. A method's
  error channel is written out in full and never widened to `unknown`.
- **Model in `Schema`.** Sum types are `Schema.Union` of tagged members or `Data.TaggedEnum` — never
  a `kind` field beside correlated optionals, never a boolean standing in for a variant, never a
  hand-written `_tag`. If a docstring asserts an invariant, the type enforces it.
- **Lift nullish.** `Option.fromNullishOr` and match, including at driver and SDK boundaries.
- **Layers read config; they are not functions of it.** Every layer looks its values up through the
  ambient `ConfigProvider`. No `Config.withDefault`: the launcher names every value, and a missing
  one fails fast.
- **Identifiers are fully qualified**: `"@replaceme/<pkg>/<Module>"` on every `Schema.Class`,
  `TaggedError` and `Context.Service`, with a folder carried (`"@replaceme/domain/TopLevel/Api"`).
- **Every `@since` reads `0.0.0`**, uniformly, because nothing is published and the tag has no
  referent yet. A full JSDoc block on every public export, with `@since` and `@category`.
- **A docblock states what is true of this file now and cites no other file.** Invariants and
  non-obvious constraints only: no changelogs, no arguments with a prior version, no cross-file
  citations, no unverified `TODO`. Load-bearing words are set in CAPS (`REQUEST-scoped`,
  `ON PURPOSE`) to mark the sentence a reader must not skim past.

## Tests

- **`sequence.concurrent` is on**, so tests within a file run at the same time.
- **`globals` is not set**, so libraries that rely on implicit global hooks do not get them —
  `@testing-library/react` never registers its automatic `afterEach(cleanup)`, for one.
- Collection is `test/**/*.test.ts` per unit. `exclude` **replaces** Vitest's default list rather
  than extending it, which is why `**/node_modules/**` and `**/dist/**` are restated there.
- Tests import `describe`/`it` from `@effect/vitest`, not from `vitest`. Assertion helpers come from
  `@effect/vitest/utils` (`strictEqual`, `deepStrictEqual`, `assertSome`, ...). Swap a layer where
  the instinct is to mock; assert a failure through `Effect.flip`.
- `test/**/*.tst.ts` are tstyche type tests, run by `pnpm test:types` and invisible to vitest.
  `pnpm test:types` is part of the gate beside `check`, `lint` and `test`.

Its `paths` block resolves every workspace package regardless of declared dependencies —
deliberately, as the escape hatch for `internal/*` and cyclic test dependencies. The cost is that
`pnpm check` will not catch a test importing a package its unit does not depend on. Vitest will.

## Adding a package

1. Copy `packages/lib` to `packages/<name>` and rename it in `package.json` and `<name>.nix`.
2. Add `{ "path": "packages/<name>" }` to `tsconfig.packages.json`.
3. Add `./packages/<name>/<name>.nix` to `imports` in `flake.nix`.
4. If it has tests importing other workspace packages, add its `paths` entries to
   `tsconfig.tests.json`.

That is the whole checklist — `pnpm-workspace.yaml` and `vitest.config.ts` glob `packages/*`
already.

The placeholder tokens a fork renames are exactly four; README.md carries the recipe.

### Project references are not optional

A unit's `tsconfig.json` must declare `references` mirroring its `workspace:` dependencies. Package
`exports` point at source (`./src/index.ts`), so without a reference TypeScript pulls the
dependency's `.ts` files in as inputs of _your_ project — losing build ordering, ignoring the
dependency's own compilerOptions, and violating `rootDir`. With the reference, the
source-of-project-reference redirect makes it consume `dist/*.d.ts` and `tsc -b` builds the
dependency first. Confirm which happened by grepping the consumer's `tsconfig.tsbuildinfo` for the
dependency: `dist/*.d.ts` is correct, `src/*.ts` is not.

## Adding an app

For a bundler-built frontend (Vite/React), the app is a **leaf, not a project reference**: set
`composite: false`, `declaration: false`, `noEmit: true`, `moduleResolution: "bundler"`,
`rootDir: null`, `include: ["src", "vite.config.ts"]`, and build with `vite build`. The bundler
resolves workspace dependencies itself, so leave it out of `tsconfig.apps.json`'s `references`.
`apps/frontend` is the worked example.

For a `tsc`-emitting Node app, treat it exactly like a package and add it to `tsconfig.apps.json`.
Be aware that `pnpm deploy` does **not** apply `publishConfig`, so a deployed app's copy of a
workspace dependency keeps its source-first `exports` and will fail at runtime with
`ERR_MODULE_NOT_FOUND`. Bundle the app, or rewrite the manifests on the way out. `apps/server` does
the former for its Worker entry point: a build tool used by one unit is a devDependency of that
unit, as `esbuild` is (through the root `catalog:`, pinned to the esbuild Vite already resolves),
rather than a dev-shell tool, because it is a build input of one unit and not something a human
runs.

## Nix builds

Each unit's `<name>.nix` declares its own dependency closure twice: `pnpmWorkspaces` (which
workspace projects to fetch) and `extraSrcs` (which files to expose). `buildPnpmPackage` narrows
`pnpm-workspace.yaml` to just those projects before fetching, so a unit's fixed-output hash depends
only on its own closure rather than the whole repo's.

`extraSrcs` lists files explicitly rather than passing a bare directory: a bare directory sweeps
`node_modules/` and a stale `dist/` into the sandbox, which would silently satisfy `tsc -b`
incrementality. A unit with `workspace:` dependencies lists each dependency's package name in
`pnpmWorkspaces` and its `package.json`, `tsconfig.json` and `src` in `extraSrcs`, because `tsc -b`
follows the unit's `references` and builds them first; `packages/supabase/supabase.nix` is the
one-dependency example and `apps/server/server.nix` the three-dependency one.

`buildPnpmPackage` exposes `passthru.nodejs`, the Node the unit was built against, so anything that
runs a unit's output (the server's NixOS module) takes `package.nodejs` rather than naming a second
Node attribute.

A unit may compose another unit's OUTPUT in Nix without depending on it in pnpm:
`packages.server-worker` in `apps/server/server.nix` is a `runCommand` over `packages.server` and
`packages.frontend`. That keeps the frontend a bundler leaf while giving the deploy one directory to
upload. `checks` includes every package, composed ones too.

**Changing dependencies changes the hash.** Set `hash = pkgs.lib.fakeHash;`, run the build, and
paste the reported hash back in. A stale hash surfaces as `ERR_PNPM_NO_OFFLINE_TARBALL` from inside
the build; `ERR_PNPM_LOCKFILE_CONFIG_MISMATCH` instead means `pnpm-lock.yaml` is out of sync with
`pnpm-workspace.yaml`'s catalogs and needs a plain `pnpm install` first.

Working directory inside the derivation mirrors the repo root, so a package at `packages/lib` builds
into `./packages/lib/dist`.

Nix builds install with `--ignore-scripts`, so `prepare` never runs there and `nix build`
type-checks with unpatched `typescript`. `pnpm check` locally is therefore slightly stricter than
the sandbox. Add `preBuild = "pnpm exec effect-tsgo patch";` to a unit's `.nix` if you want parity —
the patch is purely local file manipulation and is sandbox-safe.

## Setup wizard as a readiness probe

Two wizards share one contract: `Setup.command` (macOS, double-clickable from Finder) and
`Setup.cmd` + `Setup.ps1` (Windows 11, double-clickable from Explorer; the `.cmd` is only the
launcher for the `.ps1`). Both are the human's guided first-time setup (README.md links them), and
both are the same file again as an agent readiness probe: with stdin redirected, it is a dry run of
every mutation — toolchain build, dependency install, health check, Nix settings write, the
Claude-app walkthrough, the GitHub access chain (history init, remote wiring, sign-in), and on
Windows also the WSL/Ubuntu/Nix installs and the copy of the project into the distro — and the
output reports which stages are already satisfied, ending with a "still to do by hand" list of
runnable commands.

The dry run is the non-interactive contract only. Run interactively, `Setup.ps1` is fail-fast (exit
1 at the first failing stage) — every stage depends on its predecessors. The one exception is the
health check, whose remedy is the Claude app that a later stage installs. Unlike `Setup.ps1`,
`Setup.command` still records and continues; port the fail-fast behavior if that ever grates.

Probe invocations:

- macOS: `bash Setup.command </dev/null`
- Windows, from cmd/PowerShell:
  `powershell -NoProfile -ExecutionPolicy Bypass -File Setup.ps1 < NUL`
- From an agent inside the WSL distro (the normal case on Windows — interop):
  `powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$(wslpath -w ./Setup.ps1)" </dev/null`

The PowerShell probe adds the Windows-only facts (WSL enabled, Ubuntu provisioned, Claude app
installed); distro-only state can equally be probed directly with bash (`test -e .devshell/bin` and
friends). `bash Setup.command </dev/null` run inside WSL exits 0 at its macOS gate — expected, not
an error. On Windows the wizard lives in and copies the project to the distro's own filesystem
(`~/<folder>`); the unzipped folder on the Windows drive is only the launcher, and `/mnt/c` is never
the working copy.

The stages that prompt interactively (installing Nix, WSL, Ubuntu, account sign-ins) are privileged
or account-bound: they belong to the human, who runs the wizard themselves — tell them to when a
stage they need is unsatisfied.

## Agent configuration

The dev shell's `shellHook` exports `CLAUDE_CONFIG_DIR="$PWD/.claude"` when entered from the repo
root, so Claude Code started from a `nix develop` or `direnv` shell keeps its config and session
state inside the repo. Desktop and IDE clients ignore this and use `~/.claude`, so `./.claude` is
only the live config directory for terminal sessions.

Claude Code's own sandbox — configured in `.claude/settings.json`, see the next section — is the
only one, which is why that file is tracked.

Because `./.claude` can be `CLAUDE_CONFIG_DIR`, it mixes tracked project config with runtime state.
`.gitignore` ignores `.claude/*` and re-includes only `settings.json`, `launch.json`, `hooks/`,
`commands/`, `agents/`, `skills/` and `output-styles/`, so credentials and session history stay out
of git while a clone still gets the workflow boundary. Add a re-include when you add a new config
directory there.

`.claude/hooks/session-sync.sh` brings a local copy up to date with GitHub's `main` at the start of
every new chat (never a resumed one, never a cloud session): it fast-forwards `main` when `main` is
only behind, and moves off a change branch that GitHub has already merged and filed onto `main`.
Anything else it leaves alone, silently; the next new chat retries. It is a hook rather than a model
step ON PURPOSE, and its header says why; read it before changing what makes it move.

## Agents in a sandboxed client

The alternative for anyone who would rather not widen the sandbox:
`nix build .#toolchain --out-link .devshell` produces `./.devshell/bin`, a stable PATH entry holding
the whole toolchain that survives flake bumps. Reads under `/nix/store` are already permitted, so an
agent can use it without reaching the daemon at all. `nix-direnv`'s cached `.direnv/flake-profile`
is the same environment as JSON if the out-link is absent.

The toolchain also bundles `bash`, coreutils, findutils, GNU `grep` and GNU `sed`, and the hook
scripts prepend `.devshell/bin` to their PATH when the out-link exists. Building it once therefore
also pins the tools hooks run with in GUI-launched clients, whose PATH is otherwise the host's
(Apple bash 3.2, BSD userland) — the scripts stay compatible with both the bundled GNU tools and the
host's, and `bin/test-hooks.sh` exercises the guards in each mode.

## Agents in the cloud

A Claude Code on the web session runs in a container whose setup script installs Nix and nothing
else of ours.

A cloud session works on a `claude/<name>` branch and has GitHub through its tools rather than `gh`.
The `/WriteCode` command ends by pushing that branch, opening its pull request and waiting for the
Preview workflow's link, because the pull request is the only thing that publishes anything.

## Workflow: OpenSpec is the source of truth

Every planning artifact lives in `openspec/changes/<change-name>/` — those are the only planning
documents that get synced into living specs and archived. Open an OpenSpec change only when asked
to.

- design → `openspec/changes/<change-name>/design.md`
- plan → `openspec/changes/<change-name>/tasks.md`

Artifacts describe the work, not who runs it — never embed an executor directive in one.
`/opsx:apply` is the only executor.

A PreToolUse hook at `.claude/hooks/boundary-guard.sh` enforces the artifact boundary: writing a
plan or design document elsewhere (`docs/plans/`, `docs/specs/`), by file tool or shell redirection,
is denied. The denial message names the correct location; follow it rather than looking for a way
around.

One operational note: `/WriteCode` must run in a fresh chat. When a proposal is complete, tell the
user to begin a new chat and use `/WriteCode` there — everything needed is on disk, and a large
planning transcript is the main cause of slow apply runs. More generally,
`.claude/hooks/fresh-session-guard.sh` allows one pass through the cycle per chat: each of
`/DefineFeature`, `/WriteCode` and `/UpdateDocs` runs at most once, in that order, and a repeat or a
step back is refused with "begin a new chat".

Cloud sessions (`CLAUDE_CODE_REMOTE=true`) are the exception: each chat is a fresh sandboxed
checkout, so the proposal exists only in the chat that wrote it. There the guard allows
`/WriteCode`, `/DefineFeature` ends by committing and pushing the session's branch (a push is a
save; no pull request is opened), and the proposal ends by telling the user to run `/WriteCode` in
the same chat.

The whole cycle, with the stage names `bin/align-probe.sh` emits under each phase:

```
/DefineFeature ─► new chat ─► /WriteCode ─► test the preview ─► /UpdateDocs ─► merge on GitHub ─► new chat ─► /DefineFeature
   proposing        planned      building → built → previewing        filed             merged
```

The archive rides in the change's pull request: `/UpdateDocs` archives on the change's branch,
commits and pushes, so `main`'s specs and code always land together. Merging is the person's click
on GitHub, never done from a chat. `/Verify` aliases `/opsx:verify`: an advisory report on whether
the built change matches its plan, run between testing and `/UpdateDocs`. It is optional and not a
stage, so the fresh-chat guard ignores it. `/Align` is the local alias onboarding teaches for "I'm
lost": it runs the probe, names the single situation the person is in, and hands them one next
step; its rows live in `.claude/skills/Align/SKILL.md`. `/DescribeProblem` is the step before the
cycle: `/opsx:explore` with its stance replaced by the role in
`.claude/prompts/describe-problem.md`, reading the same specs and context docs, writing nothing,
and ending by pointing at `/DefineFeature` in the same chat. The role file is the swappable part;
a different guide goes there and the command stays.

`docs/context/` holds reference for epistemic alignment (how the work is done today, terms of the
trade, forms, rules, examples of good output). Discovery consults its `README.md` index and opens
only the files whose line bears on the change; it never bulk-loads the folder. A lay person adds a
file by dropping it in and nothing more: discovery and `/Align` (from the probe's
`repo.docs_context_unindexed`) each write the index line for any file lacking one, silently, and the folder's new or changed files ride in the change's commits. The index is never
mentioned to the person.

The `.claude/commands/opsx/*.md` commands and `.claude/skills/openspec-*` skills are vendored —
`openspec update` regenerates them, so never edit them. The update also REMOVES every vendored
workflow the machine's OpenSpec profile deselects, and `verify` is outside the core profile: add it
with `openspec config profile` before running an update, or the update deletes `/opsx:verify` and
its skill. Local behavior (the lay-facing phase endings, the fresh-chat rule, the preview link
`/WriteCode` ends with) layers on top instead, in the `/DefineFeature`, `/WriteCode`, `/Verify` and
`/UpdateDocs` alias commands, the hooks, and the Guided output style.
