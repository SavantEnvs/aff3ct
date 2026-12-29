// Polar pre-transform file: tools::Pretransform_generator_file(K, N, path)::generate (K, N from the first bytes).
#include <cstdint>
#include <exception>
#include <vector>

#include <fuzzer/FuzzedDataProvider.h>

#include "Tools/Code/Polar/Pretransform_generator/Pretransform_generator_file.hpp"
#include "Tools/Noise/Sigma.hpp"
#include "fuzz_util.hpp"

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size)
{
    FuzzedDataProvider fdp(data, size);
    const int N = 1 << fdp.ConsumeIntegralInRange<int>(1, 10);
    const int K = fdp.ConsumeIntegralInRange<int>(1, N);
    auto rest = fdp.ConsumeRemainingBytes<uint8_t>();
    Scratch_file f(rest.data(), rest.size());
    try
    {
        aff3ct::tools::Pretransform_generator_file gen(K, N, f.path);
        aff3ct::tools::Sigma<float> noise(0.5f);
        gen.set_noise(noise);
        std::vector<bool> frozen(N);
        gen.generate(frozen);
    }
    catch (const std::exception&)
    {
    }
    return 0;
}
