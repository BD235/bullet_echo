#pragma once

#include "core/content.hpp"

#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/string.hpp>

#include <string>
#include <vector>

namespace ashline {

bool parse_match_setup(
    const godot::Dictionary& dict,
    MatchSetup& out_setup,
    std::vector<std::string>& out_map_rows,
    std::string& out_error);

}  // namespace ashline
