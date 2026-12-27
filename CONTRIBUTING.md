# Working on strike

| Folder | Holds |
|---|---|
| `rack.toml.wstemplate` | The can's name, toolchain, description and needs. Each commit writes `rack.toml` from it, with the commit's version: change this file, not `rack.toml` |
| `rack.toml` | The can's manifest. `rack lock` writes `MODULE.bazel` and `BUILD.bazel` from it |
| `src/`, `specs/`, `proofs/` | The can's source, what its contracts say, and their proofs. `src/tables.rt` is generated |
| `conformance/` | The program that makes `src/tables.rt` from Unicode's files, and the one that compares strike with them, with Test262, and with a clock |
| `limits/` | A crate that proves that it only allocates, and calls every public function of strike |
| `tools/` | `bazel.sh`, which builds those programs from this repository, and `mutants.sh`, which breaks the can in many places and checks that a test finds each defect |

You need rack, the project tool of RattleRack, and its toolchain 0.27.376. Before a change is done:

```sh
rack lock && rack test        # every proof, and the tests
conformance/run.sh            # Unicode's files, Test262, and hard patterns
(cd limits && ../tools/bazel.sh build //:limits)   # callers can prove their limits
tools/mutants.sh /tmp/strike-mutants               # the tests find defects
```

The can holds the first three rows, `README.md`, `LICENSE` and `NOTICE`: `rack can list` shows what is in it.

## How a pattern goes through

| Module | What it does |
|---|---|
| `tree` | Reads groups, alternatives and terms into a tree, and writes the tree as a program |
| `read`, `class` | Characters, escapes, quantifiers and names; classes and the escapes that stand for sets |
| `sets`, `unicode`, `tables` | Sets of characters and strings, case, and what Unicode says |
| `matcher` | Runs a program. Its head says what costs a step: a change that adds work to an instruction adds steps for it |
| `regex`, `replace`, `utf16` | What a caller sees |

## Move to another version of Unicode

1. Wait until Test262 is made for it: its generated files name their version.
2. In `conformance/fetch.sh`, change the version in the address, each SHA-256 after you have read the new file, and the commit of Test262.
3. Change the version in `conformance/table/src/main.rt`, `README.md`, `src/lib.rt` and `src/tests.rt`.
4. Run `conformance/run.sh --table`, which writes the tables anew, and `node conformance/record/record.js`, as `conformance/README.md` says.
5. Run the four checks above.
