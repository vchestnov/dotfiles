#include "math-tui-completion.hpp"

#include <algorithm>
#include <codecvt>
#include <cstdio>
#include <cstdlib>
#include <cwctype>
#include <dlfcn.h>
#include <fstream>
#include <locale>
#include <map>
#include <memory>
#include <optional>
#include <span>
#include <string>
#include <string_view>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>
#include <vector>

struct console_t {
    int read_input(std::vector<unsigned int>& prompt);
};
struct termline_t;
struct hist_entry_t;

using KeyAction = void (*)(console_t*, void*);
using KeyMap = std::map<std::string, KeyAction>;

struct keymap_t {
    KeyAction get_action_for_key(KeyMap* map, std::string key);
};

struct input_t {
    void paint();
    void reset();
    int draw_string(unsigned long column, std::vector<unsigned int>& text);
};

struct screen_t {
    static void cursor_move_row(int delta, unsigned int margin);
    static void endline();
};

namespace {

using Glyphs = std::vector<unsigned int>;
using math_tui::Candidate;
using math_tui::MatchKind;

// Private layouts from Linux x86-64 libterm.so. The launcher checks the
// library's checksum before enabling any of these hooks.
constexpr size_t console_mask_input = 0x2f;
constexpr size_t console_editor = 0x48;
constexpr size_t console_screen = 0x68;
constexpr size_t console_input = 0xa0;
constexpr size_t console_history = 0x1c0;
constexpr size_t editor_cursor = 0x18;
constexpr size_t history_last = 0x08;
constexpr size_t history_next = 0x18;
constexpr size_t history_previous = 0x20;
constexpr size_t history_temporary = 0x28;
constexpr size_t input_rows = 0x08;
constexpr size_t input_painted_rows = 0x20;
constexpr size_t input_screen_row = 0x38;
constexpr size_t input_screen_column = 0x3c;
constexpr size_t row_length = 0x1c;
constexpr size_t row_prompt = 0x20;
// Escape is a prefix of arrow keys. Use the input chunk to tell when it
// arrived alone before asking libterm to consume that byte.
#ifdef MATH_TUI_WOLFRAM_15
constexpr size_t read_input_chunk = 0x41c00;
constexpr size_t read_input_position = 0x41c28;
#else
constexpr size_t read_input_chunk = 0x46fa0;
constexpr size_t read_input_position = 0x46fc8;
#endif

template<typename T>
const T& field(const void* object, size_t offset) {
    return *reinterpret_cast<const T*>(static_cast<const unsigned char*>(object) + offset);
}

template<typename Function>
Function native(const char* name) {
    // The kernel dlopens libterm with local visibility. Resolve against that
    // handle to call its original functions from our interposed symbols.
    static void* terminal = dlopen("libterm.so", RTLD_LAZY | RTLD_NOLOAD);
    return reinterpret_cast<Function>(dlsym(terminal, name));
}

const Dl_info& native_library() {
    static const Dl_info library = [] {
        Dl_info terminal{};
        dladdr(native<void*>("term_init"), &terminal);
        return terminal;
    }();
    return library;
}

bool same_file(const char* first, const char* second) {
    struct stat lhs{}, rhs{};
    return first && second && stat(first, &lhs) == 0 && stat(second, &rhs) == 0 &&
           lhs.st_dev == rhs.st_dev && lhs.st_ino == rhs.st_ino;
}

bool layout_matches() {
    static const bool matches = same_file(native_library().dli_fname,
                                          std::getenv("MATH_TUI_TERM_LIBRARY"));
    return matches;
}

__attribute__((constructor)) void restore_preload_environment() {
    // Wolfram's shell launcher and its helper commands inherit the preload.
    // Restore the caller's setting in the kernel before it spawns children.
    if (!same_file("/proc/self/exe", std::getenv("MATH_TUI_BINARY"))) return;
    if (const char* prior = std::getenv("MATH_TUI_PARENT_PRELOAD")) {
        setenv("LD_PRELOAD", prior, 1);
    } else {
        unsetenv("LD_PRELOAD");
    }
    unsetenv("MATH_TUI_PARENT_PRELOAD");
    unsetenv("MATH_TUI_BINARY");

    // The kernel and line editor share this unnamed file. It disappears on
    // exit and its descriptor cannot leak into subprocesses.
    unsetenv("MATH_TUI_SESSION_DATA");
    const int fd = memfd_create("math-tui-symbols", MFD_CLOEXEC);
    if (fd >= 0) {
        char path[64];
        std::snprintf(path, sizeof(path), "/proc/self/fd/%d", fd);
        if (setenv("MATH_TUI_SESSION_DATA", path, 1) != 0) close(fd);
    }
}

bool ascii_letter(unsigned int c) {
    return ('A' <= c && c <= 'Z') || ('a' <= c && c <= 'z');
}

bool digit(unsigned int c) {
    return '0' <= c && c <= '9';
}

bool symbol_start(unsigned int c) {
    return ascii_letter(c) || c == '$' || c == '`';
}

bool symbol_char(unsigned int c) {
    return symbol_start(c) || digit(c);
}

bool symbol_letter_or_digit(unsigned int c) {
    return symbol_char(c) || (c > 127 && std::iswalnum(c));
}

const std::vector<std::string>& symbols() {
    static const auto names = [] {
        std::vector<std::string> result;
        const char* path = std::getenv("MATH_TUI_SYMBOLS");
        if (!path) return result;

        std::ifstream input(path);
        for (std::string name; std::getline(input, name);) {
            if (!name.empty() && symbol_start(name.front()) &&
                std::ranges::all_of(name, [](unsigned char c) { return symbol_char(c); })) {
                result.push_back(std::move(name));
            }
        }
        std::ranges::sort(result);
        result.erase(std::unique(result.begin(), result.end()), result.end());
        return result;
    }();
    return names;
}

enum class Style { plain, builtin, number, string, comment, named, bracket };

const char* escape(Style style) {
    switch (style) {
        case Style::builtin: return "\033[36m";
        case Style::number: return "\033[33m";
        case Style::string: return "\033[32m";
        case Style::comment: return "\033[90m";
        case Style::named: return "\033[36m";
        case Style::bracket: return "\033[7m";
        case Style::plain: return "\033[0m";
    }
    return "\033[0m";
}

size_t number_end(std::span<const unsigned int> text, size_t end) {
    while (end < text.size() && digit(text[end])) ++end;
    if (end < text.size() && text[end] == '.') {
        ++end;
        while (end < text.size() && digit(text[end])) ++end;
    }
    if (end + 1 < text.size() && text[end] == '^' && text[end + 1] == '^') {
        end += 2;
        while (end < text.size() && (ascii_letter(text[end]) || digit(text[end]) || text[end] == '.')) ++end;
    }
    if (end < text.size() && text[end] == '`') {
        ++end;
        if (end < text.size() && text[end] == '`') ++end;
        if (end < text.size() && (text[end] == '+' || text[end] == '-')) ++end;
        while (end < text.size() && (digit(text[end]) || text[end] == '.')) ++end;
    }
    if (end + 1 < text.size() && text[end] == '*' && text[end + 1] == '^') {
        end += 2;
        if (end < text.size() && (text[end] == '+' || text[end] == '-')) ++end;
        while (end < text.size() && digit(text[end])) ++end;
    }
    return end;
}

std::vector<Style> styles_for(std::span<const unsigned int> text) {
    std::vector<Style> styles(text.size(), Style::plain);
    size_t start = 0;
    while (start < text.size()) {
        const auto c = text[start];
        const auto next = start + 1 < text.size() ? text[start + 1] : 0;
        size_t end = start + 1;
        Style style = Style::plain;
        if (c == '(' && next == '*') {
            style = Style::comment;
            size_t depth = 1;
            end = start + 2;
            while (end < text.size() && depth) {
                if (end + 1 < text.size() && text[end] == '(' && text[end + 1] == '*') {
                    ++depth;
                    end += 2;
                } else if (end + 1 < text.size() && text[end] == '*' && text[end + 1] == ')') {
                    --depth;
                    end += 2;
                } else {
                    ++end;
                }
            }
        } else if (c == '"') {
            style = Style::string;
            while (end < text.size()) {
                const auto quoted = text[end++];
                if (quoted == '"') break;
                if (quoted == '\\' && end < text.size()) ++end;
            }
        } else if (c == '\\' && next == '[') {
            style = Style::named;
            end = start + 2;
            while (end < text.size() && symbol_char(text[end])) ++end;
            if (end < text.size() && text[end] == ']') ++end;
        } else if (symbol_start(c)) {
            while (end < text.size() && symbol_letter_or_digit(text[end])) ++end;
            const auto token = text.subspan(start, end - start);
            if (std::ranges::all_of(token, symbol_char)) {
                const std::string name(token.begin(), token.end());
                std::string_view lookup(name);
                if (lookup.starts_with("System`")) lookup.remove_prefix(7);
                if (std::ranges::binary_search(symbols(), lookup)) style = Style::builtin;
            }
        } else if (c > 127 && std::iswalpha(c)) {
            while (end < text.size() && symbol_letter_or_digit(text[end])) ++end;
        } else if (digit(c) || (c == '.' && digit(next))) {
            end = number_end(text, start);
            style = Style::number;
        }
        std::fill(styles.begin() + start, styles.begin() + end, style);
        start = end;
    }
    return styles;
}

struct Editor {
    Glyphs text;
    size_t cursor;

