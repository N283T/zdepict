//! Minimal CIF tokenizer for the drawing path.
//!
//! zmolsnap reads three categories of a PDBx/mmCIF entry (`atom_site`,
//! `struct_conf`, `struct_sheet_range`) and skips everything else, so this is
//! a tokenizer over one in-memory buffer and nothing more: no dictionary, no
//! save frames, no typed values. Tokens are slices of the input.

const std = @import("std");

pub const Token = union(enum) {
    /// `data_<name>`; the payload is the name.
    data: []const u8,
    loop,
    /// `_category.item`, including the leading underscore.
    tag: []const u8,
    value: Value,
    eof,
};

pub const Value = struct {
    text: []const u8,
    /// Quoted and text-field values are never the CIF null markers, even when
    /// their text is `.` or `?`.
    quoted: bool = false,

    pub fn isNull(self: Value) bool {
        return !self.quoted and self.text.len == 1 and (self.text[0] == '.' or self.text[0] == '?');
    }
};

pub const Error = error{ UnterminatedQuote, UnterminatedTextField };

pub const Tokenizer = struct {
    source: []const u8,
    pos: usize = 0,

    pub fn init(source: []const u8) Tokenizer {
        return .{ .source = source };
    }

    pub fn next(self: *Tokenizer) Error!Token {
        const s = self.source;
        // Whitespace and comments. A comment starts at `#` only where a token
        // could start, which is the only place this loop looks.
        while (self.pos < s.len) {
            const c = s[self.pos];
            if (c == ' ' or c == '\t' or c == '\n' or c == '\r') {
                self.pos += 1;
            } else if (c == '#') {
                while (self.pos < s.len and s[self.pos] != '\n') self.pos += 1;
            } else break;
        }
        if (self.pos >= s.len) return .eof;

        const start = self.pos;
        const c = s[start];
        const at_line_start = start == 0 or s[start - 1] == '\n';

        if (c == ';' and at_line_start) {
            // Text field: runs to the next line that begins with `;`.
            const body = start + 1;
            const end = std.mem.indexOfPos(u8, s, body, "\n;") orelse return error.UnterminatedTextField;
            self.pos = end + 2;
            return .{ .value = .{ .text = s[body..end], .quoted = true } };
        }

        if (c == '\'' or c == '"') {
            // The closing quote is the first one followed by whitespace or
            // the end of input; a quote inside a word does not close it.
            var i = start + 1;
            while (i < s.len and s[i] != '\n') : (i += 1) {
                if (s[i] == c and (i + 1 == s.len or isSpace(s[i + 1]))) {
                    self.pos = i + 1;
                    return .{ .value = .{ .text = s[start + 1 .. i], .quoted = true } };
                }
            }
            return error.UnterminatedQuote;
        }

        var end = start;
        while (end < s.len and !isSpace(s[end])) end += 1;
        self.pos = end;
        const word = s[start..end];

        if (c == '_') return .{ .tag = word };
        if (word.len >= 5 and std.ascii.eqlIgnoreCase(word[0..5], "data_")) return .{ .data = word[5..] };
        if (std.ascii.eqlIgnoreCase(word, "loop_")) return .loop;
        return .{ .value = .{ .text = word } };
    }
};

fn isSpace(c: u8) bool {
    return c == ' ' or c == '\t' or c == '\n' or c == '\r';
}

/// Splits `_category.item` into its two halves. The category keeps no
/// underscore.
pub fn splitTag(tag: []const u8) struct { category: []const u8, item: []const u8 } {
    const body = if (tag.len > 0 and tag[0] == '_') tag[1..] else tag;
    const dot = std.mem.indexOfScalar(u8, body, '.') orelse return .{ .category = body, .item = "" };
    return .{ .category = body[0..dot], .item = body[dot + 1 ..] };
}

test "tokenizer reads pairs, loops, quotes and text fields" {
    const text =
        \\data_DEMO
        \\# a comment
        \\_entry.id DEMO
        \\_struct.title 'It''s a "title"'
        \\loop_
        \\_atom_site.id
        \\_atom_site.label_atom_id
        \\1 "O5'"
        \\2 .
        \\_x.y
        \\;line one
        \\line two
        \\;
        \\
    ;
    var t = Tokenizer.init(text);
    try std.testing.expectEqualStrings("DEMO", (try t.next()).data);
    try std.testing.expectEqualStrings("_entry.id", (try t.next()).tag);
    try std.testing.expectEqualStrings("DEMO", (try t.next()).value.text);
    try std.testing.expectEqualStrings("_struct.title", (try t.next()).tag);
    try std.testing.expectEqualStrings("It''s a \"title\"", (try t.next()).value.text);
    try std.testing.expect((try t.next()) == .loop);
    try std.testing.expectEqualStrings("_atom_site.id", (try t.next()).tag);
    try std.testing.expectEqualStrings("_atom_site.label_atom_id", (try t.next()).tag);
    try std.testing.expectEqualStrings("1", (try t.next()).value.text);
    try std.testing.expectEqualStrings("O5'", (try t.next()).value.text);
    try std.testing.expectEqualStrings("2", (try t.next()).value.text);
    const dot = (try t.next()).value;
    try std.testing.expect(dot.isNull());
    try std.testing.expectEqualStrings("_x.y", (try t.next()).tag);
    const field = (try t.next()).value;
    try std.testing.expectEqualStrings("line one\nline two", field.text);
    try std.testing.expect(!field.isNull());
    try std.testing.expect((try t.next()) == .eof);
}

test "splitTag" {
    const parts = splitTag("_atom_site.Cartn_x");
    try std.testing.expectEqualStrings("atom_site", parts.category);
    try std.testing.expectEqualStrings("Cartn_x", parts.item);
}
