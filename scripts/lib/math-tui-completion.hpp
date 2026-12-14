#pragma once

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <filesystem>
#include <fstream>
#include <map>
#include <set>
#include <string>
#include <string_view>
#include <vector>

#include <fcntl.h>
#include <sys/file.h>
#include <unistd.h>

namespace math_tui {

struct Candidate {
    std::string text;
    std::string context;
    std::string key;
    std::string usage;
    std::string match;
    bool shadowed = false;

    std::string_view match_text() const { return match.empty() ? text : match; }
};

struct SessionFiles {
    std::string directory;
    std::string home;
    std::vector<std::string> search_path;
    std::vector<std::string> packages;
};

inline std::string decode_record(std::string_view text) {
    std::string result;
    for (size_t i = 0; i < text.size(); ++i) {
        if (text[i] == '\\' && i + 1 < text.size()) {
            switch (text[++i]) {
                case 'n': result += '\n'; break;
                case 'r': result += '\r'; break;
                case 't': result += '\t'; break;
                default: result += text[i]; break;
            }
        } else {
            result += text[i];
        }
    }
    return result;
}

struct Usage {
    long long timestamp;
    double weight;
};

using UsageTable = std::map<std::string, Usage, std::less<>>;

inline long long now_seconds() {
    using namespace std::chrono;
    return duration_cast<seconds>(system_clock::now().time_since_epoch()).count();
}

inline double current_weight(const Usage& record, long long now) {
    constexpr double week = 7 * 24 * 60 * 60;
    return record.weight * std::exp2(-std::max(0LL, now - record.timestamp) / week);
}

inline UsageTable read_usage(const char* file) {
    UsageTable result;
    if (!file) return result;
    std::ifstream input(file);
    std::string key;
    Usage value{};
    while (input >> key >> value.timestamp >> value.weight) {
        if (value.timestamp >= 0 && std::isfinite(value.weight) && value.weight > 0) {
            result.insert_or_assign(key, value);
        }
    }
    return result;
}

inline void record_usage(std::string_view key) {
    const char* path = std::getenv("MATH_TUI_USAGE");
    if (key.empty() || !path) return;

    // A separate lock covers the read/merge/rename across kernel sessions.
    const std::string lock_path = std::string(path) + ".lock";
    const int lock = open(lock_path.c_str(), O_CLOEXEC | O_RDWR | O_CREAT | O_NOFOLLOW, 0600);
    if (lock < 0) return;
    if (flock(lock, LOCK_EX) == 0) {
        auto usage = read_usage(path);
        const auto now = now_seconds();
        auto& value = usage[std::string(key)];
        value = {now, 1 + current_weight(value, now)};

        std::string temporary = std::string(path) + ".XXXXXX";
        const int fd = mkostemp(temporary.data(), O_CLOEXEC);
        if (fd >= 0) {
            if (FILE* file = fdopen(fd, "w")) {
                bool written = true;
                for (const auto& [name, record] : usage) {
                    if (current_weight(record, now) < .05) continue;
                    if (std::fprintf(file, "%s\t%lld\t%.9g\n", name.c_str(),
                                     record.timestamp, record.weight) < 0) {
                        written = false;
                        break;
                    }
                }
                if (std::fclose(file) == 0 && written) rename(temporary.c_str(), path);
            } else {
                close(fd);
            }
            unlink(temporary.c_str());
        }
    }
    close(lock);
}

inline bool uppercase(unsigned char c) { return 'A' <= c && c <= 'Z'; }

inline unsigned char folded(unsigned char c) {
    return uppercase(c) ? c + 'a' - 'A' : c;
}

enum class MatchKind { none, fuzzy, folded_prefix, prefix, exact };

struct Match {
    MatchKind kind = MatchKind::none;
    int score = 0;
};

inline Match match_for(std::string_view name, std::string_view prefix, bool fuzzy) {
    if (name == prefix) return {MatchKind::exact, 0};
    if (name.starts_with(prefix)) return {MatchKind::prefix, 0};
    if (name.size() < prefix.size()) return {};

    if (std::ranges::equal(name.substr(0, prefix.size()), prefix,
                           [](char lhs, char rhs) { return folded(lhs) == folded(rhs); })) {
        return {MatchKind::folded_prefix, 0};
    }
    if (!fuzzy || prefix.size() < 2) return {};

    size_t matched = 0;
    int score = -static_cast<int>(name.size());
    bool consecutive = false;
    for (size_t i = 0; i < name.size(); ++i) {
        if (folded(name[i]) != folded(prefix[matched])) {
            consecutive = false;
            continue;
        }
        if (consecutive) score += 8;
        if (i == 0 || (uppercase(name[i]) && !uppercase(name[i - 1])) ||
            name[i - 1] == '`' || name[i - 1] == '$') score += 12;
        if (name[i] == prefix[matched]) score += 2;
        if (++matched == prefix.size()) return {MatchKind::fuzzy, score};
        consecutive = true;
    }
    return {};
}

inline MatchKind rank(std::vector<Candidate>& matches, std::string_view prefix,
                      bool fuzzy, bool files = false) {
    if (matches.empty()) return MatchKind::none;
    struct Ranked {
        Candidate item;
        Match match;
        double usage;
    };
    const auto usage = files ? UsageTable{} : read_usage(std::getenv("MATH_TUI_USAGE"));
    const auto now = now_seconds();
    std::vector<Ranked> ranked;
    MatchKind best = MatchKind::none;
    for (auto& item : matches) {
        const auto match = match_for(item.match_text(), prefix, fuzzy);
        if (match.kind == MatchKind::none) continue;
        best = std::max(best, match.kind);
        const auto used = usage.find(item.key);
        ranked.push_back({std::move(item), match,
                          used == usage.end() ? 0 : current_weight(used->second, now)});
    }
    // Keep exact names among the other literal prefixes for cycling.
    const auto threshold = best == MatchKind::exact ? MatchKind::prefix : best;
    std::erase_if(ranked, [threshold](const auto& item) { return item.match.kind < threshold; });
    std::ranges::stable_sort(ranked, [files](const Ranked& left, const Ranked& right) {
        if (left.match.kind != right.match.kind) return left.match.kind > right.match.kind;
        if (left.match.score != right.match.score) return left.match.score > right.match.score;
        if (left.item.shadowed != right.item.shadowed) return !left.item.shadowed;
        if (left.usage != right.usage) return left.usage > right.usage;
        if (files) return left.item.match_text() < right.item.match_text();
        return left.item.text < right.item.text;
    });
    matches.clear();
    for (auto& item : ranked) matches.push_back(std::move(item.item));
    return best;
}

inline bool printable_path(std::string_view name) {
    return std::ranges::none_of(name, [](unsigned char c) { return c < 32 || c == 127; });
}

inline std::vector<Candidate> path_matches(std::string_view prefix, const SessionFiles& session) {
    namespace fs = std::filesystem;
    if (session.directory.empty()) return {};
    const auto slash = prefix.rfind('/');
    const auto split = slash == std::string_view::npos ? 0 : slash + 1;
    const std::string parent(prefix.substr(0, split));
    const auto leaf = prefix.substr(split);
    std::vector<fs::path> directories;
    if (parent.starts_with('/')) {
        directories.emplace_back(parent);
    } else if (parent.starts_with("~/") && !session.home.empty()) {
        directories.emplace_back(fs::path(session.home) / parent.substr(2));
    } else if (parent.starts_with("./") || parent.starts_with("../")) {
        directories.emplace_back(fs::path(session.directory) / parent);
    } else {
        for (const auto& root : session.search_path) directories.emplace_back(fs::path(root) / parent);
    }

    std::vector<Candidate> matches;
    std::set<std::string> spellings;
    std::set<fs::path> visited;
    for (auto directory : directories) {
        std::error_code error;
        directory = fs::weakly_canonical(directory, error);
        if (error || !visited.insert(directory).second) continue;
        fs::directory_iterator entry(directory, fs::directory_options::skip_permission_denied, error);
        for (; !error && entry != fs::directory_iterator{}; entry.increment(error)) {
            const auto path = entry->path();
            const auto name = path.filename().string();
            if ((!leaf.starts_with('.') && name.starts_with('.')) || !printable_path(name) ||
                match_for(name, leaf, false).kind == MatchKind::none) continue;
            std::error_code type_error;
            const bool folder = entry->is_directory(type_error);
            if (!folder && !entry->is_regular_file(type_error)) continue;
            const auto short_name = parent + name;
            // Directories that occur in several roots share their relative
            // spelling: completing through it searches every matching root.
            const bool shadowed = !spellings.insert(short_name + (folder ? "/" : "")).second;
            if (folder && shadowed) continue;
            matches.push_back({(shadowed ? path.string() : short_name) + (folder ? "/" : ""),
                               directory.string(), {}, {}, short_name, shadowed});
        }
    }
    return matches;
}

inline bool package_component(std::string_view name) {
    if (name.empty()) return false;
    const auto letter = [](unsigned char c) { return ('a' <= folded(c) && folded(c) <= 'z') || c == '$'; };
    return letter(name.front()) && std::ranges::all_of(name, [&](unsigned char c) {
        return letter(c) || ('0' <= c && c <= '9');
    });
}

inline std::vector<Candidate> package_matches(std::string_view prefix, const SessionFiles& session) {
    namespace fs = std::filesystem;
    std::map<std::string, std::string> sources;
    for (const auto& name : session.packages) {
        if (name.ends_with('`') && name.find('`') > 0) sources.try_emplace(name, "registered");
    }

    const auto mark = prefix.rfind('`');
    const std::string parent(prefix.substr(0, mark == std::string_view::npos ? 0 : mark + 1));
    std::string folder(parent);
    std::ranges::replace(folder, '`', '/');
    const auto leaf = prefix.substr(parent.size());
    for (const auto& root : session.search_path) {
        std::error_code error;
        fs::directory_iterator entry(fs::path(root) / folder,
                                     fs::directory_options::skip_permission_denied, error);
        for (; !error && entry != fs::directory_iterator{}; entry.increment(error)) {
            const auto path = entry->path();
            std::error_code type_error;
            if (entry->is_directory(type_error)) {
                const auto name = path.filename().string();
                if (!package_component(name) || match_for(name, leaf, false).kind == MatchKind::none) continue;
                for (const auto* loader : {"Kernel/init.wl", "Kernel/init.m", "init.wl", "init.m"}) {
                    if (fs::is_regular_file(path / loader, type_error)) {
                        sources.try_emplace(parent + name + "`", root);
                        break;
                    }
                }
            } else if (entry->is_regular_file(type_error)) {
                const auto extension = path.extension();
                const auto name = path.stem().string();
                if ((extension == ".wl" || extension == ".m" || extension == ".mx") &&
                    package_component(name) && match_for(name, leaf, false).kind != MatchKind::none) {
                    sources.try_emplace(parent + name + "`", root);
                }
            }
        }
    }

    std::vector<Candidate> matches;
    for (const auto& [name, source] : sources) {
        if (printable_path(name)) matches.push_back({name, source, name, {}, {}, false});
    }
    return matches;
}

}  // namespace math_tui
