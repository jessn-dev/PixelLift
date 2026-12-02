# scripts/

Developer tools that run on the Mac. Nothing here ships in the app or runs in the backend.

## Rule: Python for fixtures only

JBN-decision, 2026-12-02:

* **Python is allowed only to generate or trim test fixtures.** This means writing or editing `.xlsx` files, which the core's `calamine` reader can't do, and writing synthetic JSON or zip fixtures.
* **No script may hold a second copy of an app rule.** That includes what counts as a working set, a gym session, a week, a unit conversion, a suggestion or a score. A tool that needs a rule must call the app's own code: the Rust `core`, or a Swift test that runs the app's `Domain` code.
* **Other tools are Rust.** A Rust tool that would sit next to protected code (`core/`, `ffi/`) goes in `tools/` as a standalone crate with its own empty `[workspace]`.

## What's here

| Script | Kind | What it does |
| :--- | :--- | :--- |
| `trim-personal-xlsx.py` | Fixture (Python) | Removes personal sheets and metadata from the author's `.xlsx` to make `fixtures/personal_xlsx/`. Needs `openpyxl` 3.1.5. |
| `make-broken-fixture.py` | Fixture (Python) | Writes `fixtures/review_broken/broken_program.xlsx` with rows broken on purpose. Needs `openpyxl` 3.1.5. |
| `make-packed-day-rows-fixture.py` | Fixture (Python) | Writes `fixtures/packed_day_rows/packed_day_rows.xlsx`, byte-for-byte the same on every run. Standard library only. |
| `build-xcframework.sh`, `checksum-inventory.sh` | Build (shell) | Build the Rust XCFramework; list release checksums. |
| `make-app-icon.swift` | Asset (Swift) | Draws the app icon. |

`effort-report.py` was removed on 2026-12-02 because it copied five app rules. When Effort-Aware v1 has tuning data, the report is rebuilt on the app's own code: a Swift test runner, or an in-app screen after the M7 gate (JBN-decision).

`contracts/generate.py` is also Python. It writes the synthetic upload contracts for the backup tests, so it is a fixture generator. The Swift backup tests (`BackupBatchBuilderTests`, `RestorePlannerTests`) and the backend's Rust tests read its output, so a payload that no longer matches what the app builds fails a test.

The Rust design tools are in `tools/`. `tools/rpg-vitality-sim/` simulates the proposed RPG vitality rule (Epic 2, E2.0.3).
