#pragma once

#include <cstdint>
#include <string>
#include <vector>

namespace suhama {

bool UpscaleRgba(
    const std::vector<uint8_t>& input,
    int width,
    int height,
    const std::string& param_path,
    const std::string& bin_path,
    int prepadding,
    int tile_size,
    std::vector<uint8_t>* output,
    std::string* error);

void ReleaseUpscaleModel();

}

