// User constellation file: tools::Constellation_user<R>(path), R chosen by the first byte; the rest is the file.
#include <cstdint>
#include <exception>

#include "Tools/Constellation/User/Constellation_user.hpp"
#include "fuzz_util.hpp"

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size)
{
    if (size < 1) return -1; // this harness's input format starts with the precision byte
    Scratch_file f(data + 1, size - 1);
    try
    {
        if (data[0] & 1)
            aff3ct::tools::Constellation_user<double> c(f.path);
        else
            aff3ct::tools::Constellation_user<float> c(f.path);
    }
    catch (const std::exception&)
    {
    }
    return 0;
}