    bool operator==(const Editor&) const = default;
};

const void* editor_object(const console_t* console) {
    return reinterpret_cast<const unsigned char*>(console) + console_editor;
}

Editor editor(const console_t* console) {
    const auto* object = editor_object(console);
    return {field<Glyphs>(object, 0), field<size_t>(object, editor_cursor)};
}

input_t* input_for(console_t* console) {
    return reinterpret_cast<input_t*>(reinterpret_cast<unsigned char*>(console) + console_input);
}

void paint_input(input_t* input, bool match_brackets);

void refresh_cursor(console_t* console, bool match_brackets = true) {
    static const auto update = native<void (*)(input_t*)>("_ZN7input_t13cursor_updateEv");
    auto* input = input_for(console);
    paint_input(input, match_brackets);
    update(input);
}

void replace_word(console_t* console, size_t start, size_t end, std::string_view word) {
    static const auto erase = native<KeyAction>("_Z17action_key_deleteP9console_tPv");
    static const auto insert = native<KeyAction>("_Z18action_insert_charP9console_tPv");
    static const auto backspace = native<KeyAction>("_Z20action_key_backspaceP9console_tPv");
    std::u32string letters;
    try {
        std::wstring_convert<std::codecvt_utf8<char32_t>, char32_t> converter;
        letters = converter.from_bytes(word.data(), word.data() + word.size());
    } catch (const std::range_error&) {
        return;
    }
    const auto current = editor(console);
    const auto left = std::span(current.text).subspan(start, current.cursor - start);
    const auto common = std::ranges::mismatch(left, letters).in1 - left.begin();
    for (size_t i = common; i < left.size(); ++i) backspace(console, nullptr);
    for (size_t i = current.cursor; i < end; ++i) erase(console, nullptr);
    for (auto c : std::u32string_view(letters).substr(common)) {
        unsigned int glyph = c;
        insert(console, &glyph);
    }
}

void replace_editor(console_t* console, Editor draft) {
    static const auto replace_buffer = native<void (*)(void*, Glyphs*)>("_ZN8editor_t14replace_bufferEPSt6vectorIjSaIjEE");
    static const auto replace_input = native<void (*)(void*, Glyphs*)>("_ZN8screen_t13replace_inputEPSt6vectorIjSaIjEE");
    static const auto left = native<KeyAction>("_Z15action_key_leftP9console_tPv");
    auto* object = reinterpret_cast<unsigned char*>(console);
    replace_buffer(object + console_editor, &draft.text);
    replace_input(object + console_screen, &draft.text);
    for (size_t i = draft.cursor; i < draft.text.size(); ++i) left(console, nullptr);
    refresh_cursor(console);
}

bool quoted(Style style) {
    return style == Style::comment || style == Style::string || style == Style::named;
}

unsigned int closing_bracket(unsigned int opening) {
    switch (opening) {
        case '(': return ')';
        case '[': return ']';
        case '{': return '}';
        default: return 0;
    }
}

void mark_brackets(std::span<const unsigned int> text, std::vector<Style>& styles, size_t cursor) {
    const auto eligible = [&](size_t index) {
        if (index >= text.size() || quoted(styles[index])) return false;
        const auto c = text[index];
        return closing_bracket(c) || c == ')' || c == ']' || c == '}';
    };
    if (!eligible(cursor)) {
        if (!cursor || !eligible(cursor - 1)) return;
        --cursor;
    }

    std::vector<size_t> openings;
    for (size_t i = 0; i < text.size(); ++i) {
        if (quoted(styles[i])) continue;
        if (closing_bracket(text[i])) {
            openings.push_back(i);
        } else if (text[i] == ')' || text[i] == ']' || text[i] == '}') {
            if (openings.empty() || closing_bracket(text[openings.back()]) != text[i]) {
                openings.clear();
                continue;
            }
            if (i == cursor || openings.back() == cursor) {
                styles[i] = styles[openings.back()] = Style::bracket;
                return;
            }
            openings.pop_back();
        }
    }
}

size_t context_end(std::string_view symbol) {
    const auto mark = symbol.rfind('`');
    return mark == std::string_view::npos ? 0 : mark + 1;
}

using Hints = std::map<std::string, std::string, std::less<>>;

struct SessionSymbols {
    std::vector<std::string> contexts;
    std::vector<std::string> qualified;
    math_tui::SessionFiles files;
    Hints usage;
};

SessionSymbols session_symbols() {
    SessionSymbols session;
    if (const char* path = std::getenv("MATH_TUI_SESSION_DATA")) {
        std::ifstream input(path);
        for (std::string line; std::getline(input, line);) {
            if (line.size() < 3 || line[1] != '\t') continue;
            const auto value = std::string_view(line).substr(2);
            switch (line[0]) {
                case 'D': session.files.directory = math_tui::decode_record(value); break;
                case 'H': session.files.home = math_tui::decode_record(value); break;
                case 'P': session.files.search_path.push_back(math_tui::decode_record(value)); break;
                case 'K':
                    if (std::ranges::all_of(value, symbol_char)) session.files.packages.emplace_back(value);
                    break;
                case 'C':
                    if (std::ranges::all_of(value, symbol_char)) session.contexts.emplace_back(value);
                    break;
                case 'S':
                    if (std::ranges::all_of(value, symbol_char)) session.qualified.emplace_back(value);
                    break;
                case 'U': {
                    const auto separator = value.find('\t');
                    if (separator != std::string_view::npos) {
                        session.usage.emplace(value.substr(0, separator),
                                              math_tui::decode_record(value.substr(separator + 1)));
                    }
                    break;
                }
            }
        }
    }
    if (session.contexts.empty()) session.contexts.emplace_back("System`");
    std::ranges::sort(session.qualified);
    return session;
}

struct OptionInfo {
    std::vector<std::string> keys;
    std::string arguments;
    std::string usage;
};

const std::map<std::string, OptionInfo, std::less<>>& system_options() {
    static const auto options = [] {
        std::map<std::string, OptionInfo, std::less<>> result;
        const char* path = std::getenv("MATH_TUI_OPTIONS");
        if (!path) return result;
        std::ifstream input(path);
        for (std::string line; std::getline(input, line);) {
            const size_t first = line.find('\t');
            if (first == std::string::npos) continue;
            const size_t second = line.find('\t', first + 1);
            if (second == std::string::npos) continue;
            auto& info = result[line.substr(0, first)];
            std::string_view keys(line.data() + first + 1, second - first - 1);
            while (!keys.empty()) {
                auto key = keys.substr(0, keys.find(','));
                if (!key.empty() && std::ranges::all_of(key, symbol_char)) info.keys.emplace_back(key);
                keys.remove_prefix(std::min(key.size() + 1, keys.size()));
            }
            const auto third = line.find('\t', second + 1);
            info.arguments = line.substr(second + 1, third - second - 1);
            if (third != std::string::npos) info.usage = line.substr(third + 1);
        }
        return result;
    }();
    return options;
}

const Hints& system_hints() {
    static Hints hints;
    static bool loaded = false;
    const char* path = std::getenv("MATH_TUI_SYSTEM_HINTS");
    if (!loaded && path) {
        std::ifstream input(path);
        if (input) {
            for (std::string line; std::getline(input, line);) {
                const auto separator = line.find('\t');
                if (separator == std::string::npos || separator + 1 == line.size()) continue;
                hints.emplace(line.substr(0, separator),
                              math_tui::decode_record(std::string_view(line).substr(separator + 1)));
            }
            loaded = true;
        }
    }
    return hints;
}

std::string enclosing_function(const Glyphs& text, const std::vector<Style>& styles, size_t end,
                               bool first_argument = false) {
    struct Argument { size_t opening; size_t start; };
    std::vector<Argument> stack;
    for (size_t i = 0; i < end; ++i) {
        if (quoted(styles[i])) continue;
        const auto c = text[i];
        if (closing_bracket(c)) {
            stack.push_back({i, i + 1});
        } else if (c == ')' || c == ']' || c == '}') {
            if (!stack.empty() && closing_bracket(text[stack.back().opening]) == c) stack.pop_back();
            else stack.clear();
        } else if (c == ',' && !stack.empty()) {
            stack.back().start = i + 1;
        }
    }
    if (stack.empty() || text[stack.back().opening] != '[') return {};
    if (first_argument && stack.back().start != stack.back().opening + 1) return {};
    const auto space = [](unsigned int c) { return c == ' ' || c == '\t' || c == '\n'; };
    for (size_t i = stack.back().start; i < end; ++i) {
        if (!space(text[i]) && styles[i] != Style::comment) return {};
    }
    size_t head = stack.back().opening;
    while (head && space(text[head - 1])) --head;
    size_t start = head;
    while (start && symbol_char(text[start - 1])) --start;
    if (start == head || quoted(styles[start])) return {};
    return std::string(text.begin() + start, text.begin() + head);
}

struct CompletionMenu {
    Editor draft;
    size_t start = 0;
    size_t end = 0;
    std::vector<Candidate> matches;
    std::string hint;
    size_t selection = 0;
    bool showing_match = false;
    bool quoted = false;
    bool fuzzy = false;
};

thread_local std::optional<CompletionMenu> completion;

std::string full_name(std::string_view name, const SessionSymbols& session) {
    if (context_end(name)) return std::string(name);
    for (const auto& context : session.contexts) {
        auto key = context + std::string(name);
        if ((context == "System`" && std::ranges::binary_search(symbols(), name)) ||
            std::ranges::binary_search(session.qualified, key)) return key;
    }
    return {};
}

std::string_view system_hint(std::string_view key) {
    if (!key.starts_with("System`")) return {};
    const auto& builtins = system_hints();
    if (const auto it = builtins.find(key); it != builtins.end()) return it->second;
    const auto& options = system_options();
    if (const auto it = options.find(key); it != options.end()) return it->second.usage;
    return {};
}

std::vector<Candidate> name_matches(std::string_view query, std::string_view qualified,
                                    const SessionSymbols& session) {
    std::map<std::string, Candidate> matches;
    const bool full = !qualified.empty();
    const auto append = [&](const std::string& context, std::string_view name) {
        if (math_tui::match_for(name, query, true).kind == MatchKind::none) return;
        const auto canonical = context + std::string(name);
        auto spelling = full ? canonical : std::string(name);
        auto usage = session.usage.find(canonical);
        matches.try_emplace(spelling, Candidate{spelling, context, canonical,
                                               usage == session.usage.end() ? "" : usage->second, std::string(name)});
    };
    const auto search_context = [&](const std::string& context) {
        if (context == "System`") {
            for (const auto& name : symbols()) append(context, name);
        } else {
            for (auto it = std::ranges::lower_bound(session.qualified, context);
                 it != session.qualified.end() && it->starts_with(context); ++it) {
                if (context_end(*it) == context.size()) append(context, std::string_view(*it).substr(context.size()));
            }
        }
    };
    if (full) search_context(std::string(qualified));
    else for (const auto& context : session.contexts) search_context(context);

    std::vector<Candidate> result;
    for (auto& [unused, entry] : matches) result.push_back(std::move(entry));
    return result;
}

std::vector<Candidate> option_matches(const Glyphs& text, size_t start, size_t end,
                                      const std::vector<Style>& styles,
                                      const SessionSymbols& session, std::string& hint) {
    const auto function = enclosing_function(text, styles, start);
    if (function.empty()) return {};
    const auto& options = system_options();
    const auto qualified = full_name(function, session);
    const auto found = options.find(qualified);
    if (found == options.end()) return {};
    while (end < text.size() && (text[end] == ' ' || text[end] == '\t')) ++end;
    const bool has_rule = end + 1 < text.size() && (text[end] == '-' || text[end] == ':') && text[end + 1] == '>';
    std::vector<Candidate> result;
    for (const auto& key : found->second.keys) {
        result.push_back({key + (has_rule ? "" : " -> "), function, qualified + "/" + key, {}, key});
    }
    if (!result.empty() && !found->second.arguments.empty()) hint = function + " " + found->second.arguments;
    return result;
}

struct StringArgument {
    size_t start;
    size_t end;
    std::string function;
    std::string prefix;
};

std::optional<StringArgument> string_argument(const Editor& draft, const std::vector<Style>& styles,
                                               const SessionSymbols& session) {
    const auto& text = draft.text;
    for (size_t i = 0; i < draft.cursor;) {
        if (text[i] != '"' || styles[i] != Style::string) {
            ++i;
            continue;
        }
        const size_t opening = i++;
        while (i < text.size() && text[i] != '"') {
            if (text[i] == '\\' && i + 1 < text.size()) ++i;
            ++i;
        }
        if (draft.cursor > i) {
            ++i;
            continue;
        }
        auto function = full_name(enclosing_function(text, styles, opening, true), session);
        if (function != "System`Get" && function != "System`Needs") return std::nullopt;

        Glyphs prefix;
        for (size_t j = opening + 1; j < draft.cursor; ++j) {
            if (text[j] == '\\') {
                if (++j == draft.cursor || (text[j] != '\\' && text[j] != '"')) return std::nullopt;
            }
            prefix.push_back(text[j]);
        }
        static const auto encode = native<std::string (*)(Glyphs)>("_Z11u32_to_utf8B5cxx11St6vectorIjSaIjEE");
        return StringArgument{opening + 1, i, std::move(function), encode(std::move(prefix))};
    }
    return std::nullopt;
}

std::string quoted_text(std::string_view text) {
    std::string escaped;
    for (const char c : text) {
        if (c == '\\' || c == '"') escaped += '\\';
        escaped += c;
    }
    return escaped;
}

thread_local size_t status_rows = 0;

size_t status_capacity(console_t* console, const winsize& size) {
    const auto& rows = field<std::vector<termline_t*>>(input_for(console), input_rows);
    if (size.ws_col < 2 || rows.empty() || rows.size() >= size.ws_row) return 0;
    return std::min<size_t>(size.ws_row < 9 ? 1 : 6, size.ws_row - rows.size());
}

std::string visible_line(std::string_view text, size_t columns) {
    try {
        std::wstring_convert<std::codecvt_utf8<char32_t>, char32_t> converter;
        const auto glyphs = converter.from_bytes(text.data(), text.data() + text.size());
        std::u32string line;
        for (auto c : glyphs) {
            if (c < 32 || (c >= 127 && c < 160)) c = ' ';
            const int cells = wcwidth(static_cast<wchar_t>(c));
            const size_t width = cells < 0 ? 2 : cells;
            if (width > columns) break;
            line += c;
            columns -= width;
        }
        return converter.to_bytes(line);
    } catch (const std::range_error&) {
        return {};
    }
}

void status_lines(console_t* console, const std::vector<std::string>& lines) {
    if (lines.empty() && !status_rows) return;
    const auto* input = input_for(console);
    const auto& rows = field<std::vector<termline_t*>>(input, input_rows);
    winsize size{};
    if (ioctl(STDOUT_FILENO, TIOCGWINSZ, &size) != 0) return;
    const auto capacity = status_capacity(console, size);
    const size_t old_rows = std::min(status_rows, capacity);
    status_rows = std::min(lines.size(), capacity);
    const size_t count = std::max(status_rows, old_rows);
    if (!count) return;

    const int below = static_cast<int>(rows.size()) - field<int>(input, input_screen_row);
    const auto column = field<unsigned int>(input, input_screen_column);
    static const auto move = native<void (*)(unsigned long)>("_Z18cursor_move_to_colm");
    // Move down like libterm does, so a menu at the bottom scrolls with
    // the input instead of drawing over it. Restore the native cursor.
    screen_t::cursor_move_row(below, 0);
    for (size_t i = 0; i < count; ++i) {
        if (i) screen_t::cursor_move_row(1, 0);
        std::fputs("\r\033[2K", stdout);
        if (i < status_rows) {
            const auto display = visible_line(lines[i], size.ws_col - 1);
            std::fputs(display.c_str(), stdout);
        }
    }
    screen_t::cursor_move_row(-below - static_cast<int>(count - 1), 0);
    move(column);
    std::fflush(stdout);
}

void status_line(console_t* console, std::string_view text) {
    if (text.empty()) status_lines(console, {});
    else status_lines(console, {std::string(text)});
}

void show_completion(console_t* console) {
    winsize size{};
    if (ioctl(STDOUT_FILENO, TIOCGWINSZ, &size) != 0) return;
    const auto capacity = status_capacity(console, size);
    if (!capacity) return;

    const auto& menu = *completion;
    const auto& selected = menu.matches[menu.selection];
    std::string_view hint = selected.usage;
    if (hint.empty()) hint = menu.hint;
    if (hint.empty()) hint = system_hint(selected.key);
    const bool separate_hint = capacity > 1 && !hint.empty();
    const auto page = capacity - separate_hint;
    const auto first = menu.selection / page * page;
    std::vector<std::string> lines;
    for (size_t i = first; i < std::min(first + page, menu.matches.size()); ++i) {
        const auto& candidate = menu.matches[i];
        const std::string label = i == menu.selection
            ? "Tab " + std::to_string(i + 1) + "/" + std::to_string(menu.matches.size()) + " > "
            : "          ";
        lines.push_back(label + candidate.text + " [" + candidate.context + "]");
    }
    if (separate_hint) lines.emplace_back(hint);
    status_lines(console, lines);
}

bool open_completion(console_t* console) {
    auto draft = editor(console);
    const auto& text = draft.text;
    const size_t cursor = draft.cursor;
    if (cursor > text.size()) return false;

    const auto styles = styles_for(text);
    const auto session = session_symbols();
    const auto argument = string_argument(draft, styles, session);
    size_t start = cursor, end = cursor;
    std::string prefix, hint;
    std::vector<Candidate> matches;
    MatchKind match = MatchKind::none;
    if (argument) {
        start = argument->start;
        end = argument->end;
        prefix = argument->prefix;
        if (argument->function == "System`Get" && (prefix.find('/') != std::string::npos || !context_end(prefix))) {
            matches = math_tui::path_matches(prefix, session.files);
            match = math_tui::rank(matches, prefix, false, true);
        }
        if (matches.empty() && prefix.find('/') == std::string::npos &&
            (argument->function == "System`Needs" || !prefix.empty())) {
            matches = math_tui::package_matches(prefix, session.files);
            match = math_tui::rank(matches, prefix, !context_end(prefix));
        }
    } else {
        while (start > 0 && symbol_char(text[start - 1])) --start;
        while (end < text.size() && symbol_char(text[end])) ++end;
        if ((start < end && !symbol_start(text[start])) ||
            (start > 0 && symbol_letter_or_digit(text[start - 1])) ||
            (end < text.size() && symbol_letter_or_digit(text[end])) ||
            (start < styles.size() && quoted(styles[start])) ||
            (cursor > start && quoted(styles[cursor - 1]))) return false;

        prefix.assign(text.begin() + start, text.begin() + cursor);
        matches = option_matches(text, start, end, styles, session, hint);
        match = math_tui::rank(matches, prefix, true);
        // An exact/prefix symbol should still beat an unrelated fuzzy option.
        if (!prefix.empty() && match < MatchKind::prefix) {
            const size_t qualifier = context_end(prefix);
            const auto query = std::string_view(prefix).substr(qualifier);
            auto names = name_matches(query, std::string_view(prefix).substr(0, qualifier), session);
            const auto name_match = math_tui::rank(names, query, true);
            if (name_match > match) {
                matches = std::move(names);
                match = name_match;
                hint.clear();
            }
        }
    }

    if (matches.empty()) return false;
    const auto spelling = [&](std::string_view word) {
        return argument ? quoted_text(word) : std::string(word);
    };
    const bool fuzzy = match == MatchKind::fuzzy;
    if (matches.size() == 1 && !fuzzy) {
        replace_word(console, start, end, spelling(matches.front().text));
        math_tui::record_usage(matches.front().key);
        return true;
    }

    bool showing_match = false;
    if (!fuzzy) {
        const auto [first, last] = std::ranges::minmax_element(matches, {}, &Candidate::text);
        size_t common = std::ranges::mismatch(first->text, last->text).in1 - first->text.begin();
        while (common < first->text.size() && common && (first->text[common] & 0xc0) == 0x80) --common;
        const auto& selected = matches.front().text;
        const auto preview = match >= MatchKind::prefix && common > prefix.size() && selected.starts_with(prefix)
            ? selected.substr(0, common) : selected;
        showing_match = preview == selected;
        replace_word(console, start, end, spelling(preview));
    }
    completion = CompletionMenu{std::move(draft), start, end, std::move(matches), std::move(hint),
                                0, showing_match, argument.has_value(), fuzzy};
    show_completion(console);
    return true;
}

void complete_selection(console_t* console) {
    const auto& menu = *completion;
    const auto& match = menu.matches[menu.selection];
    replace_word(console, menu.start, menu.fuzzy ? menu.end : editor(console).cursor,
                 menu.quoted ? quoted_text(match.text) : match.text);
}

void cycle_completion(console_t* console, bool backwards) {
    auto& menu = *completion;
    const size_t count = menu.matches.size();
    if (backwards || menu.showing_match || menu.fuzzy) {
        menu.selection = (menu.selection + (backwards ? count - 1 : 1)) % count;
    }
    status_line(console, {});
    if (!menu.fuzzy) {
        complete_selection(console);
        menu.showing_match = true;
    }
    show_completion(console);
}

struct HistorySearch {
    std::string query;
    const hist_entry_t* found = nullptr;
};

thread_local std::optional<HistorySearch> history;

const hist_entry_t* history_last_entry(const console_t* console) {
    return field<const hist_entry_t*>(console, console_history + history_last);
}

bool matches_query(const hist_entry_t* entry, std::string_view query) {
    if (field<bool>(entry, history_temporary)) return false;
    const auto& text = field<Glyphs>(entry, 0);
    return query.empty() || !std::ranges::search(text, query).empty();
}

// Keep history previews on one row, even for pasted multiline commands.
std::string history_preview(const Glyphs& text) {
    std::string preview;
    for (unsigned int c : text) {
        if (preview.size() == 100) break;
        if (c == '\n' || c == '\t') preview += ' ';
        else if (c >= 32 && c < 127) preview += static_cast<char>(c);
        else if (c > 127) preview += '?';
    }
    return preview;
}

void show_history(console_t* console) {
    std::string line = "Ctrl-R [" + history->query + "] ";
    if (history->found) line += history_preview(field<Glyphs>(history->found, 0));
    else line += "no match";
    status_line(console, line);
}

void search_history(console_t* console, bool restart, bool newer = false) {
    const size_t direction = newer ? history_next : history_previous;
    const auto* entry = restart || !history->found ? history_last_entry(console) :
                        field<const hist_entry_t*>(history->found, direction);
    for (; entry; entry = field<const hist_entry_t*>(entry, direction)) {
        if (matches_query(entry, history->query)) break;
    }
    if (entry || restart) history->found = entry;
    show_history(console);
}

bool enter_key(std::string_view key) {
    return key == "\r" || key == "\n";
}

bool cancel_key(std::string_view key) {
    return key == "\033" || key == "\007";
}

thread_local console_t* active_console = nullptr;
thread_local std::string pending_key;
thread_local KeyAction pending_action = nullptr;

void dispatch_key(console_t* console, void* data) {
    const auto key = std::string_view(pending_key);
    const auto original = pending_action;
    if ((history || completion) && key.size() == 2 && key.front() == '\033' &&
        key[1] >= 32 && key[1] < 127 && key[1] != '[' && key[1] != 'O') {
        // libterm can combine Escape and a following printable character into
        // an unbound Alt sequence. Cancel the popup and replay that character.
        status_line(console, {});
        if (completion && !completion->fuzzy) replace_editor(console, std::move(completion->draft));
        completion.reset();
        history.reset();
        static const auto insert = native<KeyAction>("_Z18action_insert_charP9console_tPv");
        unsigned int glyph = key[1];
        insert(console, &glyph);
        return;
    }
    if (history) {
        if (enter_key(key) || cancel_key(key)) {
            status_line(console, {});
            if (enter_key(key) && history->found) {
                const auto& text = field<Glyphs>(history->found, 0);
                replace_editor(console, {text, text.size()});
            }
            history.reset();
            return;
        }
        if (key == "\022" || key == "\033[A" || key == "\033OA") {
            search_history(console, false);
            return;
        }
        if (key == "\033[B" || key == "\033OB") {
            search_history(console, false, true);
            return;
        }
        if (key == "\b" || key == "\177") {
            if (!history->query.empty()) history->query.pop_back();
            search_history(console, true);
            return;
        }
        if (key.size() == 1 && key.front() >= 32 && key.front() < 127) {
            history->query += key.front();
            search_history(console, true);
            return;
        }
        status_line(console, {});
        history.reset();
    }

    if (completion) {
        const bool previous = key == "\033[Z" || key == "\033[A" || key == "\033OA";
        const bool next = key == "\t" || key == "\033[B" || key == "\033OB";
        if (previous || next) {
            cycle_completion(console, previous);
            return;
        }
        status_line(console, {});
        if (enter_key(key) || cancel_key(key)) {
            if (enter_key(key)) {
                complete_selection(console);
                math_tui::record_usage(completion->matches[completion->selection].key);
            } else if (!completion->fuzzy) {
                replace_editor(console, std::move(completion->draft));
            }
            completion.reset();
            return;
        }
        if (completion->showing_match && key.size() == 1 && key.front() >= 32 && key.front() < 127) {
            math_tui::record_usage(completion->matches[completion->selection].key);
        }
        completion.reset();
    }

    if (key == "\t" && open_completion(console)) return;
    if (key == "\022") {
        history.emplace();
        search_history(console, true);
        return;
    }
    if (original) original(console, data);
    if (key == "\001" || key == "\005" ||
        key == "\033[D" || key == "\033OD" || key == "\033[C" || key == "\033OC" ||
        key == "\033[H" || key == "\033OH" || key == "\033[F" || key == "\033OF" ||
        key == "\033[1~" || key == "\033[4~") {
        refresh_cursor(console);
    }
}

struct Paint {
    const input_t* input;
    std::vector<std::vector<Style>> rows;
    int row = 0;
};

thread_local Paint* active_paint = nullptr;
thread_local std::vector<std::vector<Style>> last_styles;

std::vector<std::vector<Style>> screen_styles(const input_t* input, bool match_brackets) {
    const auto& rows = field<std::vector<termline_t*>>(input, input_rows);
    std::vector<size_t> prompts, lengths;
    Glyphs text;
    for (const auto* row : rows) {
        const auto& cells = field<Glyphs>(row, 0);
        const auto length = std::clamp(field<int>(row, row_length), 0, static_cast<int>(cells.size()));
        const auto prompt = std::clamp(field<int>(row, row_prompt), 0, length);
        prompts.push_back(prompt);
        lengths.push_back(length);
        text.insert(text.end(), cells.begin() + prompt, cells.begin() + length);
    }

    // The editor retains incomplete expressions across continuation prompts
    // even when the earlier lines are outside the current screen rows.
    const auto* console = reinterpret_cast<const console_t*>(
        reinterpret_cast<const unsigned char*>(input) - console_input);
    const auto& buffer = field<Glyphs>(editor_object(console), 0);
    const auto newline = std::find(buffer.rbegin(), buffer.rend(), '\n');
    const bool continued = newline != buffer.rend() &&
                           std::ranges::equal(text, std::ranges::subrange(newline.base(), buffer.end()));
    const auto& source = continued ? buffer : text;
    auto styles = styles_for(source);
    if (match_brackets && (continued || buffer == text)) {
        mark_brackets(source, styles, field<size_t>(editor_object(console), editor_cursor));
    }
    std::vector<std::vector<Style>> result;
    size_t start = continued ? buffer.size() - text.size() : 0;
    for (size_t row = 0; row < rows.size(); ++row) {
        auto& cells = result.emplace_back(prompts[row], Style::plain);
        const size_t count = lengths[row] - prompts[row];
        cells.insert(cells.end(), styles.begin() + start, styles.begin() + start + count);
        start += count;
    }
    return result;
}

void paint_input(input_t* input, bool match_brackets) {
    static const auto original = native<void (*)(input_t*)>("_ZN7input_t5paintEv");
    const char* no_color = std::getenv("NO_COLOR");
    // libterm also paints during evaluation, when its input buffer can
    // still hold the submitted command and the cursor is in the output.
    if (!active_console || input != input_for(active_console) || (no_color && *no_color)) {
        original(input);
        return;
    }

    static const auto invalidate = native<void (*)(termline_t*)>("_ZN10termline_t10invalidateEv");
    Paint display{input, screen_styles(input, match_brackets)};
    const auto& painted = field<std::vector<std::unique_ptr<termline_t>>>(input, input_painted_rows);
    for (size_t row = 0; row < std::min({painted.size(), last_styles.size(), display.rows.size()}); ++row) {
        const auto& old_row = last_styles[row];
        const auto& new_row = display.rows[row];
        const auto shared = std::min(old_row.size(), new_row.size());
        if (!std::equal(new_row.begin(), new_row.begin() + shared, old_row.begin())) {
            invalidate(painted[row].get());
        }
    }

    display.row = field<int>(input, input_screen_row);
    active_paint = &display;
    original(input);
    active_paint = nullptr;
    last_styles = std::move(display.rows);
}

}  // namespace

