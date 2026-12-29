// SCMA codebook file: tools::Codebook<float>(path).
#include <cstdint>
#include <exception>

#include "Tools/Code/SCMA/Codebook.hpp"
#include "fuzz_util.hpp"

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size)
{
    Scratch_file f(data, size);
    try
    {
        aff3ct::tools::Codebook<float> c(f.path);
    }
    catch (const std::exception&)
    {
    }
    return 0;
}
