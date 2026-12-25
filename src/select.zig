//! Selections: a short text that names some of a structure's atoms.
//!
//! A selection is built from these, in the manner of ChimeraX:
//!
//! - `#2` or `#1,3`: of several structures drawn together, the one with this
//!   number; of an assembly, the copy.
//! - `/A` or `/A,B`: chains, by the ids the options choose (`ChainIds`):
//!   the file's own `label_asym_id` unless `--chain-ids auth`. A polymer
//!   chain brings the ligands and waters deposited with it, those that
//!   share its `auth_asym_id`, as they do by that id.
//! - `:10`, `:10-20`, `:10,15,20-30`: residues by number, the one people know
//!   them by (`auth_seq_id`, or `label_seq_id` where there is no other),
//!   whichever ids name the chains.
//!   `:52A`, `:100-100C`: with insertion codes, in either case. `:52` is
//!   every residue 52, 52A among them; in a range a number without a code
//!   comes before those with one, and as its end takes them all in. `:52A`
//!   is the component of that id where the structure has it, and `:52A-52A`
//!   the residue whatever it has.
//!   `:HEM` or `:ALA,GLY`: residues by component id. A word made of digits
//!   is a number where a residue has it, else a component id: `:759` is the
//!   ligand 759 of a structure without a residue 759.
//! - `@CA` or `@N,CA,C`: atoms by name.
//! - In a name, of a chain, a residue or an atom, `*` stands for any
//!   letters and `?` for any one: `@O*` is every atom whose name starts with
//!   O, `:?A?` every residue of a three-letter name with A in the middle,
//!   `/S*` every chain whose id starts with S. Chain ids alone tell upper
//!   case from lower.
//! - `element O` or `element FE,ZN` (also `elem`): atoms by element.
//! - The four may follow each other, each narrowing the one before:
//!   `/A:10-20@CA`, `#2/A`.
//! - Words: `all`, `protein`, `nucleic`, `polymer` (both), `ligand` (a
//!   hetero group of several atoms), `ion` (one of a single atom), `hetero`
//!   (both).
//! - `helix`, `strand`, `coil`: protein residues by their secondary
//!   structure, as a cartoon draws it (`--ss`); a coil is one in neither.
//! - `within 4 of <selection>`: every residue with an atom 4 A or nearer to
//!   an atom of the selection, that selection's own residues included.
//! - `b>=70`, `b<50` (also `>`, `<=`, `=`): atoms by their B-factor
//!   (`B_iso_or_equiv`), which in a predicted model (AlphaFold DB) is the
//!   pLDDT, 0 to 100.
//! - `~x` or `not x`, `x & y` or `x and y`, `x | y` or `x or y`, binding in
//!   that order, and parentheses.
//!
//! Water and hydrogen are not read and so are never selected. In an
//! assembly a chain id names every copy of the chain.

const std = @import("std");
const scene = @import("scene.zig");
const structure = @import("structure.zig");
const vec = @import("vec.zig");

const Allocator = std.mem.Allocator;
const Atom = structure.Atom;

pub const Error = error{BadSelection} || Allocator.Error;

/// How far each atom is from the nearest of those of `from`, in angstroms;
/// infinite past `reach`.
pub fn distances(arena: Allocator, atoms: []const Atom, from: []const bool, reach: f32) Allocator.Error![]f32 {
    const out = try arena.alloc(f32, atoms.len);
    @memset(out, std.math.inf(f32));
    const Cell = [3]i32;
    const size = @max(reach, 1);
    const cellOf = struct {
        fn of(p: vec.Vec3, by: f32) Cell {
            return .{ vec.cell(p[0] / by), vec.cell(p[1] / by), vec.cell(p[2] / by) };
        }
    }.of;
    var cells: std.AutoHashMapUnmanaged(Cell, std.ArrayList(vec.Vec3)) = .empty;
    for (atoms, from, out) |atom, chosen, *away| {
        if (!chosen) continue;
        away.* = 0;
        const entry = try cells.getOrPut(arena, cellOf(atom.pos, size));
        if (!entry.found_existing) entry.value_ptr.* = .empty;
        try entry.value_ptr.append(arena, atom.pos);
    }
    if (cells.count() == 0) return out;
    for (atoms, out) |atom, *away| {
        if (away.* == 0) continue;
        const home = cellOf(atom.pos, size);
        for ([_]i32{ -1, 0, 1 }) |dx| for ([_]i32{ -1, 0, 1 }) |dy| for ([_]i32{ -1, 0, 1 }) |dz| {
            const list = cells.get(.{ home[0] + dx, home[1] + dy, home[2] + dz }) orelse continue;
            for (list.items) |other| away.* = @min(away.*, vec.distance(atom.pos, other));
        };
        if (away.* > reach) away.* = std.math.inf(f32);
    }
    return out;
}

