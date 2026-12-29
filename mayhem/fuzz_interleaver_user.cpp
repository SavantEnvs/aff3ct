// User-defined interleaver look-up-table file: tools::Interleaver_core_user (size from the first bytes).
#include <cstdint>
#include <exception>

#include <fuzzer/FuzzedDataProvider.h>

#include "Tools/Interleaver/User/Interleaver_core_user.hpp"
#include "fuzz_util.hpp"

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size)
{
    FuzzedDataProvider fdp(data, size);
    const int frame = fdp.ConsumeIntegralInRange<int>(1, 512);
    auto rest = fdp.ConsumeRemainingBytes<uint8_t>();
    Scratch_file f(rest.data(), rest.size());
    try
    {
        aff3ct::tools::Interleaver_core_user<uint32_t> itl(frame, f.path);
        itl.refresh();
    }
    catch (const std::exception&)
    {
    }
    return 0;
}
