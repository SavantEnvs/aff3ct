// LDPC quasi-cyclic matrix parser: tools::QC::read, read_pct_pattern, read_matrix_size.
#include <cstdint>
#include <exception>
#include <sstream>
#include <string>

#include "Tools/Code/LDPC/QC/QC.hpp"

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size)
{
    if (size < 1) return -1;
    const int mode = data[0] % 3;
    std::istringstream stream(std::string((const char*)data + 1, size - 1));
    try
    {
        switch (mode)
        {
            case 0: aff3ct::tools::QC::read(stream); break;
            case 1: aff3ct::tools::QC::read_pct_pattern(stream); break;
            default:
            {
                int H, N;
                aff3ct::tools::QC::read_matrix_size(stream, H, N);
                break;
            }
        }
    }
    catch (const std::exception&)
    {
    }
    return 0;
}
