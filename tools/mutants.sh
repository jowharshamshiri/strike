#!/bin/bash
# Copyright 2026 The strike contributors
# SPDX-License-Identifier: Apache-2.0

# Shows that strike's tests find defects: breaks one thing in each of many copies of the can, and checks that the test named for it
# fails. The copies are packages of one build, which runs JOBS actions at a time (default 4).
#
#   tools/mutants.sh WORK [NAME...]
#
# WORK, which must not exist, gets the copies and the logs. NAMEs run only those mutants. The tests run with proofs off, since the
# contracts say nothing of results and the proofs would accept these defects.

set -euo pipefail
# Bytes and not characters: bash finds text in a large file many times faster so.
export LC_ALL=C
root=$(dirname "$(dirname "$(realpath "$0")")")
[ $# -ge 1 ] || { echo "usage: $0 WORK [NAME...]" >&2; exit 2; }
[ ! -e "$1" ] || { echo "error: $1 exists" >&2; exit 1; }
mkdir -p "$1"
work=$(realpath "$1")
shift
only=" $* "
names=()
tests=()

# copy NAME: a package with the can's code, whose proofs are off.
copy() {
  mkdir "$work/$1"
  cp -r "$root/src" "$root/specs" "$root/proofs" "$work/$1/"
  sed -E 's/^(rattle_library|rattle_test)\($/&\n    proved = False,/' "$root/BUILD.bazel" > "$work/$1/BUILD.bazel"
}

# mutant NAME TEST FILE OLD NEW: OLD must be in FILE exactly once.
mutant() {
  local name=$1 test=$2 file=$3 old=$4 new=$5 source none
  source=$(cat "$root/src/$file"; echo .)
  source=${source%.}
  none=${source//"$old"/}
  [ "$none" != "$source" ] || { echo "error: $name: $file has no such text" >&2; exit 1; }
  [ ${#none} = $((${#source} - ${#old})) ] || { echo "error: $name: $file has that text more than once" >&2; exit 1; }
  grep -F "fn $test()" "$root/src/tests.rt" > /dev/null || { echo "error: $name: there is no test $test" >&2; exit 1; }
  [ "$only" = "  " ] || [[ $only == *" $name "* ]] || return 0
  names+=("$name")
  tests+=("$test")
  copy "$name"
  printf '%s' "${source/"$old"/"$new"}" > "$work/$name/src/$file"
}

sed -E '/^local_path_override\($/,/^\)$/d' "$root/MODULE.bazel" > "$work/MODULE.bazel"
copy unbroken

# Reading a pattern.
mutant flag-objects flags tree.rt 'b'\''d'\'' | b'\''g'\'' | b'\''y'\'' => return fail(at, Problem::FlagOfObjects),' 'b'\''d'\'' | b'\''y'\'' => return fail(at, Problem::FlagOfObjects),'
mutant flag-twice flags tree.rt '        if was {' '        if false {'
mutant flags-u-v flags tree.rt '        if out.unicode && out.unicode_sets {' '        if false {'
mutant place-of-flag flags tree.rt '        at = at.saturating_add(1);
    }
    Ok(out)' '    }
    Ok(out)'
mutant backward-order lookbehind_matches_backward tree.rt '} else if open.mode.backward {' '} else if false {'
mutant groups-in-repeat each_iteration_resets_its_captures tree.rt 'let count = p.groups.saturating_sub(groups_before);' 'let count = p.groups.saturating_sub(groups_before).min(1);'
mutant ahead-quantified annex_b_syntax tree.rt 'Opener::Ahead { negative } if !p.unicode =>' 'Opener::Ahead { negative } if false =>'
mutant ahead-in-behind backreferences_in_lookbehind tree.rt 'let inner = Mode { backward: true, ..mode };' 'let inner = Mode { backward: false, ..mode };'
mutant ahead-quantified-u annex_b_syntax tree.rt 'Opener::Ahead { negative } if !p.unicode =>' 'Opener::Ahead { negative } if true =>'
mutant negative-ahead lookahead tree.rt 'Opener::Ahead { negative: third == 0x21 }' 'Opener::Ahead { negative: false }'
mutant negative-behind lookbehind_matches_backward tree.rt 'Opener::Behind { negative: fourth == 0x21 }' 'Opener::Behind { negative: false }'
mutant modifiers-twice modifiers tree.rt '            if found.ignore_case {
                return fail(start, Problem::InvalidModifiers);
            }
' ''
mutant modifiers-both modifiers tree.rt 'if (add.ignore_case && remove.ignore_case)' 'if false'
mutant modifiers-none modifiers tree.rt '    if dash && !added && !removed {' '    if false {'
mutant modifiers-remove modifiers tree.rt 'if remove.ignore_case { false } else { add.ignore_case || mode.ignore_case }' 'add.ignore_case || mode.ignore_case'
mutant modifiers-keep modifiers tree.rt 'add.ignore_case || mode.ignore_case' 'add.ignore_case'
mutant modifiers-dot modifiers tree.rt 'if remove.dot_all { false } else { add.dot_all || mode.dot_all }' 'mode.dot_all'
mutant modifiers-line line_assertions tree.rt 'add.multiline || mode.multiline' 'mode.multiline'
mutant lone-brace annex_b_syntax tree.rt '        if p.unicode {
            return fail(start, Problem::LoneSyntaxCharacter);
        }