/// Whether each atom of `s` is selected by `text`. An empty text selects
/// nothing.
pub fn evaluate(arena: Allocator, s: *const structure.Structure, text: []const u8, ids: structure.ChainIds) Error![]bool {
    var parser: Parser = .{ .arena = arena, .s = s, .text = text, .ids = ids };
    parser.skip();
    if (parser.at == text.len) {
        const none = try arena.alloc(bool, s.atoms.len);
        @memset(none, false);
        return none;
    }
    const mask = try parser.either();
    parser.skip();
    if (parser.at != text.len) return error.BadSelection;
    return mask;
}

/// As `evaluate`, with every residue that has a selected atom selected
/// whole.
pub fn residues(arena: Allocator, s: *const structure.Structure, text: []const u8, ids: structure.ChainIds) Error![]bool {
    const mask = try evaluate(arena, s, text, ids);
    wholeGroups(s.atoms, mask);
    return mask;
}

/// As `evaluate`, atom by atom, with a text that is not a selection
/// selecting nothing.
pub fn lenientAtoms(arena: Allocator, s: *const structure.Structure, text: []const u8, ids: structure.ChainIds) Allocator.Error![]bool {
    return evaluate(arena, s, text, ids) catch |err| switch (err) {
        error.BadSelection => blk: {
            const none = try arena.alloc(bool, s.atoms.len);
            @memset(none, false);
            break :blk none;
        },
        error.OutOfMemory => error.OutOfMemory,
    };
}

/// As `residues`, for drawing: a text that is not a selection selects
/// nothing. Whoever takes the text from a person checks it with `valid`.
pub fn lenient(arena: Allocator, s: *const structure.Structure, text: []const u8, ids: structure.ChainIds) Allocator.Error![]bool {
    return residues(arena, s, text, ids) catch |err| switch (err) {
        error.BadSelection => blk: {
            const none = try arena.alloc(bool, s.atoms.len);
            @memset(none, false);
            break :blk none;
        },
        error.OutOfMemory => error.OutOfMemory,
    };
}

/// Whether `text` is a selection.
pub fn valid(gpa: Allocator, text: []const u8) bool {
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    var empty: structure.Structure = .{ .arena = undefined };
    _ = evaluate(arena.allocator(), &empty, text, .label) catch return false;
    return true;
}

/// For a text that is not a selection because a word runs straight into
/// an address, such as `protein@CA`, the selection meant, written into
/// `buffer`: `protein & @CA`. `null` when there is no such word.
pub fn suggest(buffer: []u8, text: []const u8) ?[]const u8 {
    var at: usize = 0;
    while (at < text.len) : (at += 1) {
        // A word starts a token, and is not a name in an address (`:ALL`).
        if (at > 0 and (std.ascii.isAlphanumeric(text[at - 1]) or std.mem.indexOfScalar(u8, "_/:@,", text[at - 1]) != null)) continue;
        inline for (comptime std.enums.values(Word)) |word| {
            const name = @tagName(word);
            const end = at + name.len;
            if (end < text.len and std.ascii.startsWithIgnoreCase(text[at..], name) and std.mem.indexOfScalar(u8, "#/:@", text[end]) != null) {
                return std.fmt.bufPrint(buffer, "{s} & {s}", .{ text[0..end], text[end..] }) catch null;
            }
        }
    }
    return null;
}

/// Whether a name holds a wildcard, `*` or `?`.
pub fn isPattern(name: []const u8) bool {
    return std.mem.indexOfAny(u8, name, "*?") != null;
}

/// Whether `text` fits `pattern`, letter case aside: `*` stands for any
/// letters, none included, and `?` for any one.
pub fn matches(pattern: []const u8, text: []const u8) bool {
    if (pattern.len == 0) return text.len == 0;
    if (pattern[0] == '*') {
        for (0..text.len + 1) |skipped| {
            if (matches(pattern[1..], text[skipped..])) return true;
        }
        return false;
    }
    if (text.len == 0) return false;
    if (pattern[0] != '?' and std.ascii.toUpper(pattern[0]) != std.ascii.toUpper(text[0])) return false;
    return matches(pattern[1..], text[1..]);
}

/// As `matches`, for chain ids: `A` and `a` are two chains.
pub fn fits(pattern: []const u8, id: []const u8) bool {
    if (pattern.len == 0) return id.len == 0;
    if (pattern[0] == '*') return fits(pattern[1..], id) or (id.len > 0 and fits(pattern, id[1..]));
    if (id.len == 0 or (pattern[0] != '?' and pattern[0] != id[0])) return false;
    return fits(pattern[1..], id[1..]);
}

