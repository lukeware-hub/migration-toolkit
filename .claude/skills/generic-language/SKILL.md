---
name: generic-language
description: "Fallback for a source or target language or framework with no dedicated skill in this toolkit (PHP, Ruby, C, C++, Scala, Elixir, COBOL, Perl, Objective-C, Groovy, Lua, Delphi, VB6, SQL and PL/SQL, and others): how to find the runtime and version from manifests and lockfiles, how to build a quality gate from official docs only, the semantic traps to probe for parity, how to cite library facts, and the Skills report line."
metadata:
  baseline: "No fixed baseline: the language, runtime and version are read from the repository at the pin in each run"
  verified: "2026-11-30"
---

# generic-language (fallback for languages without a dedicated skill)

Load this skill when MIGRATION.md names a source or target language, or a framework, that no other language skill covers (migration-conduct section 10). It gives no fact about any one language. It gives the method to find each fact, from the repository at the pin and from the official documentation of the pinned version, and the list of traps to probe before a parity claim. Every language fact a stage writes still needs its own citation (migration-conduct section 0, rule 1).

Report it as `Skills: generic-language (<language>)`, for example `Skills: generic-language (PHP 8.2)`. Name the language and the version you read from the repository, not a version from memory.

## 1. Scope and versions

- The repository at the pin is the source of truth for the language, the runtime, the compiler and their versions. Read them from the files in section 2 and cite each one as `path:line @sha7`.
- A version is a fact only when a file at the pin states it, or when a command run on the pinned toolchain prints it (for example `php --version`, `ruby --version`, `gcc --version`). Record the command and its output.
- When nothing in the repository states the version, say so, and ask only if the answer changes what gets built (migration-conduct section 4). Otherwise record the gap with `blocking: no` and the version you assumed.
- Read the official documentation of the pinned version, not of the latest one. Most official manuals publish one page per version, or mark changes with "changed in" or "since" notes; use the page of the pinned version.
- A framework (for example Laravel, Rails, Phoenix, Spring on Groovy, Qt) has its own version, separate from the language. Record both.

## 2. Layout and build: where the version and the dependencies live

Search the repository root and each module root for these files. The list is a search guide, not a fact about any tool: confirm the meaning of each key in the official docs of the tool at the pinned version.

| Ecosystem | Manifest and version keys | Lockfile |
|---|---|---|
| PHP | `composer.json` (`require.php`, `config.platform.php`) | `composer.lock` |
| Ruby | `Gemfile` (`ruby` directive), `.ruby-version`, `*.gemspec` | `Gemfile.lock` (`RUBY VERSION`, `BUNDLED WITH`) |
| Scala | `build.sbt` (`scalaVersion`), `project/build.properties` (`sbt.version`), or Maven or Gradle files | none by default; check for a lock plugin |
| Groovy | `build.gradle` or `pom.xml`, Gradle wrapper properties | `gradle.lockfile` when locking is on |
| Elixir and Erlang | `mix.exs` (`elixir:` requirement), `rebar.config` | `mix.lock`, `rebar.lock` |
| Perl | `cpanfile`, `Makefile.PL`, `Build.PL`, `META.json` | `cpanfile.snapshot` (Carton) |
| Lua | `*.rockspec` (`dependencies`) | none by default |
| C and C++ | `CMakeLists.txt` (`CMAKE_C_STANDARD`, `CMAKE_CXX_STANDARD`, `cmake_minimum_required`), `Makefile` (`-std=` flags), `meson.build`, `conanfile.txt` or `conanfile.py`, `vcpkg.json` | `conan.lock`, vcpkg baseline |
| Objective-C | Xcode project settings, `Podfile` | `Podfile.lock` |
| Delphi | `*.dproj`, `*.dpr` | none |
| VB6 | `*.vbp` (references and components) | none |
| COBOL | compiler options in build scripts or JCL, copybooks | none |
| SQL and PL/SQL | migration scripts, schema files, the DBMS version the deploy targets | migration tool history table |

Also read files that pin the toolchain for every language: `.tool-versions` (asdf), `Dockerfile` base images, CI workflow files (for example `.github/workflows/*.yml`), `Makefile` targets and README build steps. The README is context only; a CI file or a Dockerfile at the pin is evidence of how the code is built.