' ''
mutant lone-bracket annex_b_syntax tree.rt '(unit == 0x7d || unit == 0x5d) && p.unicode' 'unit == 0x7d && p.unicode'
mutant brace-repeats annex_b_syntax tree.rt '        if braces_at(pattern, start) {
            return fail(start, Problem::NothingToRepeat);
        }
' ''
mutant reference-octal backreferences tree.rt '        p.at = digits;
' ''
mutant reference-above backreferences tree.rt '        if p.unicode {
            return fail(start, Problem::InvalidBackReference);
        }
' ''
mutant k-alone named_groups tree.rt 'if unit == 0x6b && p.named {' 'if unit == 0x6b {'
mutant c-alone character_escapes tree.rt 'if unit == 0x63 && !p.unicode && !is_ascii_letter(peek(pattern, plus(p.at, 1))) {' 'if false {'
mutant unmatched group_syntax_errors tree.rt 'else { return fail(before, Problem::UnmatchedParenthesis) }' 'else { return fail(before, Problem::UnterminatedGroup) }'
mutant unterminated group_syntax_errors tree.rt '        return fail(inner.start, Problem::UnterminatedGroup);' '        return fail(0, Problem::UnterminatedGroup);'
mutant nesting-groups nesting_has_a_limit tree.rt 'if outer.len() >= MAX_NESTING {' 'if outer.len() > MAX_NESTING {'
mutant duplicate-names duplicate_names_in_alternatives tree.rt 'if might_both_participate(&p.places, last_place, place) {' 'if false {'
mutant duplicate-any duplicate_names_in_alternatives tree.rt 'if might_both_participate(&p.places, last_place, place) {' 'if true {'
mutant duplicate-first duplicate_names_in_alternatives tree.rt 'Some(earlier) => Some(earlier.min(at)),' 'Some(earlier) => Some(earlier.max(at)),'
mutant duplicate-later-error duplicate_names_in_alternatives tree.rt '    let read = read_pattern(&mut p, pattern, mode);' '    let read = Ok(read_pattern(&mut p, pattern, mode)?);'
mutant duplicate-inside duplicate_names_in_alternatives tree.rt '        if x == y {
            return true;
        }
        if x_place.disjunction' '        if x_place.disjunction'
mutant duplicate-depth duplicate_names_in_alternatives tree.rt '        if x_place.depth >= y_place.depth {' '        if true {'
mutant undefined-name group_syntax_errors tree.rt 'return fail(pending.at, Problem::UndefinedGroupName);' 'continue;'
mutant jump-over alternatives_take_the_first_that_matches tree.rt '*slot = Inst::Jump { ahead: distance(jump, end) };' '*slot = Inst::Jump { ahead: 1 };'
mutant empty-string class_strings tree.rt '            if empty {
                code.push(Inst::Split { ahead: 2 });
            }