/// Whether `text`, a selection, names atoms rather than residues alone:
/// by name (`@`) or by element (`element`). A selection that is not one
/// names none.
pub fn namesAtoms(gpa: Allocator, text: []const u8) bool {
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    var empty: structure.Structure = .{ .arena = undefined };
    var parser: Parser = .{ .arena = arena.allocator(), .s = &empty, .text = text, .ids = .label };
    parser.skip();
    if (parser.at == text.len) return false;
    _ = parser.either() catch return false;
    return parser.names_atoms;
}

fn wholeGroups(atoms: []const Atom, mask: []bool) void {
    var start: usize = 0;
    while (start < atoms.len) {
        var end = start + 1;
        var any = mask[start];
        while (end < atoms.len and atoms[end].group == atoms[start].group) : (end += 1) any = any or mask[end];
        if (any) @memset(mask[start..end], true);
        start = end;
    }
}

const Word = enum { all, protein, nucleic, polymer, ligand, ion, hetero, helix, strand, coil };

/// Where a residue is among those of its chain: its number and its
/// insertion code, a space where it has none.
const Place = struct {
    number: i32,
    code: u8 = ' ',

    fn before(self: Place, other: Place) bool {
        return self.number < other.number or (self.number == other.number and self.code < other.code);
    }
};

