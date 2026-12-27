# strike

Regular expressions as JavaScript has them, for Rattle programs: a pattern is compiled, and texts are searched with it, for one match or for all, with groups by number and by
name. Matches can be replaced, and a text split at them. Every search counts its steps, so a pattern that would run for years stops and says so.

```rattle
use strike::{PatternError, Regex, SearchError};

/// Whether a field holds a date. A pattern matches anywhere in a text, so `^` and `$` say that it has to be all of it.
fn is_date(field: &str) -> Result<bool, Failure> {
    Ok(Regex::new(r"^\d{4}-\d\d-\d\d$", "u")?.is_match(field)?)
}

/// The address and the path of a line of a web server's log.
fn request(line: &str) -> Result<Option<(String, String)>, Failure> {
    let request = Regex::new(r#"^(?<address>\S+) [^"]*"(?<verb>[A-Z]+) (?<path>\S+)"#, "u")?;
    let Some(found) = request.find(line)? else { return Ok(None) };
    match (found.name("address"), found.name("path")) {
        (Some(address), Some(path)) => Ok(Some((address.to_string(), path.to_string()))),
        _ => Ok(None),
    }
}

/// `2026-12-25` as `25.12.2026`, wherever it stands.
fn day_first(text: &str) -> Result<String, Failure> {
    Ok(Regex::new(r"(\d{4})-(\d\d)-(\d\d)", "u")?.replace_all(text, "$3.$2.$1")?)
}

fn fields(text: &str) -> Result<Vec<&str>, Failure> {
    Ok(Regex::new(r"\s*[,;]\s*", "u")?.split(text)?)
}

/// What a match is replaced by can also be worked out, by a loop over the matches. A number too large to double stays as it is.
fn doubled(text: &str) -> Result<String, Failure> {
    let numbers = Regex::new(r"\d+", "u")?;
    let mut out = String::new();
    let mut kept = 0;
    for found in numbers.matches(text) {
        let found = found?;
        out.push_str(text.get(kept..found.start()).unwrap_or(""));
        match found.as_str().parse::<u64>().ok().and_then(|number| number.checked_mul(2)) {
            Some(twice) => out.push_str(&twice.to_string()),
            None => out.push_str(found.as_str()),
        }
        kept = found.end();
    }
    out.push_str(text.get(kept..).unwrap_or(""));
    Ok(out)
}

/// What can go wrong: the pattern, or a search that takes too long.
#[derive(Debug, Drop)]
enum Failure {
    Pattern(PatternError),
    Search(SearchError),
}

impl From<PatternError> for Failure {
    fn from(error: PatternError) -> Failure {
        Failure::Pattern(error)
    }
}

impl From<SearchError> for Failure {
    fn from(error: SearchError) -> Failure {
        Failure::Search(error)
    }
}
```

Compiling a pattern takes longer than most searches: a program that searches many texts keeps the `Regex`.

## Interface