' ''
mutant greedy greedy_and_lazy_quantifiers read.rt 'let greedy = !eat(p, pattern, 0x3f);' 'let greedy = eat(p, pattern, 0x3f) || true;'
mutant out-of-order quantifier_bounds_beyond_any_count read.rt '== Ordering::Greater {
                    return fail(start, Problem::QuantifierOutOfOrder);' '== Ordering::Equal {
                    return fail(start, Problem::QuantifierOutOfOrder);'
mutant no-most greedy_and_lazy_quantifiers read.rt '                (min, UNBOUNDED)' '                (min, min)'
mutant surrogate-escapes escaped_surrogates_in_a_str read.rt 'if by_code_point && is_lead(value)' 'if unicode && is_lead(value)'
mutant surrogate-escapes-16 escaped_surrogates_in_a_str read.rt 'if by_code_point && is_lead(value)' 'if is_lead(value)'
mutant code-point-braces character_escapes read.rt '    if unicode && peek(pattern, start) == 0x7b {' '    if peek(pattern, start) == 0x7b {'
mutant octal character_escapes read.rt '    value * 8 + (third - 0x30)' '    value * 10 + (third - 0x30)'
mutant control-in-class character_escapes read.rt 'in_class && (is_digit(letter) || letter == 0x5f)' 'in_class && is_digit(letter)'
mutant hex-lone character_escapes read.rt '        return Ok(0x78);' '        return Ok(0x79);'
mutant identity-u character_escapes read.rt 'if is_syntax_character(unit) || unit == 0x2f {' 'if true {'
mutant zero-digits character_escapes read.rt '        if p.unicode {
            return fail(backslash, Problem::InvalidEscape);
        }
        return Ok(legacy_octal(p, pattern));' '        return Ok(legacy_octal(p, pattern));'
mutant name-start named_groups read.rt '(is_digit(code) && !first)' 'is_digit(code)'
mutant name-start-marks named_groups read.rt '        return contains(&p.name_starts, code);' '        return contains(&p.name_parts, code);'
mutant name-parts named_groups read.rt 'p.name_parts = binary_set(tables::ID_CONTINUE);' 'p.name_parts = binary_set(tables::ID_START);'
mutant program-limit programs_have_a_limit read.rt '    if p.size > MAX_PROGRAM {' '    if false {'

# Classes and sets.
mutant invert character_classes class.rt 'Ok(Kind::One(set_inst(p, mode, &ranges, negated, start)?))' 'Ok(Kind::One(set_inst(p, mode, &ranges, false, start)?))'
mutant range-order character_classes class.rt '                    if low > high {' '                    if false {'
mutant range-set character_classes class.rt '                    set.push(Range { first: 0x2d, last: 0x2d });
' ''
mutant range-set-u character_classes class.rt '                    if p.unicode {
                        return fail(dash, Problem::ClassRangeWithClass);
                    }
' ''
mutant dash-last character_classes class.rt '&& next != 0x5d && next != END {' '&& next != END {'
mutant backspace character_classes class.rt '            return Ok(ClassAtom::Char(0x08));' '            return Ok(ClassAtom::Char(0x62));'
mutant class-c character_escapes class.rt 'if !(is_ascii_letter(after) || is_digit(after) || after == 0x5f) {' 'if !is_ascii_letter(after) {'
mutant word-extra word_boundaries class.rt '        out.push(Range { first: 0x17f, last: 0x17f });
' ''
mutant dot-lines dot_and_line_terminators class.rt '        terminators.push(Range { first: 0x2028, last: 0x2029 });
' ''
mutant dot-all dot_and_line_terminators class.rt '    if !mode.dot_all {' '    if true {'
mutant escape-digits class_escapes class.rt '        0x44 => Ok((Escape::Digits, true)),' '        0x44 => Ok((Escape::Digits, false)),'
mutant escape-kept class_escapes class.rt 'let flags = negated as usize * 4 +' 'let flags = 0 * 4 +'
mutant escape-kept-case modifiers class.rt 'mode.ignore_case as usize * 2' '0 * 2'
mutant escape-kept-direction properties_of_strings class.rt '+ mode.backward as usize;' '+ 0;'
mutant lone-category v_mode_ignore_case class.rt 'Escape::Property(Property::Category(i), true) => property_value(p, Property::Category(i), at)?,' 'Escape::Property(Property::Category(i), true) => maybe_fold(property_value(p, Property::Category(i), at)?, p.sets, mode.ignore_case),'
mutant category-complement v_mode_ignore_case class.rt 'canonical_inst(p, mode, value.chars, true, start)?' 'set_inst(p, mode, &value.chars, true, start)?'
mutant property-of-strings property_escapes class.rt '            if lone && !p.sets && is_string_property(pattern, name_start, name_end) {' '            if false {'
mutant negated-strings-escape class_strings class.rt '    if negated && strings {' '    if false {'
mutant negated-strings class_strings class.rt '            if negated && may_contain {' '            if false {'
mutant negated-one-character class_strings class.rt 'may_contain = may_contain || current.len() != 1;' 'may_contain = true;'
mutant nested-complement set_notation class.rt 'let value = if negated { chars_only' 'let value = if false { chars_only'
mutant operators-mixed set_notation class.rt '                Operator::Intersection => intersects,
                Operator::Subtraction => subtracts,' '                Operator::Intersection => true,
                Operator::Subtraction => subtracts,'