- A lockfile wins over a manifest range for the version that ran. Cite the lockfile line.
- Vendored dependencies (a `vendor/`, `third_party/` or `lib/` folder) are the dependency source at the pinned version. Read them before the online docs (migration-conduct section 0, rule 6).
- For a database language, the DBMS and its version decide the behavior. Read it from the deploy configuration or the migration tool; for Oracle, `SELECT * FROM v$version` prints it on a live instance (https://docs.oracle.com/en/database/).

## 3. Idioms

- Follow the conventions the repository already has: its formatter configuration, its directory layout and its naming. Do not import the idioms of another language.
- Parity beats idiom. Choose an idiom only when inputs, outputs and errors stay the same (migration-conduct section 0, rule 3).
- Name a file, a function or a field the way the source does when parity needs it.

## 4. Errors, resources and exit

- Find out how the language reports failure: exceptions, error codes, return values, a global error state (for example `errno` in C, or the `SQLCODE` of embedded SQL), or a status the caller must check. Cite the official page.
- Find out what an unhandled failure does: the exit code, the message on standard error, the HTTP status the framework sends. Probe it on the pinned toolchain when the spec depends on it.
- Find out how resources are released: destructors, `finally`, `ensure`, scope guards, explicit `close` calls, or nothing. A missing release in the source is a `known-issue`, not a behavior to fix.

## 5. Concurrency

- Find the concurrency model: threads, processes, an event loop, actors (for example BEAM processes), fibers, or none. Cite the official page.
- Find what is shared and what guards it. A race in the source is a `known-issue`; record it, do not fix it.
- Order of side effects across concurrent units is a parity risk: pin it with a test only when the source guarantees it.

## 6. Data and numbers: semantic traps to probe for parity

Check each item that the unit touches. For each one, find the answer in the official docs of the pinned version, or probe it with a small program on the pinned toolchain in a scratch directory outside the repository, and record the output with the toolchain version. A probe is evidence for that version only.

Numbers:
- Integer division and remainder with negative operands: truncate or floor, and the sign of the remainder.
- Integer overflow: wraps, saturates, raises, promotes to a big integer, or is undefined behavior (signed overflow in C and C++, per the ISO standards, https://www.open-std.org/jtc1/sc22/wg14/ and https://www.open-std.org/jtc1/sc22/wg21/).
- Rounding: the tie rule of each rounding function (half up, half away from zero, half to even), with positive and negative ties. Example to read: PHP `round()` (https://www.php.net/manual/en/function.round.php).
- Float to text and text to float: the number of digits printed, the exponent form, and the locale of the decimal separator.
- Decimal and money: a decimal type, scaled integers, a database `NUMERIC`, or floats. Scale and rounding mode must match.
- Implicit conversion between strings and numbers, and loose comparison. Example: PHP 8 changed string-to-number comparison (https://www.php.net/manual/en/migration80.incompatible.php).

Date and time:
- The default time zone of the process and where it comes from (environment, configuration, database session).
- Naive and zoned values, the epoch unit (seconds or milliseconds), and leap or daylight-saving transitions. Time zone data comes from the IANA database (https://www.iana.org/time-zones); the version bundled with the runtime can differ.
- Date formats and parsing: patterns, two-digit years, lenient parsing of invalid dates.

Text:
- The string unit: bytes, code units or code points, and what `length` and slicing count.
- Encoding of source files, of I/O and of the database connection. A default that depends on the locale or the platform is a parity risk.
- Collation and case: comparison, sorting and case folding by byte, by code point, by locale, or by Unicode rules (https://www.unicode.org/reports/tr10/). Database collation decides `ORDER BY` and `=` on text.
- Normalization of composed and decomposed forms (https://www.unicode.org/reports/tr15/).
- Trimming and padding rules, for example fixed-width `CHAR` columns or COBOL `PIC X` fields.

Absent values and truthiness:
- Null, empty string, zero, empty collection and missing key: which of them the language and the serializer treat as the same.
- Truthiness: which values are false in a condition (for example `"0"` in PHP and Perl, which are false).
- SQL three-valued logic: `NULL = NULL` is unknown, and some DBMS treat an empty string as `NULL` (Oracle, https://docs.oracle.com/en/database/).

Ordering:
- Iteration order of maps, hashes, sets and associative arrays: insertion order, sorted, or unspecified.
- Sort stability with equal keys.
- `SELECT` without `ORDER BY` has no guaranteed order.

Errors and I/O:
- Exceptions against error codes (section 4), and which failures are silent (a warning, a notice, a null result).
- Locale: the machine default locale changes number and date formatting, sorting and case mapping.
- Line endings, buffering and flush on exit.

Each hit becomes a cited fact in the extraction or a `BR-`, and a test (migration-patterns, section 1). A trap you cannot settle with the docs or a probe is a `deferred-capture` (migration-conduct section 1a), never an assumption.

## 7. Testing

- Use the test framework the repository already has. Find it in the manifest, the lockfile and the CI file.
- When the target has none, pick the framework the language's official docs or official tooling name, record it as an `ID-` with `status: proposed`, its version and its URL, and do not ask the user for it.
- Test names carry the spec id (tdd skill). Golden values come from the source at the pin, never from the new code.

## 8. Quality gate

There is no fixed gate for a language without a skill. Build one from the official documentation of the pinned versions, and record each tool as an `ID-` with `status: proposed`, its version and the URL that confirms it. The gate has these checks, in this order:

1. Formatter in check mode: a command that fails when a file would change, and changes nothing.
2. Linter or static analyzer, with the configuration the repository already has.
3. Type check or compile with warnings as errors, when the language has one.
4. Test runner over the whole suite.
5. Coverage, when the plan sets a minimum.

For each check, write the exact command, what passes (exit code 0 and the decisive line), and the URL of the official page that documents the command and its flags. A check whose tool has no official check mode, or whose exit code the docs do not state, is recorded as such; probe it before you rely on its exit code.

Starting points to read, not facts to copy: PHP manual (https://www.php.net/manual/en/), Ruby documentation (https://docs.ruby-lang.org/en/), Elixir `mix format` (https://hexdocs.pm/mix/Mix.Tasks.Format.html), Scala documentation (https://docs.scala-lang.org/), CMake `ctest` (https://cmake.org/cmake/help/latest/manual/ctest.1.html), ClangFormat (https://clang.llvm.org/docs/ClangFormat.html), Perl documentation (https://perldoc.perl.org/).

Run each command, read its result, and report the real output. A gate that did not run is `NOT RUN` with the exact error, and is not a pass (migration-conduct section 8).

## 9. Migrating TO a language without a skill

- Read section 2 for the target repository's versions and tools, and section 8 for the gate.
- Map each source construct with migration-patterns `references/idiom-map.md`; its `generic-language` column points back to this skill. Settle each cell for the target language with the official docs and record the URL.
- Write a test for each tie, boundary and error path before the code.

## 10. Migrating FROM a language without a skill

- Read the source at the pin. Probe each trap of section 6 that the unit touches.
- Cite the source with `path:line @sha7` for each rule, and the official page or the dependency source at the pinned version for each language or library fact.

## 11. Anti-patterns

- A language fact from memory, or from the docs of a version other than the pinned one.
- A gate command copied from another language's skill without its official page.
- Treating the legacy README as the source of behavior.
- Settling a trap by assumption instead of a doc citation, a probe or a `deferred-capture`.
- Upgrading the language or a library during the migration without a recorded decision.

## Version deltas (older source lines)

There is no baseline in this skill, so there is no fixed list of deltas. When the source version is older than the version the target runs, read the official release notes or migration guide between the two versions (for example the PHP migration appendices, https://www.php.net/manual/en/appendices.php) and record each delta that the unit touches with its URL. A behavior of the older line that the notes do not state is verified on the toolchain the source pins, or recorded as a `deferred-capture` (migration-conduct section 1a).

## Library registry

There is no fixed registry for this skill. Fill it per project, in the plan's `## Dependencies` table, with the procedure in `.claude/skills/migration-conduct/references/library-research.md`:

1. Search the repository and its vendored code first, then the standard library of the pinned version.
2. Find the ecosystem registry the repository already uses: the manifest and lockfile of section 2 name it, and so does a repository or source entry in the build configuration.
3. Open the package page in that registry and confirm: the exact version, the language or runtime version it requires, the license and the last release. Cite the page URL.
4. When the ecosystem has no public registry (COBOL, Delphi, VB6, PL/SQL and vendor libraries), the dependency source is the vendored code or the vendor's documentation of the installed version. Cite it as such.

Public registries of common ecosystems, to open and check, not to trust from this list: PHP Packagist (https://packagist.org/), RubyGems (https://rubygems.org/), Maven Central for Scala and Groovy (https://central.sonatype.com/), Hex for Elixir and Erlang (https://hex.pm/), CPAN through MetaCPAN for Perl (https://metacpan.org/), LuaRocks (https://luarocks.org/), CocoaPods for Objective-C (https://cocoapods.org/), Conan Center (https://conan.io/center) and vcpkg (https://vcpkg.io/) for C and C++.

## Sources

- PHP manual: https://www.php.net/manual/en/
- PHP `round()`: https://www.php.net/manual/en/function.round.php
- PHP 8.0 backward-incompatible changes: https://www.php.net/manual/en/migration80.incompatible.php
- Ruby documentation: https://docs.ruby-lang.org/en/
- ISO C working group (WG14): https://www.open-std.org/jtc1/sc22/wg14/
- ISO C++ working group (WG21): https://www.open-std.org/jtc1/sc22/wg21/
- Scala documentation: https://docs.scala-lang.org/
- Elixir and Mix documentation: https://hexdocs.pm/elixir/ and https://hexdocs.pm/mix/Mix.Tasks.Format.html
- Perl documentation: https://perldoc.perl.org/
- Lua reference manuals: https://www.lua.org/manual/
- Groovy documentation: https://groovy-lang.org/documentation.html
- Oracle Database documentation (SQL and PL/SQL): https://docs.oracle.com/en/database/
- Programming with Objective-C: https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/ProgrammingWithObjectiveC/
- CMake `ctest`: https://cmake.org/cmake/help/latest/manual/ctest.1.html
- ClangFormat: https://clang.llvm.org/docs/ClangFormat.html
- IANA time zone database: https://www.iana.org/time-zones
- Unicode Collation Algorithm (UTS #10): https://www.unicode.org/reports/tr10/
- Unicode Normalization Forms (UAX #15): https://www.unicode.org/reports/tr15/
- Registries: https://packagist.org/, https://rubygems.org/, https://central.sonatype.com/, https://hex.pm/, https://metacpan.org/, https://luarocks.org/, https://cocoapods.org/, https://conan.io/center, https://vcpkg.io/