int console_t::read_input(Glyphs& prompt) {
    static const auto original = native<int (*)(console_t*, Glyphs&)>("_ZN9console_t10read_inputERSt6vectorIjSaIjEE");
    auto* previous = active_console;
    active_console = layout_matches() && !field<bool>(this, console_mask_input) ? this : nullptr;
    const auto result = original(this, prompt);
    if (active_console == this) {
        status_line(this, {});
        completion.reset();
        history.reset();
        status_rows = 0;
    }
    active_console = previous;
    return result;
}

KeyAction keymap_t::get_action_for_key(KeyMap* map, std::string key) {
    static const auto original = native<KeyAction (*)(keymap_t*, KeyMap*, std::string)>(
        "_ZN8keymap_t18get_action_for_keyEPSt3mapINSt7__cxx1112basic_stringIcSt11char_traitsIcESaIcEEEPFvP9console_tPvESt4lessIS6_ESaISt4pairIKS6_SB_EEES6_");
    const auto action = original(this, map, key);
    if (!active_console) return action;
    if (!action && key != "\022" && (!completion || key != "\033[Z")) {
        const bool escaped_printable = key.size() == 2 && key.front() == '\033' &&
            key[1] >= 32 && key[1] < 127 && key[1] != '[' && key[1] != 'O';
        if ((key != "\033" && !escaped_printable) || (!completion && !history)) return nullptr;
        const auto base = native_library().dli_fbase;
        const auto& chunk = field<std::string>(base, read_input_chunk);
        const size_t next = field<size_t>(base, read_input_position) + 1;
        // CSI/SS3 sequences belong to the terminal's arrow/function keys.
        // Escape followed by ordinary input can arrive in the same read;
        // consume the cancellation now and leave that next character intact.
        if (next < chunk.size() && (chunk[next] == '[' || chunk[next] == 'O')) return nullptr;
    }
    pending_key = std::move(key);
    pending_action = action;
    return dispatch_key;
}

