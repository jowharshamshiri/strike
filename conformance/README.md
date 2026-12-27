# Conformance

`run.sh` compares strike with Unicode's files, with Test262 and with a clock, and fails if anything differs. It needs an installed Rattle toolchain 0.27.376, and fetches some 400 MB the first time. It takes under a minute once built.

| What | From | Comparisons |
|---|---|---|
| `src/tables.rt` | made anew by `table/`, from fourteen files of the Unicode Character Database 17.0.0 | the whole file |
| Every name of every property that a pattern can have, General_Category, Script, Script_Extensions and the binary ones, and names that it cannot have | the same files, read by other code | 1,206 names, each on all 1,114,112 code points; 193 that must be refused |
| Characters that a group name may begin with, and go on with | the same | 1,112,060 |
| Simple case folding, and upper case without `u` | the same | every code point, and every code unit |
| Properties of strings, forward and in a lookbehind | the same | 55,342 |
| Literals of `test/language/literals/regexp` and its like in `annexB`, and of the generated files, that must be refused | [Test262](https://github.com/tc39/test262) at `2d7b22ad`, of 2026 | 188; 21 more files have wrong flags or no end, which is for a parser of JavaScript to say |
| Those that must be taken | the same | 152 |
| Generated files for `\p{…}` and for classes with `v`: lists of characters and strings | the same | 3,492 patterns on a list, and 9,599 answers on strings |
| Matches of all other files on regular expressions, and on the methods of strings that use them | the same, by V8: see below | 9,900, and 9,034 of them on a `&str` too |
| Hard patterns and searches | `src/hard.rt` | 170 times |

`fetch.sh` pins Unicode's files by their SHA-256, and Test262 by its commit. So it does the can [diamondback](https://github.com/jowharshamshiri/diamondback), which reads the sources of Test262. None of this folder is part of the can.

## The matches of V8

Most files of Test262 are programs, which strike cannot run. `record/record.js` runs them in V8 with a `RegExp.prototype.exec` that writes down what it is asked, and then asks V8 for the answer:

```sh
node conformance/record/record.js TEST262 conformance/record
```

`record/matches.txt` was made with **Node.js 24.21.0, V8 13.6.233.17**, from 1,613 files. Each line is a pattern, its flags, whether the match may start later (`from`) or not (`at`), where the search starts, the text, and where the match and each group are. A `\` and
four digits are a code unit. A pattern has at most 50 lines and 1,000 code units, and a text at most 200, since some files go through all characters.

`record/left-out.txt` names the 83 files that gave none, each with why. They fall into three kinds:

- 34 need another realm, or test a proposal that is not in the 2026 edition.
- 45 fail in V8 for how its objects behave, which is nothing that strike has.
- **In 4 files V8's answers are wrong,** all of them on `v` together with `i`: `character-class-complement-ignorecase.js`, `class-string-disjunction-ignorecase.js`, `property-escape-complement-ignorecase.js` and
  `property-escape-ignorecase-simple-case-folding.js` in `built-ins/RegExp/unicodeSets`. By the standard, each character of a set is replaced by its simple case folding (`MaybeSimpleCaseFolding`), and a complement is taken among folded characters. strike answers as
  these files say: the test `sets_that_ignore_case_are_folded` of `src/tests.rt` has their cases.

`LICENSE-test262` is the licence of Test262's files, from which the patterns and texts of `record/` come.