mutant operators-union set_notation class.rt '                _ => !intersects && !subtracts,' '                _ => true,'
mutant three-ampersands set_notation class.rt 'if intersects && peek(pattern, p.at) == 0x26 {' 'if false {'
mutant intersection set_notation class.rt 'open.without.extend_from_slice(&complement(&chars, MAX_CODE_POINT));' ''
mutant intersection-strings class_strings class.rt 'open.strings = filter_strings(&open.strings, &strings, true);' 'open.strings = filter_strings(&open.strings, &strings, false);'
mutant subtraction set_notation class.rt '        Operator::Subtraction => {
            open.without.extend_from_slice(&chars);' '        Operator::Subtraction => {'
mutant subtraction-strings properties_of_strings class.rt '                open.strings_without.push(string);' ''
mutant double-punctuator set_notation class.rt '(is_double_punctuator(unit) && doubled(pattern, start, unit))' 'false'
mutant set-syntax set_notation class.rt 'if is_class_set_syntax(unit) || ' 'if '
mutant set-range set_notation class.rt '    if low > high {
        return fail(dash, Problem::ClassRangeOutOfOrder);
    }
    let value = maybe_fold(chars_only(single(low' '    let value = maybe_fold(chars_only(single(low'
mutant nesting-classes nesting_has_a_limit class.rt 'if outer.len() >= MAX_NESTING {' 'if outer.len() > MAX_NESTING {'
mutant strings-longest class_strings class.rt 'let shortness = 0xffff_ffff - (string.len() as u64).min(0xffff_ffff);' 'let shortness = string.len() as u64;'
mutant strings-key class_strings class.rt 'let key = if backward { string.last() } else { string.first() };' 'let key = string.first();'
mutant canonical-gap character_classes sets.rt '            if from > next {' '            if false {'
mutant canonical-rest character_classes sets.rt '        if next <= range.last {' '        if false {'
mutant canonical-target ignore_case_by_mode sets.rt '            out.push(Range { first: to, last: to });' ''
mutant fold-classes v_mode_ignore_case sets.rt '    if !(sets && ignore_case) {' '    if true {'
mutant repeated-strings class_strings sets.rt '        if !is_repeated {' '        if is_repeated {'
mutant single-strings class_strings sets.rt '        if string.len() == 1 {' '        if false {'
mutant script property_escapes unicode.rt 'names_equal(pattern, name_start, name_end, b"sc")' 'names_equal(pattern, name_start, name_end, b"sd")'
mutant extensions property_escapes unicode.rt 'return Some(Property::Extension(' 'return Some(Property::Script('
mutant strings-of-all properties_of_strings unicode.rt '            if i == tables::RGI_EMOJI {' '            if false {'
mutant strings-without-v property_escapes unicode.rt '    if strings {
' '    if true {
'

# Matching.
mutant utf8-two a_str_has_code_points matcher.rt 'first % 0x20 * 0x40 + second' 'first % 0x20 * 0x20 + second'
mutant utf8-three a_str_has_code_points matcher.rt 'first % 0x10 * 0x1000 + second * 0x40 + third' 'first % 0x10 * 0x1000 + second * 0x40'
mutant utf8-four a_str_has_code_points matcher.rt 'after(pos, 4)))' 'after(pos, 3)))'
mutant utf8-back a_str_has_code_points matcher.rt 'if byte < 0x80 || byte >= 0xc0 {' 'if true {'
mutant pairs unicode_mode_reads_code_points matcher.rt '    if pairs && is_lead(first) && pos + 1 < input.len() {' '    if false && pos + 1 < input.len() {'
mutant pairs-always unicode_mode_reads_code_points matcher.rt '    if pairs && is_lead(first) && pos + 1 < input.len() {' '    if is_lead(first) && pos + 1 < input.len() {'
mutant inside-a-pair unicode_mode_reads_code_points matcher.rt '            begin = from - 1;' ''
mutant string-backward class_strings matcher.rt 'let want = if backward { string[string.len() - 1 - k] } else { string[k] };' 'let want = string[k];'
mutant string-next class_strings matcher.rt 'm.stack.push(Frame::Strings { pc: m.pc, pos: m.pos, next: k });' ''
mutant string-key-range class_strings matcher.rt '            None => first_with_key(&strings.items, key, backward),' '            None => 0,'
mutant reference-backward backreferences_in_lookbehind matcher.rt 'let mut a = if backward { end } else { start };' 'let mut a = start;'
mutant reference-fold backreferences matcher.rt 'if x == y || canonicalize(x, fold) == canonicalize(y, fold) =>' 'if x == y =>'
mutant reference-name duplicate_names_in_alternatives matcher.rt '                if let Some(found) = capture_of(m, group) {
                    return Some(found);
                }' '                return capture_of(m, group);'
mutant word-fold word_boundaries matcher.rt '(extra && is_ascii_word(canonicalize(code, Fold::Simple)))' 'false'
mutant word-negated word_boundaries matcher.rt '            if (before != after) == negated {' '            if before == after {'
mutant line-start line_assertions matcher.rt '(multiline && ends_line(read_backward(input, m.pos, false)))' 'false'
mutant line-end line_assertions matcher.rt '(multiline && ends_line(read_forward(input, m.pos, false)))' 'false'
mutant line-all line_assertions matcher.rt '(multiline && ends_line(read_backward(input, m.pos, false)))' 'ends_line(read_backward(input, m.pos, false))'
mutant clear each_iteration_resets_its_captures matcher.rt '                    set_capture(m, group, NONE, NONE);' ''
mutant empty-iteration empty_iterations_end_a_quantifier matcher.rt '            if count >= min && load_usize(&m.marks, register) == m.pos {
                return Step::Fail;
            }
' ''
mutant most greedy_and_lazy_quantifiers matcher.rt '            if count >= max {' '            if false {'
mutant least greedy_and_lazy_quantifiers matcher.rt '            } else if count < min {' '            } else if false {'
mutant lazy greedy_and_lazy_quantifiers matcher.rt '            } else if greedy {' '            } else if true {'
mutant one-class a_quantifier_over_one_character_keeps_as_much_for_any_length tree.rt '        Kind::One(Inst::Set { .. }) => true,' ''
mutant one-literal a_quantifier_over_one_character_keeps_as_much_for_any_length tree.rt '        Kind::One(Inst::Char { .. }) => true,' ''
mutant one-not-empty empty_iterations_end_a_quantifier tree.rt '        _ => false,
    }
}

/// `kind`, an Atom' '        _ => true,
    }
}

/// `kind`, an Atom'
mutant one-least greedy_and_lazy_quantifiers matcher.rt 'let must = m.count < min || is_resumed;' 'let must = is_resumed;'
mutant one-takes-more a_quantifier_over_one_character_gives_back_and_takes_more matcher.rt 'let must = m.count < min || is_resumed;' 'let must = m.count < min;'
mutant one-most greedy_and_lazy_quantifiers matcher.rt '(greedy && m.count < max)' 'greedy'
mutant one-greedy greedy_and_lazy_quantifiers matcher.rt '(greedy && m.count < max)' '(m.count < max)'
mutant one-lazy-most a_quantifier_over_one_character_gives_back_and_takes_more matcher.rt '    if !greedy && m.count < max {' '    if !greedy {'
mutant one-gives-back a_quantifier_over_one_character_gives_back_and_takes_more matcher.rt '    if greedy && m.pos != m.least {' '    if false {'
mutant one-not-below a_quantifier_over_one_character_gives_back_and_takes_more matcher.rt '        if m.count <= min {' '        if m.count == 0 {'
mutant one-count-again a_quantifier_over_one_character_gives_back_and_takes_more matcher.rt '            if must {
                m.count = 0;' '            if must {'
mutant one-count-next a_quantifier_over_one_character_gives_back_and_takes_more matcher.rt '    m.count = 0;
    m.pc = after;' '    m.pc = after;'
mutant one-count-kept a_quantifier_over_one_character_gives_back_and_takes_more matcher.rt '            m.count = count;
' ''
mutant one-least-kept a_quantifier_over_one_character_gives_back_and_takes_more matcher.rt '            m.least = least;
' ''
mutant one-back-direction lookbehind_matches_backward matcher.rt 'match read(input, pos, program.pairs, !backward) {' 'match read(input, pos, program.pairs, true) {'
mutant one-back-pairs a_quantifier_over_one_character_gives_back_and_takes_more matcher.rt 'match read(input, pos, program.pairs, !backward) {' 'match read(input, pos, false, !backward) {'
mutant look-less lookahead matcher.rt '                Frame::Less { .. } => true,' '                Frame::Less { .. } => false,'
mutant look-more lookahead matcher.rt '                Frame::More { .. } => true,' '                Frame::More { .. } => false,'
mutant undo-capture alternatives_take_the_first_that_matches matcher.rt '            store_usize(&mut m.starts, group, start);
            store_usize(&mut m.ends, group, end);
            Resume::Failing' '            Resume::Failing'
mutant undo-count alternatives_take_the_first_that_matches matcher.rt '            store_u64(&mut m.counts, register, value);
            Resume::Failing' '            Resume::Failing'
mutant look-choices lookahead matcher.rt '                Frame::Choice { .. } => true,' '                Frame::Choice { .. } => false,'
mutant look-place lookahead matcher.rt '    m.pos = pos;
    m.pc = resume;
    Step::Next' '    m.pc = resume;
    Step::Next'
mutant look-negative lookahead matcher.rt '    if negative {
        return Step::Fail;
    }
    m.pos = pos;' '    m.pos = pos;'
mutant close-backward lookbehind_matches_backward matcher.rt '                set_capture(m, group, m.pos, opened);' '                set_capture(m, group, opened, m.pos);'
mutant only-there finds_from_a_place matcher.rt '        if only_there {' '        if false {'
mutant reset every_match matcher.rt '                m.is_used = true;
                return Ok(Some' '                return Ok(Some'
mutant past-the-end finds_from_a_place matcher.rt '    if from > input.len() {
        return Err(SearchError::InvalidStart);
    }
' ''

# What it costs.
mutant steps-references long_work_costs_more_steps matcher.rt '                m.extra = m.extra.saturating_add(compared / COMPARED);
                match found' '                match found'
mutant steps-strings long_work_costs_more_steps matcher.rt '            m.extra = m.extra.saturating_add(compared / COMPARED).saturating_add(1);
' ''
mutant steps-clear long_work_costs_more_steps matcher.rt '            m.extra = m.extra.saturating_add(count);
' ''
mutant steps-groups long_work_costs_more_steps matcher.rt '        spend(left, slots.saturating_add(program.registers));
' ''
mutant steps-characters default_limits matcher.rt '            m.extra = m.extra.saturating_add(READ);
' ''
mutant memory a_search_stops_at_its_memory matcher.rt '        if m.stack.len() > most {' '        if false {'
mutant steps-all a_search_stops_at_its_steps regex.rt 'let found = search(self.program, input, &mut self.machine, self.at, false, &mut self.steps, self.memory);' 'let mut steps = self.steps;
        let found = search(self.program, input, &mut self.machine, self.at, false, &mut steps, self.memory);'
mutant limits-kept a_search_stops_at_its_steps regex.rt '        let Regex { program, limits: _ } = self;
        Regex { program, limits }' '        let Regex { program, limits: old } = self;
        let _ = limits;
        Regex { program, limits: old }'
mutant replaced-memory a_replacement_stops_at_its_memory regex.rt '    if out.len().saturating_add(more.len()) > memory {' '    if more.len() > memory {'
mutant limit-memory a_replacement_stops_at_its_memory limits.rt '            Some(most) => most,
            None => length.saturating_add(MEMORY),' '            Some(_) => length.saturating_add(MEMORY),
            None => length.saturating_add(MEMORY),'
mutant default-steps default_limits limits.rt 'None => (length as u64).saturating_mul(STEPS_FOR_A_BYTE).saturating_add(STEPS),' 'None => 100,'
mutant size-ranges programs_have_a_limit class.rt '    grow(p, value.chars.len(), dash)?;
' ''
mutant size-properties programs_have_a_limit class.rt '            grow(p, value.chars.len().saturating_sub(before), at)?;
' ''
mutant size-nested-strings programs_have_a_limit class.rt '        size = size.saturating_add(string.len()).saturating_add(1);
' ''
mutant steps-names a_replacement_stops_at_its_memory replace.rt 'found.groups_named(*index).saturating_add(1)' '1'
mutant steps-parts a_replacement_stops_at_its_memory replace.rt '        *steps -= cost as u64;
' ''

# Searching, replacing and splitting.
mutant byte-of-error places_of_problems regex.rt 'PatternError::new(byte_of(pattern, error.at()), error.problem())' 'error'
mutant start-boundary finds_from_a_place regex.rt '        if !text.is_char_boundary(start) {' '        if start > text.len() {'
mutant from-start finds_from_a_place regex.rt 'search(&self.program, input, &mut machine, start, false' 'search(&self.program, input, &mut machine, 0, false'
mutant after-empty every_match regex.rt 'let next = if found.end > found.start { Some(found.end) } else { next_place(self.program, input, found.end) };' 'let next = if found.end > found.start { Some(found.end) } else { None };'
mutant replace-first replaces regex.rt '            if only_first {' '            if false {'
mutant replace-rest replaces regex.rt '        append(&mut out, between(text, kept, text.len()), matches.memory)?;
' ''
mutant split-start splits regex.rt '(found.start == kept || found.start == text.len())' 'found.start == text.len()'
mutant split-end splits regex.rt '(found.start == kept || found.start == text.len())' 'found.start == kept'
mutant name-first duplicate_names_in_alternatives regex.rt '            if let Some(text) = self.group(group) {
                return Some(text);
            }' '            return self.group(group);'
mutant group-names named_groups program.rt '                    *slot = Some(entry.name.as_str());' ''
mutant two-digits replaces replace.rt '        if both >= 1 && both <= count {' '        if false {'
mutant two-digits-above replaces replace.rt '        if both >= 1 && both <= count {' '        if both >= 1 {'
mutant group-zero replaces replace.rt 'if first >= 1 && first <= count { Some((first, 1)) } else { None }' 'if first <= count { Some((first, 1)) } else { None }'
mutant dollar-twice replaces replace.rt '                parts.push(Part::Text(String::from(between(by, kept, first))));
                kept = second;' '                kept = second;'
mutant before replaces replace.rt 'Part::Before => found.around().0,' 'Part::Before => found.around().1,'
mutant after replaces replace.rt 'Part::After => found.around().1,' 'Part::After => "",'
mutant names-without replaces replace.rt 'let mut may_close = program.names.len() > 0;' 'let mut may_close = true;'
mutant escape-first escapes replace.rt 'if is_first && c.is_ascii_alphanumeric() {' 'if false {'
mutant escape-later escapes replace.rt 'if is_first && c.is_ascii_alphanumeric() {' 'if c.is_ascii_alphanumeric() {'
mutant escape-dash escapes replace.rt '        '\'','\'' | '\''-'\'' | '\''='\''' '        '\'','\'' | '\''='\'''
mutant escape-space escapes replace.rt 'if contains(&white_space(), c as u32) {' 'if false {'
mutant escape-four escapes replace.rt '        out.push(hex_digit(code / 0x1000));' '        out.push('\''0'\'');'
mutant digits places_of_problems error.rt '        left = left / 10;' '        left = left / 100;'
mutant of-flags places_of_problems error.rt '("a flag given twice", FLAGS)' '("a flag given twice", PATTERN)'