const Parser = struct {
    arena: Allocator,
    s: *const structure.Structure,
    text: []const u8,
    ids: structure.ChainIds,
    at: usize = 0,
    /// How deep `one` is in itself: a selection is not nested without end.
    depth: usize = 0,
    /// Whether the selection names atoms: by name (`@`) or by element.
    names_atoms: bool = false,

    fn skip(self: *Parser) void {
        while (self.at < self.text.len and std.ascii.isWhitespace(self.text[self.at])) self.at += 1;
    }

    fn peek(self: *Parser) ?u8 {
        self.skip();
        return if (self.at < self.text.len) self.text[self.at] else null;
    }

    /// Takes `word` when it is next and stands alone.
    fn take(self: *Parser, word: []const u8) bool {
        self.skip();
        const rest = self.text[self.at..];
        if (!std.ascii.startsWithIgnoreCase(rest, word)) return false;
        if (rest.len > word.len and (std.ascii.isAlphanumeric(rest[word.len]) or rest[word.len] == '_')) return false;
        self.at += word.len;
        return true;
    }

    fn takeChar(self: *Parser, c: u8) bool {
        if (self.peek() != c) return false;
        self.at += 1;
        return true;
    }

    fn mask(self: *Parser, value: bool) Allocator.Error![]bool {
        const out = try self.arena.alloc(bool, self.s.atoms.len);
        @memset(out, value);
        return out;
    }

    fn either(self: *Parser) Error![]bool {
        const out = try self.both();
        while (self.takeChar('|') or self.take("or")) {
            const other = try self.both();
            for (out, other) |*a, b| a.* = a.* or b;
        }
        return out;
    }

    fn both(self: *Parser) Error![]bool {
        const out = try self.one();
        while (self.takeChar('&') or self.take("and")) {
            const other = try self.one();
            for (out, other) |*a, b| a.* = a.* and b;
        }
        return out;
    }

    fn one(self: *Parser) Error![]bool {
        if (self.depth >= 100) return error.BadSelection;
        self.depth += 1;
        defer self.depth -= 1;
        if (self.takeChar('~') or self.take("not")) {
            const out = try self.one();
            for (out) |*a| a.* = !a.*;
            return out;
        }
        if (self.take("within")) {
            self.skip();
            const start = self.at;
            while (self.at < self.text.len and (std.ascii.isDigit(self.text[self.at]) or self.text[self.at] == '.')) self.at += 1;
            const reach = std.fmt.parseFloat(f32, self.text[start..self.at]) catch return error.BadSelection;
            if (!(reach > 0 and reach <= 100)) return error.BadSelection;
            if (!self.take("of")) return error.BadSelection;
            const from = try self.one();
            return self.near(from, reach);
        }
        if (self.takeChar('(')) {
            const out = try self.either();
            if (!self.takeChar(')')) return error.BadSelection;
            return out;
        }
        if (self.take("b")) return self.byB();
        if (self.take("element") or self.take("elem")) return self.byElement();
        const next = self.peek() orelse return error.BadSelection;
        if (next == '#' or next == '/' or next == ':' or next == '@') return self.address();
        inline for (comptime std.enums.values(Word)) |word| {
            if (self.take(@tagName(word))) return switch (word) {
                .helix => self.bySs(.helix),
                .strand => self.bySs(.strand),
                .coil => self.bySs(.coil),
                else => self.named(word),
            };
        }
        return error.BadSelection;
    }

    fn named(self: *Parser, word: Word) Allocator.Error![]bool {
        const atoms = self.s.atoms;
        const out = try self.mask(false);
        var start: usize = 0;
        while (start < atoms.len) {
            var end = start + 1;
            while (end < atoms.len and atoms[end].group == atoms[start].group) end += 1;
            defer start = end;
            const hetero = atoms[start].hetero;
            var amino = false;
            var nucleotide = false;
            if (!hetero) {
                for (atoms[start..end]) |atom| {
                    if (atom.name_key == comptime structure.nameKey("CA")) amino = true;
                    if (atom.name_key == comptime structure.nameKey("P")) nucleotide = true;
                    if (atom.name_key == comptime structure.nameKey("C4'")) nucleotide = true;
                }
            }
            const chosen = switch (word) {
                .all => true,
                .protein => amino,
                .nucleic => nucleotide and !amino,
                .polymer => !hetero,
                .ligand => hetero and end - start > 1,
                .ion => hetero and end - start == 1,
                .hetero => hetero,
                .helix, .strand, .coil => unreachable,
            };
            if (chosen) @memset(out[start..end], true);
        }
        return out;
    }

    /// The protein residues in this secondary structure.
    fn bySs(self: *Parser, ss: structure.SecondaryStructure) Allocator.Error![]bool {
        const s = self.s;
        const out = try self.mask(false);
        var cursor: scene.ResidueCursor = .{};
        for (s.atoms, out) |atom, *chosen| {
            const chain = cursor.chainOf(s, atom) orelse continue;
            const residue = s.chains[chain].residues[cursor.residueOf(s, atom) orelse continue];
            chosen.* = residue.kind == .protein and residue.ss == ss;
        }
        return out;
    }

    /// The atoms whose B-factor compares with a number as the text after
    /// `b` says: `>=70`, `<50`, `>`, `<=` or `=`.
    fn byB(self: *Parser) Error![]bool {
        self.skip();
        const rest = self.text[self.at..];
        const Compare = enum { at_least, above, at_most, below, equal };
        const how: Compare, const length: usize = if (std.mem.startsWith(u8, rest, ">="))
            .{ .at_least, 2 }
        else if (std.mem.startsWith(u8, rest, "<="))
            .{ .at_most, 2 }
        else if (std.mem.startsWith(u8, rest, ">"))
            .{ .above, 1 }
        else if (std.mem.startsWith(u8, rest, "<"))
            .{ .below, 1 }
        else if (std.mem.startsWith(u8, rest, "="))
            .{ .equal, 1 }
        else
            return error.BadSelection;
        self.at += length;
        self.skip();
        const start = self.at;
        if (self.at < self.text.len and self.text[self.at] == '-') self.at += 1;
        while (self.at < self.text.len and (std.ascii.isDigit(self.text[self.at]) or self.text[self.at] == '.')) self.at += 1;
        const limit = std.fmt.parseFloat(f32, self.text[start..self.at]) catch return error.BadSelection;
        const out = try self.mask(false);
        for (self.s.atoms, out) |atom, *chosen| chosen.* = switch (how) {
            .at_least => atom.b_factor >= limit,
            .above => atom.b_factor > limit,
            .at_most => atom.b_factor <= limit,
            .below => atom.b_factor < limit,
            .equal => atom.b_factor == limit,
        };
        return out;
    }

    /// The atoms of the elements a list names, such as `O` or `FE,ZN`.
    fn byElement(self: *Parser) Error![]bool {
        self.names_atoms = true;
        self.skip();
        const out = try self.mask(false);
        while (true) {
            const name = self.item();
            if (name.len == 0 or name.len > 2) return error.BadSelection;
            for (self.s.atoms, out) |atom, *chosen| {
                if (std.ascii.eqlIgnoreCase(std.mem.trimEnd(u8, &atom.element, " "), name)) chosen.* = true;
            }
            if (!self.comma()) break;
        }
        return out;
    }

    /// One item of a list: up to a comma or whatever ends the list.
    fn item(self: *Parser) []const u8 {
        const start = self.at;
        while (self.at < self.text.len) : (self.at += 1) {
            const c = self.text[self.at];
            if (std.ascii.isWhitespace(c) or std.mem.indexOfScalar(u8, ",#/:@()|&~", c) != null) break;
        }
        return self.text[start..self.at];
    }

    /// `#models`, `/chains`, `:residues` and `@atoms`, any of them, in that
    /// order.
    fn address(self: *Parser) Error![]bool {
        const s = self.s;
        const out = try self.mask(true);
        if (self.at < self.text.len and self.text[self.at] == '#') {
            self.at += 1;
            @memset(out, false);
            while (true) {
                const wanted = self.number() orelse return error.BadSelection;
                if (wanted < 1) return error.BadSelection;
                for (s.atoms, out) |atom, *k| {
                    if (s.copyOf(atom.chain) == wanted) k.* = true;
                }
                if (!self.comma()) break;
            }
        }
        if (self.at < self.text.len and self.text[self.at] == '/') {
            self.at += 1;
            const keep = try self.mask(false);
            while (true) {
                const id = self.item();
                if (id.len == 0) return error.BadSelection;
                const names = struct {
                    fn f(name: []const u8, chain: []const u8) bool {
                        return std.mem.eql(u8, name, chain) or (isPattern(name) and fits(name, chain));
                    }
                }.f;
                var last: ?u32 = null;
                var named_last = false;
                for (s.atoms, keep) |atom, *k| {
                    if (last != atom.chain) {
                        last = atom.chain;
                        named_last = names(id, s.chainId(atom.chain, self.ids));
                    }
                    if (named_last) k.* = true;
                }
                // By the file's own ids a ligand has a chain of its own:
                // it comes with the polymer chain it was deposited with,
                // the one whose author id it shares.
                if (self.ids == .label) {
                    for (s.chains) |chain| {
                        if (chain.auth.len == 0 or !names(id, chain.asym)) continue;
                        for (s.atoms, keep) |atom, *k| {
                            if (atom.hetero and std.mem.eql(u8, s.chainId(atom.chain, .auth), chain.auth)) k.* = true;
                        }
                    }
                }
                if (!self.comma()) break;
            }
            for (out, keep) |*a, k| a.* = a.* and k;
        }
        if (self.at < self.text.len and self.text[self.at] == ':') {
            self.at += 1;
            const keep = try self.mask(false);
            while (true) {
                // A number may be negative, which a plain item would not
                // tell from a range.
                const start = self.at;
                const from = self.place();
                const ranged = from != null and self.at < self.text.len and self.text[self.at] == '-';
                const is_number = if (from) |residue|
                    ranged or !self.hasComponent(self.text[start..self.at]) or (residue.code == ' ' and self.hasNumber(residue.number))
                else
                    false;
                if (is_number) {
                    var low = from.?;
                    var high = low;
                    if (ranged) {
                        self.at += 1;
                        high = self.place() orelse return error.BadSelection;
                        if (high.before(low)) std.mem.swap(Place, &low, &high);
                    }
                    // Without a code the end is the last of its number.
                    if (high.code == ' ') high.code = std.math.maxInt(u8);
                    for (s.atoms, keep) |atom, *k| {
                        const here: Place = .{ .number = atom.number, .code = std.ascii.toUpper(atom.insertion) };
                        if (!here.before(low) and !high.before(here)) k.* = true;
                    }
                } else {
                    self.at = start;
                    const name = self.item();
                    if (name.len == 0 or name.len > 16) return error.BadSelection;
                    if (isPattern(name)) {
                        for (s.components) |component| {
                            if (!matches(name, component.id)) continue;
                            for (s.atoms, keep) |atom, *k| {
                                if (atom.comp_key == component.key) k.* = true;
                            }
                        }
                    } else {
                        var buffer: [16]u8 = undefined;
                        const key = structure.nameKey(std.ascii.upperString(&buffer, name));
                        for (s.atoms, keep) |atom, *k| {
                            if (atom.comp_key == key) k.* = true;
                        }
                    }
                }
                if (!self.comma()) break;
            }
            for (out, keep) |*a, k| a.* = a.* and k;
        }
        if (self.at < self.text.len and self.text[self.at] == '@') {
            self.at += 1;
            self.names_atoms = true;
            const keep = try self.mask(false);
            while (true) {
                const name = self.item();
                if (name.len == 0 or name.len > 16) return error.BadSelection;
                if (isPattern(name)) {
                    for (s.atoms, keep) |*atom, *k| {
                        if (matches(name, atom.nameText())) k.* = true;
                    }
                } else {
                    var buffer: [16]u8 = undefined;
                    const key = structure.nameKey(std.ascii.upperString(&buffer, name));
                    for (s.atoms, keep) |atom, *k| {
                        if (atom.name_key == key) k.* = true;
                    }
                }
                if (!self.comma()) break;
            }
            for (out, keep) |*a, k| a.* = a.* and k;
        }
        return out;
    }

    fn comma(self: *Parser) bool {
        if (self.at < self.text.len and self.text[self.at] == ',') {
            self.at += 1;
            return true;
        }
        return false;
    }

    /// A residue's number, with an insertion code or without, and nothing but
    /// a list's punctuation after it.
    fn place(self: *Parser) ?Place {
        if (self.number()) |value| return .{ .number = value };
        const start = self.at;
        var end = start;
        if (end < self.text.len and self.text[end] == '-') end += 1;
        const digits = end;
        while (end < self.text.len and std.ascii.isDigit(self.text[end])) end += 1;
        if (end == digits or end == self.text.len or !std.ascii.isAlphabetic(self.text[end])) return null;
        const value = std.fmt.parseInt(i32, self.text[start..end], 10) catch return null;
        const code = std.ascii.toUpper(self.text[end]);
        end += 1;
        if (end < self.text.len and !std.ascii.isWhitespace(self.text[end]) and std.mem.indexOfScalar(u8, ",-#/:@()|&~", self.text[end]) == null) return null;
        self.at = end;
        return .{ .number = value, .code = code };
    }

    /// Whether the structure has a component of this id, in either case.
    fn hasComponent(self: *Parser, id: []const u8) bool {
        for (self.s.components) |component| {
            if (std.ascii.eqlIgnoreCase(component.id, id)) return true;
        }
        return false;
    }

    /// Whether a residue of the structure, with any insertion code, has this
    /// number.
    fn hasNumber(self: *Parser, wanted: i32) bool {
        for (self.s.atoms) |atom| {
            if (atom.number == wanted) return true;
        }
        return false;
    }

    /// An integer with nothing but a list's punctuation after it.
    fn number(self: *Parser) ?i32 {
        const start = self.at;
        var end = start;
        if (end < self.text.len and self.text[end] == '-') end += 1;
        const digits = end;
        while (end < self.text.len and std.ascii.isDigit(self.text[end])) end += 1;
        if (end == digits) return null;
        if (end < self.text.len and (std.ascii.isAlphabetic(self.text[end]) or std.mem.indexOfScalar(u8, "_'*?", self.text[end]) != null)) return null;
        const value = std.fmt.parseInt(i32, self.text[start..end], 10) catch return null;
        self.at = end;
        return value;
    }

    /// The residues with an atom within `reach` of an atom of `from`.
    fn near(self: *Parser, from: []const bool, reach: f32) Allocator.Error![]bool {
        const atoms = self.s.atoms;
        const out = try self.mask(false);
        for (out, try distances(self.arena, atoms, from, reach)) |*hit, away| hit.* = away <= reach;
        wholeGroups(atoms, out);
        return out;
    }
};

