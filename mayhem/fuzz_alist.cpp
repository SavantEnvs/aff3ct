// LDPC alist parser: tools::AList::read (format autodetect, formats 1-3), the size and info-bit readers.
#include <cstdint>
#include <exception>
#include <sstream>
#include <string>

#include "Tools/Code/LDPC/AList/AList.hpp"

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size)
{
    if (size < 1) return -1;
    const int mode = data[0] % 4;
    std::istringstream stream(std::string((const char*)data + 1, size - 1));
    try
    {
        switch (mode)
        {
            case 0: aff3ct::tools::AList::read(stream); break;
            case 1:
            {
                int H, N;
                aff3ct::tools::AList::read_matrix_size(stream, H, N);
                break;
            }
            case 2: aff3ct::tools::AList::read_info_bits_pos(stream); break;
            default:
            {
                auto m = aff3ct::tools::AList::read(stream);
                std::ostringstream out;
                aff3ct::tools::AList::write(m, out);
                break;
            }
        }
    }
    catch (const std::exception&)
    {
    }
    return 0;
}