void input_t::reset() {
    static const auto original = native<void (*)(input_t*)>("_ZN7input_t5resetEv");
    last_styles.clear();
    original(this);
}

void input_t::paint() {
    paint_input(this, true);
}

void screen_t::endline() {
    static const auto original = native<void (*)()>("_ZN8screen_t7endlineEv");
    // The terminal keeps the existing cell attributes once the line leaves
    // the editor. Remove only the temporary bracket highlight before it does.
    if (active_console && std::ranges::any_of(last_styles, [](const auto& row) {
        return std::ranges::find(row, Style::bracket) != row.end();
    })) {
        refresh_cursor(active_console, false);
    }
    original();
}

void screen_t::cursor_move_row(int delta, unsigned int margin) {
    static const auto original = native<void (*)(int, unsigned int)>("_ZN8screen_t15cursor_move_rowEij");
    if (active_paint) {
        active_paint->row = field<int>(active_paint->input, input_screen_row) + delta;
    }
    original(delta, margin);
}

int input_t::draw_string(unsigned long column, Glyphs& text) {
    static const auto original = native<int (*)(input_t*, unsigned long, Glyphs&)>(
        "_ZN7input_t11draw_stringEmRSt6vectorIjSaIjEE");
    if (!active_paint || this != active_paint->input || active_paint->row < 0 ||
        static_cast<size_t>(active_paint->row) >= active_paint->rows.size()) {
        return original(this, column, text);
    }

    const auto& styles = active_paint->rows[active_paint->row];
    const auto style_at = [&](size_t index) {
        return index < styles.size() ? styles[index] : Style::plain;
    };
    const size_t first = std::min<size_t>(column, styles.size());
    const size_t last = std::min<size_t>(column + text.size(), styles.size());
    if (std::all_of(styles.begin() + first, styles.begin() + last,
                    [](Style style) { return style == Style::plain; })) {
        return original(this, column, text);
    }

    static const auto move = native<void (*)(unsigned long)>("_Z18cursor_move_to_colm");
    static const auto encode = native<std::string (*)(Glyphs)>("_Z13u32_to_screenB5cxx11St6vectorIjSaIjEE");
    std::string output;
    for (size_t start = 0; start < text.size();) {
        const auto style = style_at(column + start);
        size_t end = start + 1;
        while (end < text.size() && style_at(column + end) == style) ++end;
        if (style != Style::plain) output += escape(style);
        output += encode(Glyphs(text.begin() + start, text.begin() + end));
        if (style != Style::plain) output += escape(Style::plain);
        start = end;
    }
    move(column);
    const auto written = std::fputs(output.c_str(), stdout);
    move(field<unsigned int>(this, input_screen_column));
    std::fflush(stdout);
    return written;
}