const demo =
    \\data_SEL
    \\loop_
    \\_atom_site.type_symbol
    \\_atom_site.label_atom_id
    \\_atom_site.label_comp_id
    \\_atom_site.label_asym_id
    \\_atom_site.auth_asym_id
    \\_atom_site.label_seq_id
    \\_atom_site.auth_seq_id
    \\_atom_site.Cartn_x
    \\_atom_site.Cartn_y
    \\_atom_site.Cartn_z
    \\N N ALA A H 1 11 0.0 0.0 0.0
    \\C CA ALA A H 1 11 1.5 0.0 0.0
    \\C CB ALA A H 1 11 1.5 1.5 0.0
    \\C CA GLY A H 2 12 5.3 0.0 0.0
    \\C CA SER A H 3 13 9.1 0.0 0.0
    \\P P DA B L 1 1 0.0 30.0 0.0
    \\C "C4'" DA B L 1 1 0.0 31.5 0.0
    \\C C1 LIG C H . 201 1.5 4.5 0.0
    \\O O1 LIG C H . 201 1.5 5.9 0.0
    \\ZN ZN ZN D L . 301 0.0 33.0 0.0
    \\#
    \\
;

fn expectSelected(s: *const structure.Structure, text: []const u8, ids: structure.ChainIds, expected: []const u8) !void {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const mask = try evaluate(arena.allocator(), s, text, ids);
    var shown: [32]u8 = undefined;
    for (mask, shown[0..mask.len]) |chosen, *c| c.* = if (chosen) '1' else '0';
    try std.testing.expectEqualStrings(expected, shown[0..mask.len]);
}