```rattle
pub const UNICODE_VERSION: (u8, u8, u8);                               // (17, 0, 0)
pub const MAX_NESTING: usize = 1_000;
pub const MAX_PROGRAM: usize = 1_000_000;

pub struct Regex;
impl Regex {
    pub fn new(pattern: &str, flags: &str) -> Result<Regex, PatternError>;
    pub fn with_limits(self, limits: Limits) -> Regex;
    pub fn is_match(&self, text: &str) -> Result<bool, SearchError>;
    pub fn find<'r, 't>(&'r self, text: &'t str) -> Result<Option<Match<'r, 't>>, SearchError>;
    pub fn find_at<'r, 't>(&'r self, text: &'t str, start: usize) -> Result<Option<Match<'r, 't>>, SearchError>;
    pub fn matches<'r, 't>(&'r self, text: &'t str) -> Matches<'r, 't>;
    pub fn replace(&self, text: &str, by: &str) -> Result<String, SearchError>;
    pub fn replace_all(&self, text: &str, by: &str) -> Result<String, SearchError>;
    pub fn split<'t>(&self, text: &'t str) -> Result<Vec<&'t str>, SearchError>;
    pub fn group_count(&self) -> usize;
    pub fn group_names(&self) -> Vec<Option<&str>>;                    // by number; the first is for the whole match
}

pub struct Match<'r, 't>;
impl<'r, 't> Match<'r, 't> {
    pub fn start(&self) -> usize;
    pub fn end(&self) -> usize;
    pub fn as_str(&self) -> &'t str;
    pub fn group(&self, number: usize) -> Option<&'t str>;             // 0 is the whole match
    pub fn group_range(&self, number: usize) -> Option<(usize, usize)>;
    pub fn name(&self, name: &str) -> Option<&'t str>;
}
pub struct Matches<'r, 't>;                                            // Iterator of Result<Match<'r, 't>, SearchError>

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Limits;
impl Limits {
    pub fn new() -> Limits;
    pub fn steps(self, most: u64) -> Limits;
    pub fn memory(self, most: usize) -> Limits;
}

pub fn escape(text: &str) -> String;

// Both errors: Clone, Copy, Debug, PartialEq, Eq, Display, std::error::Error.
pub struct PatternError;                                               // at() -> usize, problem() -> PatternProblem
pub enum PatternProblem { /* below */ }
pub enum SearchError { TooManySteps, TooMuchMemory, InvalidStart, Internal }

pub mod utf16 {
    pub struct Regex;
    impl Regex {
        pub fn new(pattern: &[u16], flags: &str) -> Result<Regex, PatternError>;
        pub fn find_at(&self, text: &[u16], start: usize, steps: &mut u64, memory: usize)
            -> Result<Option<Vec<Option<(usize, usize)>>>, SearchError>;
        pub fn match_at(&self, /* the same */) -> /* the same */;
        pub fn group_count(&self) -> usize;
        pub fn group_names(&self) -> Vec<Option<&str>>;
        pub fn size(&self) -> usize;                                   // about how many bytes it takes
    }
}
```

Places in a `&str` are bytes, counted from 0, and always between two characters.

## What each does

**`Regex::new`** takes the pattern without slashes, and any of these flags, each at most once:

| Flag | |
|---|---|
| `i` | Case is ignored |
| `m` | `^` and `$` match at every line, not only at the ends of the text |
| `s` | `.` matches line ends too |
| `u` | The strict syntax, with `\p{…}` and `\u{…}`. See [Write `u`](#write-u) |
| `v` | As `u`, and classes can hold classes, `--`, `&&` and strings. Not together with `u` |

`d`, `g` and `y` are refused, with a problem of their own: they say how JavaScript's objects search, for which strike has functions.

**`find`** gives the first match, and **`find_at`** the first one that starts at a byte or after it. What is before that byte still counts for `^`, `\b` and lookbehind: `^` does not match there. A start inside a
character or past the end is an error.

**`matches`** gives every match from left to right. After an empty match it goes on one character later. After an error it ends.

**`replace`** replaces the first match and **`replace_all`** every one. In `by`:

| | Stands for |
|---|---|
| `$&` | The match |
| `$1` to `$99` | A group, or nothing if it took no part. `$12` is group 1 and then `2` if there are fewer than 12 |
| `$<name>` | A group by its name, if the pattern has names. **A name that no group has stands for nothing, without an error** |
| `` $` `` and `$'` | The text before the match, and after it |
| `$$` | A `$`. Any other `$` stands for itself too |

A text that comes from elsewhere and is to stand as it is needs `$$` for each `$`.

**`split`** gives the parts between the matches, also empty ones. A match that is empty parts two characters, and never cuts at the start, at the end or right after another match. **An empty text gives one empty part.** Unlike `split`
in JavaScript and Python, it leaves the groups out, and unlike JavaScript's it gives that one part also if the pattern matches the empty text.

**`name`** gives the group with a name. Several groups may have one name if they stand in different alternatives, as in `(?<n>a)|(?<n>b)`; it is then the one that took part.

**`escape`** gives a pattern that matches a text and nothing else, whatever the flags; only with `i` it matches other case too. Its result may stand anywhere in a pattern where a character may, in a class too, and after `\1` or `\0`: a letter or digit at its beginning is written as `\x61`. Before a
quantifier it needs a group, `(?:…)`, or only its last character repeats. In a class it stands for each of its characters.

### Errors

`PatternError::at` is where in the pattern the problem is: **a byte** of a `&str`, and **a code unit** for `utf16`. For the first four it is a byte of the flags. No error holds any of the pattern.

| `PatternProblem` | |
|---|---|
| `UnknownFlag`, `DuplicateFlag` | Not a flag, or given twice |
| `FlagOfObjects` | `d`, `g` or `y` |
| `UnicodeAndSets` | Both `u` and `v` |
| `UnmatchedParenthesis`, `UnterminatedGroup` | A `)` without its `(`, a `(` without its `)` |
| `InvalidGroup` | `(?` followed by nothing that is known |
| `InvalidModifiers` | `(?ii:`, a letter twice, or `(?-:`, none at all |
| `NothingToRepeat` | A quantifier after nothing, or after `^`, `$`, `\b`, a lookbehind and, with `u` or `v`, a lookahead |
| `QuantifierOutOfOrder` | `{3,2}` |
| `LoneSyntaxCharacter` | `{`, `}` or `]` alone, with `u` or `v` |
| `InvalidEscape`, `InvalidUnicodeEscape` | An escape that the flags do not allow, or a `\` at the end |
| `InvalidBackReference`, `UndefinedGroupName` | `\2` or `\k<name>` for a group that is not there |
| `InvalidGroupName`, `DuplicateGroupName` | Not an identifier; or two groups of one name that can both match |
| `InvalidPropertyName`, `PropertyOfStrings` | `\p{…}` of no property, or of one that needs `v` |
| `UnterminatedClass`, `ClassRangeOutOfOrder`, `ClassRangeWithClass` | `[a`, `[z-a]`, and with `u` `[\d-z]` |
| `InvalidClassSetOperation`, `InvalidClassSetCharacter`, `NegatedStrings` | With `v`: `[a&&b--c]`, `[(]`, `[^\q{ab}]` |
| `TooDeep`, `TooLarge` | Over `MAX_NESTING` or `MAX_PROGRAM` |
| `Internal` | A defect of strike. Please report it |

| `SearchError` | |
|---|---|
| `TooManySteps`, `TooMuchMemory` | The search reached a limit. **It says nothing of whether the text matches** |
| `InvalidStart` | For `find_at` |
| `Internal` | A defect of strike. Please report it |

## Write `u`

Without `u` or `v`, JavaScript reads patterns by the rules of the 1990s, and so does strike:

- **What is no escape stands for its letter, without an error.** `\p{L}` matches the text `p{L}`, `\u{1F600}` the text `u{1F600}`, and `\u{61}` sixty-one letters `u`.
- `\8` is `8`, `\1` without a group is the character U+0001, and `a{,3}` is that text.
- `i` compares capital letters: `ß` and `ẞ` differ, and characters beyond U+FFFF have no case.

With `u` such patterns are errors. **Give `u` with each pattern that you write yourself, unless it comes from JavaScript without it.** With `u` or without, `\d` and `\w` are ASCII: use `\p{Nd}` and `\p{L}` for more.

**A character of a `&str` is always a code point,** with `u` or without: `^.$` matches 😀, which in JavaScript it does not without `u`, where each half of its surrogate pair is a character. For the same reason:

- Two escapes that make a pair, as `\uD83D\uDE00`, are one character, in a class too.
- An escape for one half matches nothing, since no `&str` has half a character. Patterns of old that put pairs together from classes, as `[\uD83C-\uDBFF][\uDC00-\uDFFF]`, find nothing: write `[\u{10000}-\u{10FFFF}]` with `u`. A class such as
  `[\uD83C\uDF00-\uDFFF]` is an error, because its range then goes from U+1F300 down to U+DFFF.

## A search that takes too long

strike tries one way to match after the other, as JavaScript, Python and Perl do. For some patterns the number of ways doubles with each character: `(a+)+$` on thirty letters `a` and a `!` would try a billion. **Whoever chooses the text can choose one that is
slow,** so a search counts its steps:

| | By default | |
|---|---|---|
| Steps | 10,000,000, and 1,000 more for each byte of the text | At most about 0.1 s for a short text, and 2 to 10 s for 1 MB |
| Memory | 256 MiB, and the length of the text | For the ways that are still to be tried, and for the text that `replace` makes |

- **A limit is for one call:** all of `matches`, `replace_all` or `split` together, however many matches there are.
- **A server that searches texts of strangers sets less.** Count what good texts need, by trying `Limits::new().steps(n)`, and allow ten times that: `Regex::new(r"^\d{4}-\d\d-\d\d$", "u")?.with_limits(Limits::new().steps(1_000))`.
- A step is one small thing done, some 2 to 10 ns: a character compared, a way taken or given up. Long back references, sets with many strings, and many groups cost steps by their size.
- `a*b` on a text of `n` letters `a` takes 3 `n`² steps, since it starts at each letter. 2,000 letters reach the default limit. So do some hundred alternatives, `word1|word2|…`, on a long text: each is tried at each place.
- A quantifier over one character, as in `.*`, `\s+?` or `[^"]{2,}`, keeps 32 bytes however long the text is. One over a group keeps some 100 bytes or more for each time it repeats: the default memory is enough for `^(?:a|b)*$` on about 2 million characters.
  So write `[ab]*`, and not `(?:a|b)*`.
- **The memory is that of the ways that are kept. For a moment a search can take three times as much:** their list grows by doubling, and the old one and the new one are both there while it is copied. At the default limit, `^(?:a|b)*$` used 271 MiB,
  and asked the system for 789 MiB of addresses. The list that `split` gives is not counted, nor is what a program keeps of `matches`.
- `` $` `` for each of `n` matches makes a text of `n`²/2 bytes. It reaches the memory limit and not your machine's.

**Compiling needs no such limit.** Its time and memory are at most in proportion to the pattern, and `MAX_PROGRAM` bounds both: of the 48 kinds of hard pattern in `conformance/`, none of one or two million characters takes more than 0.1 s or 85 MB. It counts instructions, about one for each
character, and the ranges of sets: a class with `\p{L}` in it has some 700, so there is room for some 700 to 1,400 of those. A `\p{L}` outside a class is kept once.

## UTF-16

The module **`utf16` is for those who implement JavaScript**, whose strings are code units that may hold half a pair. There the language's rule holds without `u`. The caller keeps the count of steps, so that one budget can go over many searches: each step lowers it by
one. `memory` is for one search. `match_at` finds a match only at `start`, as the flag `y` does. The result has the whole match first and then each group.

`lastIndex`, `g`, `d` and `y`, and what `RegExp.prototype` has, are the engine's.

## What is proved

`rack build` checks these claims, with Rattle toolchain 0.27.376.

- **Total:** every function ends and does not panic, for every pattern and every text, `Display::fmt` of both errors among them. That does not cover running out of memory. The methods that Rattle's `Iterator` has of itself and does not promise to end, such as
  `count`, are not among them; a `for` loop over `matches` is proved to end.
- **In bounds:** every index, slice and sum.
- **A match is a part of the text:** for `find`, `find_at` and each item of `matches`, `start ≤ end`, and both are between two characters of the text, or at its ends. So a program with proofs can cut the text there.
- **The caller's count of steps** never grows, in `utf16`.
- **Nothing beside their results:** the functions allocate, and read and write no file, clock or device (`specs/Allows.antt`). A crate that proves such a limit of itself can call them.

**Only tested:** that the answers are JavaScript's, that a group's range is a part of the text, and that a step is a small thing. The repository's `conformance/` runs

- every name of every property of a pattern, and both ways to ignore case, on all 1,114,112 code points, against Unicode's files
- the patterns of Test262 that must be refused, 188, and its lists of characters and strings for `\p{…}` and for classes with `v`
- 9,900 matches that Test262's other files make, as V8 answers them
- 170 hard patterns and searches, for their time

Rattle is experimental research software: a proof is checked by that toolchain, under the assumptions that the toolchain's proof report
states. A program built with proofs off has only the tests.

## Standard

[ECMA-262](https://tc39.es/ecma262/2026/), 2026 edition: section 22.2, Annex B.1.2, `GetSubstitution` for `$`, and `RegExp.escape`. Names of properties, letters of group names and case are those of **Unicode 17.0.0**, the version that Test262
is made for. The cans `unicoil` and `kink` are at 18.0.0, so they know some characters that strike takes for unassigned.

It differs from the standard where a `&str` has no code units, as said above, in its limits, and in `split`.

## What it does not do

- Other dialects: `\A`, `\z`, `\h`, `(?x)`, `(?>…)`, `a++`, recursion.
- Matching in linear time. A pattern without back references could have it, by another method.
- Bytes that are no UTF-8, text in pieces, and many patterns at once.
- Say why a text does not match.

## Licence

Apache-2.0. The tables are made from Unicode's files, and some tests from Test262, whose licences are in `NOTICE`.