status=0
(cd "$work" && "$root/tools/bazel.sh" test --keep_going --jobs="${JOBS:-4}" --test_output=errors //...) > "$work/build.log" 2>&1 || status=$?
(cd "$work" && "$root/tools/bazel.sh" shutdown)

# fails NAME TEST: whether the test failed on that copy.
fails() {
  grep -E "^FAILED +strike::tests::$2(:|$)" "$work/bazel-testlogs/$1/strike_test/test.log" > /dev/null
}

# Without a defect every test has to pass, or a failure would say nothing. Bazel's status is 3 when only tests fail.
[ "$status" = 0 ] || [ "$status" = 3 ] || { echo "error: the build ended with $status and not with failed tests: see $work/build.log" >&2; exit 1; }
grep -E '^//unbroken:strike_test .*PASSED' "$work/build.log" > /dev/null ||
  { echo "error: the tests do not pass on the code as it is: see $work/build.log" >&2; exit 1; }

missed=0
for i in "${!names[@]}"; do
  if fails "${names[i]}" "${tests[i]}"; then
    echo "found   ${names[i]}: ${tests[i]} fails"
  else
    echo "MISSED  ${names[i]}: ${tests[i]} does not fail"
    missed=1
  fi
done
[ $missed = 0 ] || exit 1
echo "every defect was found: ${#names[@]}"