test "selections name chains, residues, atoms and kinds" {
    var s = try structure.read(std.testing.allocator, demo, .{});
    defer s.deinit();
    try expectSelected(&s, "", .label, "0000000000");
    try expectSelected(&s, "all", .label, "1111111111");
    // The ligand of chain C was deposited with chain A (author id H).
    try expectSelected(&s, "/A", .label, "1111100110");
    try expectSelected(&s, "/C", .label, "0000000110");
    try expectSelected(&s, "/A & protein", .label, "1111100000");
    try expectSelected(&s, "/H", .auth, "1111100110");
    try expectSelected(&s, "/A,B", .label, "1111111111");
    try expectSelected(&s, ":12-13", .label, "0001100000");
    try expectSelected(&s, ":11,13", .label, "1110100000");
    try expectSelected(&s, ":ala,LIG", .label, "1110000110");
    try expectSelected(&s, "/A:11@CA,CB", .label, "0110000000");
    try expectSelected(&s, "@ca", .label, "0101100000");
    try expectSelected(&s, "protein", .label, "1111100000");
    try expectSelected(&s, "nucleic", .label, "0000011000");
    try expectSelected(&s, "ligand", .label, "0000000110");
    try expectSelected(&s, "ion", .label, "0000000001");
    try expectSelected(&s, "hetero | nucleic", .label, "0000011111");
    try expectSelected(&s, "protein & ~:12", .label, "1110100000");
    try expectSelected(&s, "not (protein or nucleic)", .label, "0000000111");
    // CB is 3 A from the ligand; the whole alanine comes with it.
    try expectSelected(&s, "within 3.5 of ligand", .label, "1110000110");
    try expectSelected(&s, "within 3.5 of ligand & protein", .label, "1110000000");
    try expectSelected(&s, "within 3 of ion", .label, "0000011001");
}

