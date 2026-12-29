// (AFF3CT's alist reader returns the transposed matrix: one row per alist column.)
// Known-answer tests for aff3ct code that the fuzz harnesses reach, built with the project's normal flags.
// Prints one "PASS <name>" or "FAIL <name>" line per test; mayhem/test.sh counts them.
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <fstream>
#include <sstream>
#include <string>
#include <vector>

#include "Tools/Code/LDPC/AList/AList.hpp"
#include "Tools/Code/LDPC/QC/QC.hpp"
#include "Tools/Interleaver/User/Interleaver_core_user.hpp"
#include "Tools/general_utils.h"

using namespace aff3ct::tools;

static void report(const char* name, bool ok) { std::printf("%s %s\n", ok ? "PASS" : "FAIL", name); }

static const char* HAMMING_ALIST = "7 3\n3 4\n1 1 2 1 2 2 3\n4 4 4\n"
                                   "1 0 0\n2 0 0\n1 2 0\n3 0 0\n1 3 0\n2 3 0\n1 2 3\n"
                                   "1 3 5 7\n2 3 6 7\n4 5 6 7\n";

int main()
{
    // esn0 = 0 dB -> sigma = sqrt(1 / (2 * 1)); +10 dB -> sqrt(1 / 20)
    report("esn0_to_sigma_0dB", std::fabs(esn0_to_sigma(0.f, 1) - 0.70710678f) < 1e-5f);
    report("esn0_to_sigma_10dB", std::fabs(esn0_to_sigma(10.f, 1) - 0.22360680f) < 1e-5f);

    try
    {
        std::istringstream in(HAMMING_ALIST);
        auto H = AList::read(in);
        report("alist_dims", H.get_n_rows() == 7 && H.get_n_cols() == 3);
        report("alist_row2", H.get_cols_from_row(2) == std::vector<uint32_t>({0, 1}));
        report("alist_col0", H.get_rows_from_col(0) == std::vector<uint32_t>({0, 2, 4, 6}));
        std::ostringstream out;
        AList::write(H, out);
        std::istringstream in2(out.str());
        auto H2 = AList::read(in2);
        report("alist_roundtrip", H2.get_row_to_cols() == H.get_row_to_cols());
        std::istringstream in3(HAMMING_ALIST);
        int h, n;
        AList::read_matrix_size(in3, h, n);
        report("alist_matrix_size", h == 3 && n == 7);
    }
    catch (const std::exception& e)
    {
        std::printf("FAIL alist_exception %s\n", e.what());
    }

    bool threw = false;
    try
    {
        std::istringstream bad("7 3\n3 4\n1 1\n");
        AList::read(bad);
    }
    catch (const std::exception&)
    {
        threw = true;
    }
    report("alist_rejects_truncated", threw);

    try
    {
        const char* f = "kat_itl.txt";
        {
            std::ofstream o(f);
            o << "1\n4\n2 0 3 1\n";
        }
        Interleaver_core_user<uint32_t> itl(4, f);
        const auto& lut = itl.get_lut();
        report("interleaver_user_lut", lut.size() == 4 && lut[0] == 2 && lut[1] == 0 && lut[2] == 3 && lut[3] == 1);
        std::remove(f);
    }
    catch (const std::exception& e)
    {
        std::printf("FAIL interleaver_exception %s\n", e.what());
    }
    return 0;
}