test "names take wildcards, and atoms are selected by element" {
    var s = try structure.read(std.testing.allocator, demo, .{});
    defer s.deinit();
    try expectSelected(&s, "@C*", .label, "0111101100");
    try expectSelected(&s, "@?", .label, "1000010000");
    try expectSelected(&s, ":?L?", .label, "1111000000");
    try expectSelected(&s, ":l*,ZN", .label, "0000000111");
    try expectSelected(&s, "element C", .label, "0111101100");
    try expectSelected(&s, "elem O,zn", .label, "0000000011");
    try expectSelected(&s, "protein & ~element C", .label, "1000000000");
    try std.testing.expect(!valid(std.testing.allocator, "element"));
    try std.testing.expect(namesAtoms(std.testing.allocator, "/A & element N"));
    try std.testing.expect(namesAtoms(std.testing.allocator, ":10@CA"));
    try std.testing.expect(!namesAtoms(std.testing.allocator, "/A:10-20 | ligand"));
    try std.testing.expect(matches("*", ""));
    try std.testing.expect(!matches("O?", "O"));
}

test "chain ids take wildcards, letter case told apart" {
    var s = try structure.read(std.testing.allocator, demo, .{});
    defer s.deinit();
    try expectSelected(&s, "/*", .label, "1111111111");
    try expectSelected(&s, "/?", .auth, "1111111111");
    try expectSelected(&s, "/H*", .auth, "1111100110");
    try expectSelected(&s, "/h*", .auth, "0000000000");
    // With the ligand deposited with it, as by the id itself.
    try expectSelected(&s, "/A*", .label, "1111100110");
    try expectSelected(&s, "/A*:LIG", .label, "0000000110");
    try expectSelected(&s, "/??", .label, "0000000000");
    try std.testing.expect(fits("S*A", "S12A") and fits("*", "") and !fits("S*A", "S12B"));
}

test "atoms are selected by their B-factor, which is pLDDT in a predicted model" {
    var s = try structure.read(std.testing.allocator, demo, .{});
    defer s.deinit();
    for (s.atoms, 0..) |*atom, k| atom.b_factor = @floatFromInt(10 * k);
    try expectSelected(&s, "b>=70", .label, "0000000111");
    try expectSelected(&s, "b > 70", .label, "0000000011");
    try expectSelected(&s, "b<20", .label, "1100000000");
    try expectSelected(&s, "b<=20", .label, "1110000000");
    try expectSelected(&s, "b=50", .label, "0000010000");
    try expectSelected(&s, "protein & b>=30", .label, "0001100000");
    try std.testing.expect(!valid(std.testing.allocator, "b"));
    try std.testing.expect(!valid(std.testing.allocator, "b>"));
    try std.testing.expect(!valid(std.testing.allocator, "b!70"));
}

test "residues are selected by their secondary structure" {
    var s = try structure.read(std.testing.allocator, demo, .{});
    defer s.deinit();
    s.chains[0].residues[0].ss = .helix;
    s.chains[0].residues[1].ss = .strand;
    try expectSelected(&s, "helix", .label, "1110000000");
    try expectSelected(&s, "strand", .label, "0001000000");
    // Neither of the two; a nucleotide and a ligand are none of them.
    try expectSelected(&s, "coil", .label, "0000100000");
    try expectSelected(&s, "/A & (helix | strand)", .label, "1111000000");
    try expectSelected(&s, "Helix & @CA", .label, "0100000000");
    try std.testing.expect(!valid(std.testing.allocator, "helices"));
    try std.testing.expect(!namesAtoms(std.testing.allocator, "helix"));
    var buffer: [64]u8 = undefined;
    try std.testing.expectEqualStrings("helix & @CA", suggest(&buffer, "helix@CA").?);
}

test "a residue is named with its insertion code" {
    const head = "data_T\nloop_\n_atom_site.type_symbol\n_atom_site.label_atom_id\n_atom_site.label_comp_id\n_atom_site.label_asym_id\n" ++
        "_atom_site.label_seq_id\n_atom_site.auth_seq_id\n_atom_site.pdbx_PDB_ins_code\n_atom_site.Cartn_x\n_atom_site.Cartn_y\n_atom_site.Cartn_z\n";
    const chain = "C CA SER A 1 99 ? 0.0 0.0 0.0\nC CA GLY A 2 100 ? 3.8 0.0 0.0\nC CA ALA A 3 100 A 7.6 0.0 0.0\n" ++
        "C CA ALA A 4 100 B 11.4 0.0 0.0\nC CA TYR A 5 101 ? 15.2 0.0 0.0\n";
    {
        var s = try structure.read(std.testing.allocator, head ++ chain ++ "C C1 LIG B . 5 ? 0.0 9.0 0.0\n", .{});
        defer s.deinit();
        try expectSelected(&s, ":100", .label, "011100");
        try expectSelected(&s, ":100A", .label, "001000");
        try expectSelected(&s, ":100b@CA", .label, "000100");
        try expectSelected(&s, "/A:100A,101", .label, "001010");
        try expectSelected(&s, ":100 & ~:100A-100Z", .label, "010000");
        try expectSelected(&s, ":100-100A", .label, "011000");
        try expectSelected(&s, ":100A-101", .label, "001110");
        try expectSelected(&s, ":99-100", .label, "111100");
        try expectSelected(&s, ":101-100B", .label, "000110");
        try expectSelected(&s, ":100C", .label, "000000");
    }
    // A component of that id is meant where there is one; a range is always
    // of numbers.
    var s = try structure.read(std.testing.allocator, head ++ chain ++ "C C1 100A B . 5 ? 0.0 9.0 0.0\n", .{});
    defer s.deinit();
    try expectSelected(&s, ":100A", .label, "000001");
    try expectSelected(&s, ":100A-100A", .label, "001000");
    for ([_][]const u8{ ":52A-", ":52A-B" }) |text| try std.testing.expect(!valid(std.testing.allocator, text));
    for ([_][]const u8{ ":-5A--2", ":52A", ":2MG", ":5MC,6A" }) |text| try std.testing.expect(valid(std.testing.allocator, text));
}

test "digits name a component where no residue has the number" {
    const text = "data_T\nloop_\n_atom_site.type_symbol\n_atom_site.label_atom_id\n_atom_site.label_comp_id\n_atom_site.label_asym_id\n" ++
        "_atom_site.label_seq_id\n_atom_site.auth_seq_id\n_atom_site.Cartn_x\n_atom_site.Cartn_y\n_atom_site.Cartn_z\n" ++
        "C CA SER A 1 99 0.0 0.0 0.0\nC CA GLY A 2 100 3.8 0.0 0.0\nC C1 759 B . 301 0.0 9.0 0.0\nC C1 100 C . 302 0.0 18.0 0.0\nC C1 017 D . 303 0.0 27.0 0.0\n";
    var s = try structure.read(std.testing.allocator, text, .{});
    defer s.deinit();
    try expectSelected(&s, ":759", .label, "00100");
    try expectSelected(&s, "/B:759@C1", .label, "00100");
    try expectSelected(&s, ":99,759", .label, "10100");
    try expectSelected(&s, ":017", .label, "00001");
    // A residue's number comes first, and a range is always of numbers.
    try expectSelected(&s, ":100", .label, "01000");
    try expectSelected(&s, ":759-759", .label, "00000");
    // A wildcard makes a name of it.
    try expectSelected(&s, ":100*", .label, "00010");
}

test "a word run into an address is not a selection, and the one meant is suggested" {
    try std.testing.expect(!valid(std.testing.allocator, "protein@CA"));
    var buffer: [64]u8 = undefined;
    try std.testing.expectEqualStrings("protein & @CA", suggest(&buffer, "protein@CA").?);
    try std.testing.expectEqualStrings("/A & ligand & :HEM", suggest(&buffer, "/A & ligand:HEM").?);
    try std.testing.expect(valid(std.testing.allocator, suggest(&buffer, "polymer/B").?));
    try std.testing.expectEqual(@as(?[]const u8, null), suggest(&buffer, "protein & @CA"));
    try std.testing.expectEqual(@as(?[]const u8, null), suggest(&buffer, ":ALL@CA"));
}

test "a text that is not a selection is refused" {
    const gpa = std.testing.allocator;
    for ([_][]const u8{ "/", ":", "/A:", "protein &", "(protein", "within of ligand", "within 4 ligand", "nonsense", ":10-", "protein ligand" }) |text| {
        try std.testing.expect(!valid(gpa, text));
    }
    for ([_][]const u8{ "/A", " /A:10-20@CA ", ":-5--2", "~ion", "within 4 of (ligand | ion)" }) |text| {
        try std.testing.expect(valid(gpa, text));
    }
}

test "every residue of a selection is taken whole" {
    var s = try structure.read(std.testing.allocator, demo, .{});
    defer s.deinit();
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const mask = try residues(arena.allocator(), &s, "@CB", .label);
    try std.testing.expectEqualSlices(bool, &.{ true, true, true, false, false, false, false, false, false, false }, mask);
}
